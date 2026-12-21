import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/socket_service.dart';
import '../../../../core/services/watch_session_service.dart';
import '../../domain/entities/allowance_request.dart';
import '../../domain/entities/family_role.dart';
import '../../domain/repositories/allowance_repository.dart';
import '../../domain/repositories/family_repository.dart';
import '../datasources/allowance_local_data_source.dart';
import '../models/activity_item_model.dart';
import '../models/allowance_request_model.dart';
import '../models/child_summary_model.dart';
import '../models/json_read.dart';
import '../models/link_code_model.dart';
import 'allowance_event_bus.dart';

/// Applies allowance socket events and pushes to the local cache
/// (contracts/socket-events.md). Every payload write goes through the
/// local data source's rev guard, so duplicate or out-of-order events are
/// harmless. Started after auth is verified, stopped on logout.
@lazySingleton
class AllowanceRealtimeSync {
  AllowanceRealtimeSync(
    this._socket,
    this._local,
    this._familyRepository,
    this._allowanceRepository,
    this._events,
    this._watchSession,
  );

  final SocketService _socket;
  final AllowanceLocalDataSource _local;
  final FamilyRepository _familyRepository;
  final AllowanceRepository _allowanceRepository;
  final AllowanceEventBus _events;
  final WatchSessionService _watchSession;

  bool _started = false;

  bool get isStarted => _started;

  void start() {
    if (_started) return;
    _started = true;
    _socket.addAllowanceUpdatedListener(_onAllowanceUpdatedEvent);
    _socket.addAllowanceRequestCreatedListener(_onRequestCreatedEvent);
    _socket.addAllowanceRequestResolvedListener(_onRequestResolvedEvent);
    _socket.addFamilyLinkClaimedListener(_onFamilyLinkClaimedEvent);
    _watchSession.attach().ignore();
    _familyRepository
        .refresh()
        .then((_) => _ensureWatchSessionIfChild())
        .ignore();
  }

  void stop() {
    if (!_started) return;
    _started = false;
    _socket.removeAllowanceUpdatedListener(_onAllowanceUpdatedEvent);
    _socket.removeAllowanceRequestCreatedListener(_onRequestCreatedEvent);
    _socket.removeAllowanceRequestResolvedListener(_onRequestResolvedEvent);
    _socket.removeFamilyLinkClaimedListener(_onFamilyLinkClaimedEvent);
    _watchSession.detach();
  }

  // Socket callbacks are synchronous; the async work is fire-and-forget with
  // its own error logging (constitution VII silent failures).
  void _onAllowanceUpdatedEvent(Map<String, dynamic> data) =>
      _run('allowanceUpdated', () => onAllowanceUpdated(data));
  void _onRequestCreatedEvent(Map<String, dynamic> data) =>
      _run('allowanceRequestCreated', () => onRequestCreated(data));
  void _onRequestResolvedEvent(Map<String, dynamic> data) =>
      _run('allowanceRequestResolved', () => onRequestResolved(data));
  void _onFamilyLinkClaimedEvent(Map<String, dynamic> data) =>
      _run('familyLinkClaimed', () async => onFamilyLinkClaimed(data));

  void _run(String event, Future<void> Function() body) {
    body().catchError((Object e) {
      debugPrint('[AllowanceRealtimeSync] $event failed: $e');
    });
  }

  /// A linked child with a paired watch gets the watch's own session once
  /// (on app start and after linking; research R8).
  Future<void> _ensureWatchSessionIfChild() async {
    if ((await _local.getFamilyState()).role == FamilyRole.child) {
      await _watchSession.ensureWatchSession();
    }
  }

  Future<FamilyRole> _currentRole() async {
    var role = (await _local.getFamilyState()).role;
    if (role == FamilyRole.none) {
      await _familyRepository.refresh();
      role = (await _local.getFamilyState()).role;
    }
    return role;
  }

  // ── allowanceUpdated ────────────────────────────────────────────────────

