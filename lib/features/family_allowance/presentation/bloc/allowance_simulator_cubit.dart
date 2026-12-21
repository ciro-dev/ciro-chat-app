import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/services/idempotency_key_service.dart';
import '../../domain/entities/activity_item.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import '../../domain/entities/money.dart';
import '../../domain/entities/simulation.dart';
import '../../domain/entities/spending_category.dart';
import '../../domain/repositories/allowance_dev_repository.dart';
import '../../domain/repositories/family_repository.dart';
import '../widgets/allowance_error_text.dart';

enum SimulatorResultKind { purchase, refund, topUp, job }

/// One line of the simulator's results list.
class SimulatorResult extends Equatable {
  final int id;
  final SimulatorResultKind kind;
  final String label;
  final Money? amount;

  /// Purchases only.
  final bool? approved;
  final DeclineReason? declineReason;

  /// Refunds only.
  final RefundRecipient? creditedTo;

  /// Jobs only.
  final String? job;
  final int? processed;

  /// Backend error code when the request failed.
  final String? errorCode;

  /// Figures after the action, when the response carried a summary.
  final Money? balance;
  final Money? spentToday;
  final Money? availableToday;

  const SimulatorResult({
    required this.id,
    required this.kind,
    this.label = '',
    this.amount,
    this.approved,
    this.declineReason,
    this.creditedTo,
    this.job,
    this.processed,
    this.errorCode,
    this.balance,
    this.spentToday,
    this.availableToday,
  });

  @override
  List<Object?> get props => [
    id,
    kind,
    label,
    amount,
    approved,
    declineReason,
    creditedTo,
    job,
    processed,
    errorCode,
    balance,
    spentToday,
    availableToday,
  ];
}

/// An approved simulated purchase that can still be refunded.
class SimulatedPurchaseRecord extends Equatable {
  final String transactionId;
  final String merchantName;
  final Money amount;
  final Money remaining;

  const SimulatedPurchaseRecord({
    required this.transactionId,
    required this.merchantName,
    required this.amount,
    required this.remaining,
  });

  SimulatedPurchaseRecord withRemaining(Money remaining) =>
      SimulatedPurchaseRecord(
        transactionId: transactionId,
        merchantName: merchantName,
        amount: amount,
        remaining: remaining,
      );

  @override
  List<Object?> get props => [transactionId, merchantName, amount, remaining];
}

class AllowanceSimulatorState extends Equatable {
  final FamilyRole role;
  final List<ChildListItem> children;

  /// Parent role: the child the events target. Null for a child (own card).
  final String? selectedChildId;
  final bool busy;
  final List<SimulatorResult> results;
  final List<SimulatedPurchaseRecord> purchases;

  /// `amount` (local validation), `noChild`, or a backend code.
  final String? errorCode;

  const AllowanceSimulatorState({
    this.role = FamilyRole.none,
    this.children = const [],
    this.selectedChildId,
    this.busy = false,
    this.results = const [],
    this.purchases = const [],
    this.errorCode,
  });

  List<SimulatedPurchaseRecord> get refundable =>
      purchases.where((p) => p.remaining.isPositive).toList(growable: false);

  bool get canTarget =>
      role == FamilyRole.child ||
      (role == FamilyRole.parent && selectedChildId != null);

  AllowanceSimulatorState copyWith({
    FamilyRole? role,
    List<ChildListItem>? children,
    String? selectedChildId,
    bool? busy,
    List<SimulatorResult>? results,
    List<SimulatedPurchaseRecord>? purchases,
    String? errorCode,
    bool clearError = false,
  }) => AllowanceSimulatorState(
    role: role ?? this.role,
    children: children ?? this.children,
    selectedChildId: selectedChildId ?? this.selectedChildId,
    busy: busy ?? this.busy,
    results: results ?? this.results,
    purchases: purchases ?? this.purchases,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
  );

  @override
  List<Object?> get props => [
    role,
    children,
    selectedChildId,
    busy,
    results,
    purchases,
    errorCode,
  ];
}

/// The hidden simulator (FR-060–062): single and simultaneous purchases,
/// refunds, parent top-ups and scheduled jobs. It exists only in builds
/// compiled with `ENABLE_DEV_TOOLS`. It skips the biometric check on purpose:
/// it moves simulated money and must be able to fire requests together.
@injectable
class AllowanceSimulatorCubit extends Cubit<AllowanceSimulatorState> {
  AllowanceSimulatorCubit(this._repository, this._familyRepository, this._keys)
    : super(const AllowanceSimulatorState());

  final AllowanceDevRepository _repository;
  final FamilyRepository _familyRepository;
  final IdempotencyKeyService _keys;

  static const int maxSimultaneous = 50;

  int _nextId = 0;
  int _inFlight = 0;

  Future<void> start() async {
    final family = await _familyRepository.getCachedFamilyState();
    if (isClosed) return;
    emit(
      state.copyWith(
        role: family.role,
        children: family.children,
        selectedChildId:
            family.role == FamilyRole.parent && family.children.isNotEmpty
            ? family.children.first.childId
            : null,
      ),
    );
  }

  void selectChild(String childId) =>
      emit(state.copyWith(selectedChildId: childId, clearError: true));

  // ── Purchases ───────────────────────────────────────────────────────────

  Future<void> purchase({
    required String merchantName,
    required SpendingCategory category,
    required Money amount,
  }) => purchaseSimultaneous(
    count: 1,
    merchantName: merchantName,
    category: category,
    amount: amount,
  );

