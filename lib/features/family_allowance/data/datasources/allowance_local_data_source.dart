import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../../domain/entities/activity_item.dart';
import '../../domain/entities/allowance_request.dart';
import '../../domain/entities/allowance_settings.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import '../models/activity_item_model.dart';
import '../models/allowance_request_model.dart';
import '../models/allowance_settings_model.dart';
import '../models/child_list_item_model.dart';
import '../models/child_summary_model.dart';
import '../models/family_state_model.dart';
import '../models/json_read.dart';
import '../models/wallet_balance_model.dart';

enum AllowanceTable {
  familyState,
  parentWallet,
  children,
  childSelf,
  settings,
  transactions,
  requests,
}

/// Offline cache for the kids-allowance feature, in its own SQLite file
/// (research R10). Network results and socket payloads land here first; the
/// UI only reads the `watch*` streams (speckit-constitution §8).
///
/// Each `watch*` call returns a fresh stream that emits the current value and
/// then every change, so any number of listeners can follow the cache.
/// `clearAll()` empties the tables and pushes empty values to every open
/// stream without closing anything: this singleton outlives a logout and
/// serves the next login in the same process.
@lazySingleton
class AllowanceLocalDataSource {
  AllowanceLocalDataSource() : _opener = _openDefault;

  @visibleForTesting
  AllowanceLocalDataSource.withOpener(Future<Database> Function() opener)
    : _opener = opener;

  static const String databaseName = 'ciro_allowance.db';
  static const int schemaVersion = 1;

  final Future<Database> Function() _opener;
  final StreamController<AllowanceTable> _changes =
      StreamController<AllowanceTable>.broadcast();

  Database? _db;
  Future<Database>? _opening;

