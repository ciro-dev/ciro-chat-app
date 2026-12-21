import '../../domain/entities/child_summary.dart';
import '../../domain/entities/money_move.dart';
import 'child_summary_model.dart';
import 'json_read.dart';

ChildSummaryModel _summaryOf(Map<String, dynamic> json) {
  final summary = readMap(json['summary']);
  if (summary == null) throw const FormatException('response has no summary');
  return ChildSummaryModel.fromJson(summary);
}

class MoneyMoveResultModel extends MoneyMoveResult {
  const MoneyMoveResultModel({
    required super.entryId,
    required super.parentBalance,
    required super.summary,
  });

  /// `{ entryId, parentBalanceHalalas, summary }`.
  factory MoneyMoveResultModel.fromJson(Map<String, dynamic> json) =>
      MoneyMoveResultModel(
        entryId: readString(json['entryId']),
        parentBalance: readMoney(json['parentBalanceHalalas']),
        summary: _summaryOf(json),
      );
}

class PayNowResultModel extends PayNowResult {
  const PayNowResultModel({
    required super.payoutId,
    required super.month,
    required super.status,
    required super.amount,
    required super.summary,
  });

  /// `{ payout: { id, month, status, amountHalalas }, summary }`.
  factory PayNowResultModel.fromJson(Map<String, dynamic> json) {
    final payout = readMap(json['payout']) ?? const <String, dynamic>{};
    return PayNowResultModel(
      payoutId: readString(payout['id']),
      month: readString(payout['month']),
      status: readString(payout['status']),
      amount: readMoney(payout['amountHalalas']),
      summary: _summaryOf(json),
    );
  }
}

class CardInfoModel extends CardInfo {
  const CardInfoModel({
    required super.cardId,
    required super.last4,
    required super.status,
    required super.provider,
  });

  /// `{ cardId, last4, status, provider }`.
  factory CardInfoModel.fromJson(Map<String, dynamic> json) => CardInfoModel(
    cardId: readString(json['cardId']),
    last4: readString(json['last4']),
    status: CardStatus.fromWire(readStringOrNull(json['status'])),
    provider: readString(json['provider']),
  );
}
