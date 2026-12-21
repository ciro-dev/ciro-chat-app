import 'package:equatable/equatable.dart';

/// The backend's manual review of a session (API.md §9.3): the session was
/// marked for the owner's review, and the owner approves or rejects it
/// (FR-091, FR-093 to FR-095).
class OwnerReview extends Equatable {
  const OwnerReview({
    required this.requestedAt,
    this.reason,
    this.expiresAt,
    this.decidedAt,
    this.approvedLitersMl,
    this.note,
  });

  /// When the session was marked.
  final DateTime requestedAt;

  /// Why: `ciro:photo-suspected:<step>` from this app (`ReviewReason`), or
  /// another client's text, never shown as it is (FR-008).
  final String? reason;

  /// Set once the driver finished: the owner must answer before it.
  final DateTime? expiresAt;
  final DateTime? decidedAt;

  /// The liters the owner approved; what was charged.
  final int? approvedLitersMl;

  /// The owner's note, usually with a rejection.
  final String? note;

  bool get decided => decidedAt != null;

  @override
  List<Object?> get props => [
    requestedAt,
    reason,
    expiresAt,
    decidedAt,
    approvedLitersMl,
    note,
  ];
}
