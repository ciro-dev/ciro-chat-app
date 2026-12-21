import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'fuel_evidence_cache_manager.dart';

enum FuelTable {
  cars('fuel_cars'),
  prices('fuel_prices'),
  stations('fuel_stations'),
  transactions('fuel_transactions'),
  invitations('fuel_invitations'),
  people('fuel_people'),
  activeSession('fuel_active_session'),
  prefs('fuel_prefs');

  const FuelTable(this.sqlName);

  final String sqlName;
}

/// Offline cache for Ciro Fuel in its own SQLite file (research R18).
///
/// Rows come only from server responses; nothing here is ever sent back
/// (constitution III, online-only writes). `clearAll()` empties every table,
/// the evidence cache and the temp evidence folder, and emits once per table
/// without closing the stream: this singleton serves the next login too
/// (constitution V-A step 8).
@lazySingleton
class FuelLocalDataSource {
  FuelLocalDataSource(FuelEvidenceCacheManager evidenceCache)
    : _opener = _openDefault,
      _clearEvidenceCache = evidenceCache.emptyCache,
      _tempDir = getTemporaryDirectory;

  @visibleForTesting
  FuelLocalDataSource.withOpener(
    Future<Database> Function() opener, {
    required Future<void> Function() clearEvidenceCache,
    required Future<Directory> Function() tempDir,
  }) : _opener = opener,
       _clearEvidenceCache = clearEvidenceCache,
       _tempDir = tempDir;

  static const String databaseName = 'ciro_fuel.db';

  /// 2: `fuel_active_session.tank_level_before_ml`.
  /// 3: `fuel_prefs` (the Fuel home side, FR-002).
  /// 4: `fuel_cars.tag_suffix` (the owner's paired tag, FR-069).
  /// 5: `fuel_active_session.before_reading_json`, the step 1 values this
  /// phone sent, for the step 4 review (R40). Never the car's code (G-38).
  static const int schemaVersion = 5;
  static const String evidenceFolder = 'fuel_evidence';

  final Future<Database> Function() _opener;
  final Future<void> Function() _clearEvidenceCache;
  final Future<Directory> Function() _tempDir;
  final StreamController<FuelTable> _changes =
      StreamController<FuelTable>.broadcast();

  Database? _db;
  Future<Database>? _opening;