  /// Fires [count] independent purchase requests at the same moment. There is
  /// no batch endpoint, so the server sees real concurrency (FR-062): every
  /// request is started before any is awaited.
  Future<void> purchaseSimultaneous({
    required int count,
    required String merchantName,
    required SpendingCategory category,
    required Money amount,
  }) async {
    if (!_validTarget() || !_validAmount(amount)) return;
    final n = count.clamp(1, maxSimultaneous);
    final childId = state.selectedChildId;
    _begin();
    final futures = List.generate(
      n,
      (_) => _repository.simulatePurchase(
        childId: childId,
        merchantName: merchantName,
        category: category,
        amount: amount,
      ),
    );
    final outcomes = await Future.wait(futures);
    if (isClosed) return;

    final results = <SimulatorResult>[];
    final added = <SimulatedPurchaseRecord>[];
    for (final outcome in outcomes) {
      outcome.fold(
        (failure) => results.add(
          SimulatorResult(
            id: _nextId++,
            kind: SimulatorResultKind.purchase,
            label: merchantName,
            amount: amount,
            errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
          ),
        ),
        (purchase) {
          final summary = purchase.summary;
          results.add(
            SimulatorResult(
              id: _nextId++,
              kind: SimulatorResultKind.purchase,
              label: merchantName,
              amount: amount,
              approved: purchase.approved,
              declineReason: purchase.declineReason,
              balance: summary?.balance,
              spentToday: summary?.spentToday,
              availableToday: summary?.availableToday,
            ),
          );
          if (purchase.approved && purchase.transactionId.isNotEmpty) {
            added.insert(
              0,
              SimulatedPurchaseRecord(
                transactionId: purchase.transactionId,
                merchantName: merchantName,
                amount: amount,
                remaining: amount,
              ),
            );
          }
        },
      );
    }
    _finish(results: results, addedPurchases: added);
  }

  // ── Refunds ─────────────────────────────────────────────────────────────

  Future<void> refund({
    required String originalTransactionId,
    required Money amount,
  }) async {
    if (!_validTarget()) return;
    final index = state.purchases.indexWhere(
      (p) => p.transactionId == originalTransactionId,
    );
    final original = index < 0 ? null : state.purchases[index];
    if (original == null || !amount.isPositive || amount > original.remaining) {
      emit(state.copyWith(errorCode: 'amount'));
      return;
    }
    _begin();
    final outcome = await _repository.simulateRefund(
      childId: state.selectedChildId,
      originalTransactionId: originalTransactionId,
      amount: amount,
    );
    if (isClosed) return;
    var refunded = false;
    final result = outcome.fold(
      (failure) => SimulatorResult(
        id: _nextId++,
        kind: SimulatorResultKind.refund,
        label: original.merchantName,
        amount: amount,
        errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
      ),
      (refund) {
        refunded = true;
        final summary = refund.summary;
        return SimulatorResult(
          id: _nextId++,
          kind: SimulatorResultKind.refund,
          label: original.merchantName,
          amount: amount,
          creditedTo: refund.creditedTo,
          balance: summary?.balance,
          spentToday: summary?.spentToday,
          availableToday: summary?.availableToday,
        );
      },
    );
    _finish(
      results: [result],
      refunded: refunded ? (originalTransactionId, amount) : null,
    );
  }

  // ── Parent top-up (FR-061) ──────────────────────────────────────────────

  /// Every tap is a new intent, so every tap gets a new `Idempotency-Key`.
  Future<void> parentTopUp(Money amount) async {
    if (!_validAmount(amount)) return;
    _begin();
    final outcome = await _repository.simulateParentTopUp(
      amount: amount,
      idempotencyKey: _keys.next(),
    );
    if (isClosed) return;
    final result = outcome.fold(
      (failure) => SimulatorResult(
        id: _nextId++,
        kind: SimulatorResultKind.topUp,
        amount: amount,
        errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
      ),
      (top) => SimulatorResult(
        id: _nextId++,
        kind: SimulatorResultKind.topUp,
        amount: amount,
        balance: top.balance,
      ),
    );
    _finish(results: [result]);
  }

  // ── Scheduled jobs (US3) ────────────────────────────────────────────────

  /// Runs `payouts`, `reminders` or `request-expiry` now, as if it were [asOf].
  Future<void> runJob(String job, {DateTime? asOf}) async {
    _begin();
    final outcome = await _repository.runJob(job: job, asOf: asOf);
    if (isClosed) return;
    final result = outcome.fold(
      (failure) => SimulatorResult(
        id: _nextId++,
        kind: SimulatorResultKind.job,
        job: job,
        errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
      ),
      (run) => SimulatorResult(
        id: _nextId++,
        kind: SimulatorResultKind.job,
        job: run.job,
        processed: run.processed,
      ),
    );
    _finish(results: [result]);
  }

  // ── Helpers ─────────────────────────────────────────────────────────────

  bool _validTarget() {
    if (state.canTarget) return true;
    emit(state.copyWith(errorCode: 'noChild'));
    return false;
  }

  bool _validAmount(Money amount) {
    if (amount.isPositive) return true;
    emit(state.copyWith(errorCode: 'amount'));
    return false;
  }

  void _begin() {
    _inFlight++;
    emit(state.copyWith(busy: true, clearError: true));
  }

  /// Applies a finished action to the *current* state, so actions running at
  /// the same time never overwrite each other's changes.
  void _finish({
    required List<SimulatorResult> results,
    List<SimulatedPurchaseRecord> addedPurchases = const [],
    (String, Money)? refunded,
  }) {
    _inFlight--;
    var purchases = [...addedPurchases, ...state.purchases];
    if (refunded != null) {
      purchases = [
        for (final p in purchases)
          p.transactionId == refunded.$1
              ? p.withRemaining(p.remaining - refunded.$2)
              : p,
      ];
    }
    emit(
      state.copyWith(
        busy: _inFlight > 0,
        results: [...results, ...state.results],
        purchases: purchases,
      ),
    );
  }
}
