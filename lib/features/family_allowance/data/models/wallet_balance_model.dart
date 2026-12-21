import '../../domain/entities/family_role.dart';
import 'json_read.dart';

class WalletBalanceModel extends ParentWallet {
  const WalletBalanceModel({
    required super.accountId,
    required super.balance,
    super.frozen,
    super.syncedAt,
  });

  /// `GET /wallet/me` → `{ accountId, balanceHalalas, currency, frozen }`.
  factory WalletBalanceModel.fromJson(
    Map<String, dynamic> json, {
    DateTime? syncedAt,
  }) {
    return WalletBalanceModel(
      accountId: readString(json['accountId']),
      balance: readMoney(json['balanceHalalas']),
      frozen: readBool(json['frozen']),
      syncedAt: syncedAt,
    );
  }

  Map<String, Object?> toDbMap() => {
    'account_id': accountId,
    'balance_halalas': balance.halalas,
    'frozen': frozen ? 1 : 0,
    'synced_at': toMillis(syncedAt),
  };

  factory WalletBalanceModel.fromDbMap(Map<String, Object?> row) =>
      WalletBalanceModel(
        accountId: readString(row['account_id']),
        balance: readMoney(row['balance_halalas']),
        frozen: readBool(row['frozen']),
        syncedAt: readDate(row['synced_at']),
      );
}