  static Future<Database> _openDefault() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      join(dir, databaseName),
      version: schemaVersion,
      onCreate: (db, _) => createSchema(db),
      onUpgrade: upgradeSchema,
    );
  }

  static const List<String> _schema = [
    '''
    CREATE TABLE IF NOT EXISTS fuel_cars (
      id TEXT PRIMARY KEY,
      relation TEXT NOT NULL,
      owner_id TEXT NOT NULL,
      owner_name TEXT, owner_avatar_url TEXT,
      brand TEXT NOT NULL, model TEXT NOT NULL,
      license_plate TEXT NOT NULL,
      vehicle_category TEXT NOT NULL,
      fuel_type TEXT,
      tank_capacity_ml INTEGER,
      lifetime_km INTEGER NOT NULL,
      image_url TEXT,
      is_active INTEGER NOT NULL,
      has_tag INTEGER NOT NULL,
      tag_suffix TEXT,
      driver_ids TEXT NOT NULL,
      ownership_category TEXT,
      ownership_id TEXT,
      updated_at TEXT NOT NULL,
      synced_at INTEGER NOT NULL
    )''',
    'CREATE INDEX IF NOT EXISTS idx_fuel_cars_relation ON fuel_cars(relation)',
    '''
    CREATE TABLE IF NOT EXISTS fuel_prices (
      fuel_type TEXT PRIMARY KEY,
      price_milli INTEGER NOT NULL,
      updated_at TEXT NOT NULL,
      synced_at INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE IF NOT EXISTS fuel_stations (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL, address TEXT NOT NULL,
      lat REAL NOT NULL, lng REAL NOT NULL,
      fuel_types TEXT NOT NULL,
      is_active INTEGER NOT NULL,
      synced_at INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE IF NOT EXISTS fuel_transactions (
      id TEXT PRIMARY KEY,
      owner_id TEXT NOT NULL, car_id TEXT NOT NULL,
      driver_id TEXT NOT NULL, station_id TEXT NOT NULL,
      verification_id TEXT NOT NULL,
      fuel_type TEXT NOT NULL,
      amount_halalas INTEGER NOT NULL,
      liters_ml INTEGER NOT NULL,
      status TEXT NOT NULL,
      failure_reason TEXT,
      detail_json TEXT,
      created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
      synced_at INTEGER NOT NULL
    )''',
    'CREATE INDEX IF NOT EXISTS idx_fuel_tx_owner_created ON fuel_transactions(owner_id, created_at DESC)',
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_fuel_tx_verification ON fuel_transactions(verification_id)',
    '''
    CREATE TABLE IF NOT EXISTS fuel_invitations (
      id TEXT PRIMARY KEY,
      direction TEXT NOT NULL,
      owner_id TEXT NOT NULL, driver_id TEXT NOT NULL, car_id TEXT NOT NULL,
      status TEXT NOT NULL,
      car_json TEXT,
      counterpart_name TEXT, counterpart_avatar_url TEXT,
      created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
      synced_at INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE IF NOT EXISTS fuel_people (
      id TEXT PRIMARY KEY,
      name TEXT, avatar_url TEXT,
      synced_at INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE IF NOT EXISTS fuel_active_session (
      id TEXT PRIMARY KEY,
      car_json TEXT NOT NULL,
      station_json TEXT NOT NULL,
      status TEXT NOT NULL,
      server_updated_at TEXT NOT NULL,
      accepted_readings_json TEXT,
      started_by_owner INTEGER NOT NULL,
      saved_at INTEGER NOT NULL,
      tank_level_before_ml INTEGER,
      before_reading_json TEXT
    )''',
    _prefsTable,
    '''
    CREATE TABLE IF NOT EXISTS fuel_sync_meta (
      collection TEXT PRIMARY KEY,
      last_synced_at INTEGER NOT NULL
    )''',
  ];

  static const String _prefsTable = '''
    CREATE TABLE IF NOT EXISTS fuel_prefs (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )''';

  @visibleForTesting
  static Future<void> createSchema(Database db) async {
    for (final sql in _schema) {
      await db.execute(sql);
    }
  }

  /// Adds what each version brought. The tables are a cache: nothing here
  /// moves data.
  @visibleForTesting
  static Future<void> upgradeSchema(Database db, int from, int to) async {
    if (from < 2) {
      await db.execute(
        'ALTER TABLE fuel_active_session ADD COLUMN tank_level_before_ml INTEGER',
      );
    }
    if (from < 3) await db.execute(_prefsTable);
    if (from < 4 && to >= 4) {
      await db.execute('ALTER TABLE fuel_cars ADD COLUMN tag_suffix TEXT');
    }
    if (from < 5 && to >= 5) {
      await db.execute(
        'ALTER TABLE fuel_active_session ADD COLUMN before_reading_json TEXT',
      );
    }
  }

  Future<Database> get _database async {
    if (_db != null) return _db!;
    _opening ??= _opener().then((db) => _db = db);
    return _opening!;
  }

  /// Emits the table that just changed.
  Stream<FuelTable> get changes => _changes.stream;

  Stream<FuelTable> watch(FuelTable table) =>
      _changes.stream.where((t) => t == table);

  void _emit(FuelTable table) {
    if (!_changes.isClosed) _changes.add(table);
  }

  Future<List<Map<String, Object?>>> read(
    FuelTable table, {
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
  }) async {
    final db = await _database;
    return db.query(
      table.sqlName,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
    );
  }

  Future<void> upsert(FuelTable table, List<Map<String, Object?>> rows) async {
    if (rows.isEmpty) return;
    final db = await _database;
    await db.transaction((txn) async {
      for (final row in rows) {
        await txn.insert(
          table.sqlName,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    _emit(table);
  }

  /// Deletes the rows matching [where] (all rows when null), then inserts
  /// [rows], in one transaction.
  Future<void> replace(
    FuelTable table,
    List<Map<String, Object?>> rows, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete(table.sqlName, where: where, whereArgs: whereArgs);
      for (final row in rows) {
        await txn.insert(
          table.sqlName,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    _emit(table);
  }

  Future<void> delete(
    FuelTable table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    final db = await _database;
    await db.delete(table.sqlName, where: where, whereArgs: whereArgs);
    _emit(table);
  }

  Future<void> markSynced(String collection, {DateTime? at}) async {
    final db = await _database;
    await db.insert('fuel_sync_meta', {
      'collection': collection,
      'last_synced_at': (at ?? DateTime.now()).millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<DateTime?> lastSyncedAt(String collection) async {
    final db = await _database;
    final rows = await db.query(
      'fuel_sync_meta',
      where: 'collection = ?',
      whereArgs: [collection],
    );
    if (rows.isEmpty) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      rows.first['last_synced_at']! as int,
    );
  }

  /// The single remembered open session (FR-056), or `null`.
  Future<Map<String, Object?>?> readActiveSession() async {
    final rows = await read(FuelTable.activeSession);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> saveActiveSession(Map<String, Object?> row) =>
      replace(FuelTable.activeSession, [row]);

  Future<void> clearActiveSession() => delete(FuelTable.activeSession);

  /// A choice made on this phone (not server data), or `null`. Emptied by
  /// [clearAll] with the rest.
  Future<String?> readPref(String key) async {
    final rows = await read(
      FuelTable.prefs,
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> writePref(String key, String value) => upsert(FuelTable.prefs, [
    {'key': key, 'value': value},
  ]);

  /// Constitution V-A step 8. Does not close [changes].
  Future<void> clearAll() async {
    final db = await _database;
    await db.transaction((txn) async {
      for (final t in FuelTable.values) {
        await txn.delete(t.sqlName);
      }
      await txn.delete('fuel_sync_meta');
    });
    try {
      await _clearEvidenceCache();
    } catch (e) {
      debugPrint('[FuelLocalDataSource] evidence cache clear failed: $e');
    }
    try {
      final dir = Directory(join((await _tempDir()).path, evidenceFolder));
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      debugPrint('[FuelLocalDataSource] evidence folder delete failed: $e');
    }
    for (final t in FuelTable.values) {
      _emit(t);
    }
  }
}
