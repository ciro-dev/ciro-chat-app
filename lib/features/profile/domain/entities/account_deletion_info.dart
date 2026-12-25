import 'package:equatable/equatable.dart';

/// Why the server does not delete the account yet.
enum DeletionBlocker {
  walletNotEmpty('WALLET_NOT_EMPTY'),
  refundInProgress('REFUND_IN_PROGRESS'),
  accountIsParent('ACCOUNT_IS_PARENT'),
  paymentOpen('PAYMENT_OPEN'),
  fuelSessionActive('FUEL_SESSION_ACTIVE'),
  fuelPaymentOpen('FUEL_PAYMENT_OPEN'),

  /// A reason that is newer than this version of the app.
  other('');

  const DeletionBlocker(this.code);

  /// The server's name for it.
  final String code;

  static DeletionBlocker fromCode(String code) =>
      values.firstWhere((blocker) => blocker.code == code, orElse: () => other);
}

/// What stands in the way of deleting the account, and what is lost with it.
class AccountDeletionInfo extends Equatable {
  const AccountDeletionInfo({
    this.blockers = const [],
    this.translationMinutes = 0,
  });

  final List<DeletionBlocker> blockers;

  /// Translation minutes that the user still has.
  final int translationMinutes;

  @override
  List<Object?> get props => [blockers, translationMinutes];
}