  static Future<Database> _openDefault() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      join(dir, databaseName),
      version: schemaVersion,
      onCreate: (db, _) => createSchema(db),
    );
  }

  static const List<String> _schema = [
    '''
    CREATE TABLE IF NOT EXISTS family_state (
      id          INTEGER PRIMARY KEY CHECK (id = 1),
      role        TEXT NOT NULL,
      parent_json TEXT,
      rev         INTEGER NOT NULL DEFAULT 0,
      synced_at   INTEGER
    )''',
    '''
    CREATE TABLE IF NOT EXISTS parent_wallet (
      account_id      TEXT PRIMARY KEY,
      balance_halalas INTEGER NOT NULL,
      frozen          INTEGER NOT NULL DEFAULT 0,
      synced_at       INTEGER
    )''',
    '''
    CREATE TABLE IF NOT EXISTS children (
      child_user_id TEXT PRIMARY KEY,
      name          TEXT NOT NULL DEFAULT '',
      phone         TEXT,
      avatar_url    TEXT,
      item_json     TEXT,
      summary_json  TEXT,
      rev           INTEGER NOT NULL DEFAULT 0,
      synced_at     INTEGER
    )''',
    '''
    CREATE TABLE IF NOT EXISTS child_self (
      id            INTEGER PRIMARY KEY CHECK (id = 1),
      child_user_id TEXT NOT NULL,
      summary_json  TEXT,
      settings_json TEXT,
      rev           INTEGER NOT NULL DEFAULT 0,
      synced_at     INTEGER
    )''',
    '''
    CREATE TABLE IF NOT EXISTS allowance_settings (
      child_user_id TEXT PRIMARY KEY,
      settings_json TEXT NOT NULL,
      synced_at     INTEGER
    )''',
    '''
    CREATE TABLE IF NOT EXISTS allowance_transactions (
      id             TEXT PRIMARY KEY,
      child_user_id  TEXT NOT NULL,
      kind           TEXT,
      direction      TEXT NOT NULL,
      amount_halalas INTEGER NOT NULL,
      merchant       TEXT,
      category       TEXT,
      decline_reason TEXT,
      request_id     TEXT,
      payout_id      TEXT,
      note           TEXT,
      initiator      TEXT,
      created_at     INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE IF NOT EXISTS allowance_requests (
      id                       TEXT PRIMARY KEY,
      child_user_id            TEXT NOT NULL,
      child_name               TEXT,
      parent_user_id           TEXT,
      amount_halalas           INTEGER NOT NULL,
      reason                   TEXT NOT NULL,
      status                   TEXT NOT NULL,
      approved_amount_halalas  INTEGER,
      parent_note              TEXT,
      source                   TEXT,
      exceeds_per_purchase_max INTEGER NOT NULL DEFAULT 0,
      created_at               INTEGER NOT NULL,
      expires_at               INTEGER NOT NULL,
      resolved_at              INTEGER
    )''',
    'CREATE INDEX IF NOT EXISTS idx_allowance_tx_child_created '
        'ON allowance_transactions(child_user_id, created_at DESC)',
    'CREATE INDEX IF NOT EXISTS idx_allowance_requests_parent_status '
        'ON allowance_requests(parent_user_id, status)',
    'CREATE INDEX IF NOT EXISTS idx_allowance_requests_child_status '
        'ON allowance_requests(child_user_id, status)',
  ];

  static Future<void> createSchema(DatabaseExecutor db) async {
    for (final stmt in _schema) {
      await db.execute(stmt);
    }
  }

  Future<Database> get _database async {
    final db = _db;
    if (db != null) return db;
    final opened = await (_opening ??= _opener());
    _db = opened;
    return opened;
  }

  void _notify(Iterable<AllowanceTable> tables) {
    if (_changes.isClosed) return;
    for (final t in tables) {
      _changes.add(t);
    }
  }

  /// Emits `read()` once on listen and again after every change to [tables].
  /// Reads run one at a time, so a slow read never overtakes a newer one.
  Stream<T> _watch<T>(Set<AllowanceTable> tables, Future<T> Function() read) {
    late StreamController<T> controller;
    StreamSubscription<AllowanceTable>? changesSub;
    StreamSubscription<T>? readsSub;
    final triggers = StreamController<void>();
    controller = StreamController<T>(
      onListen: () {
        readsSub = triggers.stream
            .asyncMap((_) => read())
            .listen(controller.add, onError: controller.addError);
        changesSub = _changes.stream.where(tables.contains).listen((_) {
          if (!triggers.isClosed) triggers.add(null);
        });
        triggers.add(null);
      },
      onCancel: () async {
        await changesSub?.cancel();
        await readsSub?.cancel();
        await triggers.close();
      },
    );
    return controller.stream;
  }

  int get _now => DateTime.now().millisecondsSinceEpoch;

  // ── Family state + children list ────────────────────────────────────────

  Future<FamilyStateModel> getFamilyState() async {
    final db = await _database;
    final rows = await db.query('family_state', where: 'id = 1');
    final children = await _readChildren(db);
    return FamilyStateModel.fromDbMap(
      rows.isEmpty ? null : rows.first,
      children,
    );
  }

  Stream<FamilyState> watchFamilyState() => _watch({
    AllowanceTable.familyState,
    AllowanceTable.children,
  }, getFamilyState);

  /// Writes the `GET /family/me` result: role, parent and the children list.
  /// Children no longer in the list are removed with their cached rows, and
  /// data that no longer fits the role is dropped.
  Future<void> replaceFamily(FamilyState state) async {
    final model = state is FamilyStateModel
        ? state
        : FamilyStateModel(
            role: state.role,
            parent: state.parent,
            children: state.children,
            syncedAt: state.syncedAt,
          );
    final db = await _database;
    final syncedAt = DateTime.fromMillisecondsSinceEpoch(_now);
    final touched = <AllowanceTable>{AllowanceTable.familyState};
    await db.transaction((txn) async {
      final row = FamilyStateModel(
        role: model.role,
        parent: model.parent,
        syncedAt: syncedAt,
      ).toDbMap();
      await txn.insert(
        'family_state',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      final keep = <String>{};
      for (final item in model.childModels) {
        keep.add(item.childId);
        await _upsertChildItem(txn, item, syncedAt);
      }
      final existing = await txn.query('children', columns: ['child_user_id']);
      for (final r in existing) {
        final id = readString(r['child_user_id']);
        if (!keep.contains(id)) {
          await _deleteChildRows(txn, id);
          touched.addAll(const [
            AllowanceTable.settings,
            AllowanceTable.transactions,
            AllowanceTable.requests,
          ]);
        }
      }
      touched.add(AllowanceTable.children);

      if (model.role != FamilyRole.child) {
        final deleted = await txn.delete('child_self');
        if (deleted > 0) touched.add(AllowanceTable.childSelf);
      }
    });
    _notify(touched);
  }

  /// Sets only the role, keeping the parent and children as they are.
  Future<void> setRole(FamilyRole role) async {
    final db = await _database;
    final current = await db.query('family_state', where: 'id = 1');
    final row = current.isEmpty
        ? FamilyStateModel(role: role).toDbMap()
        : (Map<String, Object?>.from(current.first)..['role'] = role.wireName);
    row['synced_at'] = _now;
    await db.insert(
      'family_state',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _notify(const [AllowanceTable.familyState]);
  }

  Future<void> _upsertChildItem(
    DatabaseExecutor txn,
    ChildListItemModel item,
    DateTime syncedAt,
  ) async {
    final rows = await txn.query(
      'children',
      where: 'child_user_id = ?',
      whereArgs: [item.childId],
    );
    if (rows.isEmpty) {
      await txn.insert('children', item.toDbMap(syncedAt: syncedAt));
      return;
    }
    final storedRev = readInt(rows.first['rev']);
    if (item.rev < storedRev) return;
    await txn.update(
      'children',
      item.toDbMap(syncedAt: syncedAt)..remove('child_user_id'),
      where: 'child_user_id = ?',
      whereArgs: [item.childId],
    );
  }

  /// Adds or refreshes one child row (e.g. right after the parent confirms a
  /// link) without touching the rest of the list.
  Future<void> upsertChildItem(ChildListItem item) async {
    final db = await _database;
    final model = item is ChildListItemModel
        ? item
        : ChildListItemModel(
            childId: item.childId,
            name: item.name,
            phoneNumber: item.phoneNumber,
            avatarUrl: item.avatarUrl,
            rev: item.rev,
            balance: item.balance,
            spentToday: item.spentToday,
            cardStatus: item.cardStatus,
            hasPendingRequest: item.hasPendingRequest,
          );
    await db.transaction(
      (txn) => _upsertChildItem(
        txn,
        model,
        DateTime.fromMillisecondsSinceEpoch(_now),
      ),
    );
    _notify(const [AllowanceTable.children]);
  }

  Future<List<ChildListItem>> _readChildren(DatabaseExecutor db) async {
    final rows = await db.query('children', orderBy: 'name COLLATE NOCASE ASC');
    return rows
        .map(ChildListItemModel.fromDbMap)
        .whereType<ChildListItem>()
        .toList(growable: false);
  }

  Future<List<ChildListItem>> getChildren() async =>
      _readChildren(await _database);

  Stream<List<ChildListItem>> watchChildren() =>
      _watch({AllowanceTable.children}, getChildren);

  Future<void> _deleteChildRows(DatabaseExecutor txn, String childId) async {
    await txn.delete(
      'children',
      where: 'child_user_id = ?',
      whereArgs: [childId],
    );
    await txn.delete(
      'allowance_settings',
      where: 'child_user_id = ?',
      whereArgs: [childId],
    );
    await txn.delete(
      'allowance_transactions',
      where: 'child_user_id = ?',
      whereArgs: [childId],
    );
    await txn.delete(
      'allowance_requests',
      where: 'child_user_id = ?',
      whereArgs: [childId],
    );
  }

  /// Parent side: forget a child and everything cached about them (unlink).
  Future<void> removeChild(String childId) async {
    final db = await _database;
    await db.transaction((txn) => _deleteChildRows(txn, childId));
    _notify(const [
      AllowanceTable.children,
      AllowanceTable.settings,
      AllowanceTable.transactions,
      AllowanceTable.requests,
    ]);
  }

  // ── Parent wallet ───────────────────────────────────────────────────────

  Future<void> upsertParentWallet(ParentWallet wallet) async {
    final db = await _database;
    final model = WalletBalanceModel(
      accountId: wallet.accountId,
      balance: wallet.balance,
      frozen: wallet.frozen,
      syncedAt: DateTime.fromMillisecondsSinceEpoch(_now),
    );
    await db.transaction((txn) async {
      await txn.delete(
        'parent_wallet',
        where: 'account_id != ?',
        whereArgs: [wallet.accountId],
      );
      await txn.insert(
        'parent_wallet',
        model.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    _notify(const [AllowanceTable.parentWallet]);
  }

  Future<ParentWallet?> getParentWallet() async {
    final db = await _database;
    final rows = await db.query('parent_wallet', limit: 1);
    return rows.isEmpty ? null : WalletBalanceModel.fromDbMap(rows.first);
  }

  Stream<ParentWallet?> watchParentWallet() =>
      _watch({AllowanceTable.parentWallet}, getParentWallet);

  // ── Child summaries (parent side) ───────────────────────────────────────

  /// Returns false when [summary] is older than the cached one (rev guard).
  /// An equal rev is accepted so a REST refresh after midnight can update
  /// day-scoped figures that changed without a rev bump.
  Future<bool> upsertChildSummary(ChildSummary summary) async {
    final db = await _database;
    final syncedAt = DateTime.fromMillisecondsSinceEpoch(_now);
    final model = ChildSummaryModel.fromEntity(summary, syncedAt: syncedAt);
    var written = false;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'children',
        where: 'child_user_id = ?',
        whereArgs: [summary.childId],
      );
      if (rows.isNotEmpty && summary.rev < readInt(rows.first['rev'])) return;
      final existingItem = rows.isEmpty
          ? null
          : ChildListItemModel.fromDbMap(rows.first);
      final item = ChildListItemModel.mergeSummary(
        existingItem ??
            ChildListItemModel(
              childId: summary.childId,
              name: summary.childName,
              rev: summary.rev,
              balance: summary.balance,
              spentToday: summary.spentToday,
              cardStatus: summary.cardStatus,
              hasPendingRequest: summary.pendingRequest != null,
            ),
        summary,
      );
      await txn.insert('children', {
        ...item.toDbMap(syncedAt: syncedAt),
        ...model.toDbMap(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      written = true;
    });
    if (written) _notify(const [AllowanceTable.children]);
    return written;
  }

  Future<ChildSummary?> getChildSummary(String childId) async {
    final db = await _database;
    final rows = await db.query(
      'children',
      where: 'child_user_id = ?',
      whereArgs: [childId],
    );
    return rows.isEmpty ? null : ChildSummaryModel.fromDbMap(rows.first);
  }

  Stream<ChildSummary?> watchChildSummary(String childId) =>
      _watch({AllowanceTable.children}, () => getChildSummary(childId));

  // ── Child's own view ────────────────────────────────────────────────────

  Future<bool> upsertChildSelfSummary(ChildSummary summary) async {
    final db = await _database;
    final syncedAt = _now;
    final model = ChildSummaryModel.fromEntity(summary);
    var written = false;
    await db.transaction((txn) async {
      final rows = await txn.query('child_self', where: 'id = 1');
      if (rows.isNotEmpty) {
        final row = rows.first;
        final sameChild = readString(row['child_user_id']) == summary.childId;
        if (sameChild && summary.rev < readInt(row['rev'])) return;
        await txn.update('child_self', {
          'child_user_id': summary.childId,
          'summary_json': model.toDbMap()['summary_json'],
          'settings_json': sameChild ? row['settings_json'] : null,
          'rev': summary.rev,
          'synced_at': syncedAt,
        }, where: 'id = 1');
      } else {
        await txn.insert('child_self', {
          'id': 1,
          'child_user_id': summary.childId,
          'summary_json': model.toDbMap()['summary_json'],
          'rev': summary.rev,
          'synced_at': syncedAt,
        });
      }
      written = true;
    });
    if (written) _notify(const [AllowanceTable.childSelf]);
    return written;
  }

  Future<void> upsertChildSelfSettings(AllowanceSettings settings) async {
    final db = await _database;
    final json = AllowanceSettingsModel.fromEntity(
      settings,
    ).toDbMap()['settings_json'];
    await db.transaction((txn) async {
      final rows = await txn.query('child_self', where: 'id = 1');
      if (rows.isEmpty) {
        await txn.insert('child_self', {
          'id': 1,
          'child_user_id': settings.childId,
          'settings_json': json,
          'rev': 0,
          'synced_at': _now,
        });
      } else {
        await txn.update('child_self', {
          'settings_json': json,
          'synced_at': _now,
        }, where: 'id = 1');
      }
    });
    _notify(const [AllowanceTable.childSelf]);
  }

  Future<ChildSelf?> getChildSelf() async {
    final db = await _database;
    final rows = await db.query('child_self', where: 'id = 1');
    if (rows.isEmpty) return null;
    final row = rows.first;
    return ChildSelf(
      childUserId: readString(row['child_user_id']),
      summary: ChildSummaryModel.fromDbMap(row),
      settings: AllowanceSettingsModel.fromDbMap(row),
      syncedAt: readDate(row['synced_at']),
    );
  }

  Stream<ChildSelf?> watchChildSelf() =>
      _watch({AllowanceTable.childSelf}, getChildSelf);

  Future<void> clearChildSelf() async {
    final db = await _database;
    await db.delete('child_self');
    _notify(const [AllowanceTable.childSelf]);
  }

  // ── Settings (parent side, per child) ───────────────────────────────────

  Future<void> upsertSettings(AllowanceSettings settings) async {
    final db = await _database;
    await db.insert(
      'allowance_settings',
      AllowanceSettingsModel.fromEntity(
        settings,
      ).toDbMap(syncedAt: DateTime.fromMillisecondsSinceEpoch(_now)),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _notify(const [AllowanceTable.settings]);
  }

  Future<AllowanceSettings?> getSettings(String childId) async {
    final db = await _database;
    final rows = await db.query(
      'allowance_settings',
      where: 'child_user_id = ?',
      whereArgs: [childId],
    );
    return rows.isEmpty ? null : AllowanceSettingsModel.fromDbMap(rows.first);
  }

  Stream<AllowanceSettings?> watchSettings(String childId) =>
      _watch({AllowanceTable.settings}, () => getSettings(childId));

  // ── Transactions ────────────────────────────────────────────────────────

  Future<void> upsertTransactions(Iterable<ActivityItem> items) async {
    if (items.isEmpty) return;
    final db = await _database;
    final batch = db.batch();
    for (final item in items) {
      final model = item is ActivityItemModel
          ? item
          : ActivityItemModel(
              id: item.id,
              childId: item.childId,
              occurredAt: item.occurredAt,
              kind: item.kind,
              direction: item.direction,
              amount: item.amount,
              merchantName: item.merchantName,
              category: item.category,
              declineReason: item.declineReason,
              requestId: item.requestId,
              payoutId: item.payoutId,
              note: item.note,
              initiator: item.initiator,
            );
      batch.insert(
        'allowance_transactions',
        model.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
    _notify(const [AllowanceTable.transactions]);
  }

  Future<List<ActivityItem>> getTransactions(
    String childId, {
    int? limit,
  }) async {
    final db = await _database;
    final rows = await db.query(
      'allowance_transactions',
      where: 'child_user_id = ?',
      whereArgs: [childId],
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(ActivityItemModel.fromDbMap).toList(growable: false);
  }

  Stream<List<ActivityItem>> watchTransactions(String childId, {int? limit}) =>
      _watch({
        AllowanceTable.transactions,
      }, () => getTransactions(childId, limit: limit));

  // ── Requests ────────────────────────────────────────────────────────────

  /// Inserts or replaces by server id. A request never moves back from a
  /// final status to `pending` (constitution II state promotion).
  Future<void> upsertRequests(Iterable<AllowanceRequest> requests) async {
    if (requests.isEmpty) return;
    final db = await _database;
    await db.transaction((txn) async {
      for (final request in requests) {
        if (!request.status.isTerminal) {
          final rows = await txn.query(
            'allowance_requests',
            columns: ['status'],
            where: 'id = ?',
            whereArgs: [request.id],
          );
          if (rows.isNotEmpty &&
              RequestStatus.fromWire(
                readStringOrNull(rows.first['status']),
              ).isTerminal) {
            continue;
          }
        }
        await txn.insert(
          'allowance_requests',
          AllowanceRequestModel.fromEntity(request).toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    _notify(const [AllowanceTable.requests]);
  }

  Future<AllowanceRequest?> getRequest(String id) async {
    final db = await _database;
    final rows = await db.query(
      'allowance_requests',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : AllowanceRequestModel.fromDbMap(rows.first);
  }

  /// Parent side: after a full pending list was loaded, drops cached rows that
  /// still say `pending` but are not in [keepIds] (they were answered or
  /// expired while this device was away).
  Future<void> pruneMissingPending(Set<String> keepIds) async {
    final db = await _database;
    final rows = await db.query(
      'allowance_requests',
      columns: ['id'],
      where: 'status = ?',
      whereArgs: [RequestStatus.pending.wireName],
    );
    final stale = rows
        .map((r) => readString(r['id']))
        .where((id) => !keepIds.contains(id))
        .toList();
    if (stale.isEmpty) return;
    await db.transaction((txn) async {
      for (final id in stale) {
        await txn.delete(
          'allowance_requests',
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
    _notify(const [AllowanceTable.requests]);
  }

  Future<List<AllowanceRequest>> getPendingRequests() async {
    final db = await _database;
    final rows = await db.query(
      'allowance_requests',
      where: 'status = ?',
      whereArgs: [RequestStatus.pending.wireName],
      orderBy: 'created_at DESC',
    );
    return rows.map(AllowanceRequestModel.fromDbMap).toList(growable: false);
  }

  Stream<List<AllowanceRequest>> watchPendingRequests() =>
      _watch({AllowanceTable.requests}, getPendingRequests);

  Future<List<AllowanceRequest>> getMyRequests() async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT r.* FROM allowance_requests r '
      'JOIN child_self s ON s.child_user_id = r.child_user_id '
      'ORDER BY r.created_at DESC',
    );
    return rows.map(AllowanceRequestModel.fromDbMap).toList(growable: false);
  }

  Stream<List<AllowanceRequest>> watchMyRequests() => _watch({
    AllowanceTable.requests,
    AllowanceTable.childSelf,
  }, getMyRequests);

  // ── Logout ──────────────────────────────────────────────────────────────

  Future<void> clearAll() async {
    final db = await _database;
    await db.transaction((txn) async {
      for (final table in const [
        'family_state',
        'parent_wallet',
        'children',
        'child_self',
        'allowance_settings',
        'allowance_transactions',
        'allowance_requests',
      ]) {
        await txn.delete(table);
      }
    });
    _notify(AllowanceTable.values);
  }

  @visibleForTesting
  Future<void> dispose() async {
    await _changes.close();
    await _db?.close();
    _db = null;
    _opening = null;
  }
}
