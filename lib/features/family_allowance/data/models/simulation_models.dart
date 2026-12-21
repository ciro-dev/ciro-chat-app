import '../../domain/entities/activity_item.dart';
import '../../domain/entities/simulation.dart';
import 'child_summary_model.dart';
import 'json_read.dart';

ChildSummaryModel? _optionalSummary(Map<String, dynamic> json) {
  final summary = readMap(json['summary']);
  return summary == null ? null : ChildSummaryModel.fromJson(summary);
}

class SimulatedPurchaseModel extends SimulatedPurchase {
  const SimulatedPurchaseModel({
    required super.transactionId,
    required super.approved,
    super.declineReason,
    super.summary,
  });

  /// `{ transactionId, outcome, declineReason, summary }`.
  factory SimulatedPurchaseModel.fromJson(Map<String, dynamic> json) =>
      SimulatedPurchaseModel(
        transactionId: readString(json['transactionId']),
        approved: readString(json['outcome']) == 'approved',
        declineReason: DeclineReason.fromWire(
          readStringOrNull(json['declineReason']),
        ),
        summary: _optionalSummary(json),
      );
}

class SimulatedRefundModel extends SimulatedRefund {
  const SimulatedRefundModel({
    required super.transactionId,
    required super.creditedTo,
    super.summary,
  });

  /// `{ transactionId, creditedTo, summary }`.
  factory SimulatedRefundModel.fromJson(Map<String, dynamic> json) =>
      SimulatedRefundModel(
        transactionId: readString(json['transactionId']),
        creditedTo: RefundRecipient.fromWire(
          readStringOrNull(json['creditedTo']),
        ),
        summary: _optionalSummary(json),
      );
}

class ParentTopUpModel extends ParentTopUp {
  const ParentTopUpModel({required super.entryId, required super.balance});

  /// `{ entryId, balanceHalalas }`.
  factory ParentTopUpModel.fromJson(Map<String, dynamic> json) =>
      ParentTopUpModel(
        entryId: readString(json['entryId']),
        balance: readMoney(json['balanceHalalas']),
      );
}

class JobRunModel extends JobRun {
  const JobRunModel({required super.job, required super.processed});

  /// `{ processed }`.
  factory JobRunModel.fromJson(String job, Map<String, dynamic> json) =>
      JobRunModel(job: job, processed: readInt(json['processed']));
}