  @visibleForTesting
  Future<void> onAllowanceUpdated(Map<String, dynamic> data) async {
    final childId = readString(data['childId']);
    final reason = readString(data['reason']);
    if (childId.isEmpty) return;

    final role = await _currentRole();
    final summary = readMap(data['summary']);
    if (summary != null) {
      final model = ChildSummaryModel.fromJson(summary);
      if (role == FamilyRole.child) {
        await _local.upsertChildSelfSummary(model);
        // Optional hint: the watch refreshes sooner while it is reachable.
        _watchSession.sendRefreshHint(childId, model.rev).ignore();
      } else if (role == FamilyRole.parent) {
        await _local.upsertChildSummary(model);
      }
    }
    final transaction = readMap(data['transaction']);
    if (transaction != null) {
      await _local.upsertTransactions([
        ActivityItemModel.fromJson(transaction, childId: childId),
      ]);
    }

    switch (reason) {
      case 'linked':
        await onLinked(childId, role);
      case 'settings':
        await onSettingsChanged(childId, role);
      case 'unlinked':
        await onUnlinked(childId, role);
      default:
        break;
    }
  }

  @visibleForTesting
  Future<void> onLinked(String childId, FamilyRole previousRole) async {
    await _familyRepository.refresh();
    final role = (await _local.getFamilyState()).role;
    if (role == FamilyRole.child) {
      await _allowanceRepository.refreshMySummary();
      await _allowanceRepository.refreshMySettings();
      await _watchSession.ensureWatchSession();
    }
  }

  @visibleForTesting
  Future<void> onSettingsChanged(String childId, FamilyRole role) async {
    if (role == FamilyRole.child) {
      await _allowanceRepository.refreshMySettings();
    } else if (role == FamilyRole.parent) {
      await _allowanceRepository.refreshChildSettings(childId);
    }
  }

  /// US8: the cache is cleaned first, without waiting for the network, so the
  /// wallet switches back to `WalletHomeScreen` at once (US8-2).
  ///  - child: `child_self` goes, the role becomes `none`, the watch is cleared;
  ///  - parent: the child's row, transactions and requests go.
  @visibleForTesting
  Future<void> onUnlinked(String childId, FamilyRole role) async {
    if (role == FamilyRole.child) {
      await _local.clearChildSelf();
      await _local.removeChild(childId);
      await _local.setRole(FamilyRole.none);
      await _watchSession.clear();
    } else if (role == FamilyRole.parent) {
      await _local.removeChild(childId);
    }
    // Brings the real role and list (a parent may still have other children).
    await _familyRepository.refresh();
  }

  // ── Requests ────────────────────────────────────────────────────────────

  @visibleForTesting
  Future<void> onRequestCreated(Map<String, dynamic> data) async {
    final request = await _upsertRequest(data);
    if (request != null) await _refreshSummaryFor(request);
  }

  @visibleForTesting
  Future<void> onRequestResolved(Map<String, dynamic> data) async {
    final request = await _upsertRequest(data);
    if (request == null) return;
    // An approval is followed by allowanceUpdated{request_approved}, which
    // carries the new summary. Declines, expiry and cancels carry none, so
    // the pending / last-answered request is refreshed here.
    if (request.status != RequestStatus.approved &&
        request.status != RequestStatus.partiallyApproved) {
      await _refreshSummaryFor(request);
    }
  }

  Future<AllowanceRequest?> _upsertRequest(Map<String, dynamic> data) async {
    final raw = readMap(data['request']);
    if (raw == null) return null;
    final request = AllowanceRequestModel.fromJson(raw);
    await _local.upsertRequests([request]);
    return request;
  }

  Future<void> _refreshSummaryFor(AllowanceRequest request) async {
    final role = (await _local.getFamilyState()).role;
    if (role == FamilyRole.child) {
      await _allowanceRepository.refreshMySummary();
    } else if (role == FamilyRole.parent && request.childId.isNotEmpty) {
      await _allowanceRepository.refreshChildSummary(request.childId);
    }
  }

  // ── familyLinkClaimed ───────────────────────────────────────────────────

  @visibleForTesting
  void onFamilyLinkClaimed(Map<String, dynamic> data) {
    final claim = LinkClaimModel.fromJson(data);
    if (claim != null) _events.addLinkClaim(claim);
  }

  // ── Push ────────────────────────────────────────────────────────────────

  /// An `allowance.*` push arrived: refresh the affected child, because the
  /// socket may have been down (app in background).
  Future<void> handlePush(Map<String, dynamic> data) async {
    try {
      final role = (await _local.getFamilyState()).role;
      if (role == FamilyRole.child) {
        await _allowanceRepository.refreshMySummary();
        return;
      }
      final childId = readStringOrNull(data['childId']);
      if (role == FamilyRole.parent && childId != null) {
        await _allowanceRepository.refreshChildSummary(childId);
      } else {
        await _familyRepository.refresh();
      }
    } catch (e) {
      debugPrint('[AllowanceRealtimeSync] handlePush failed: $e');
    }
  }
}
