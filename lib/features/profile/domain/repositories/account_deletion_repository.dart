import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../entities/account_deletion_info.dart';

/// Deletes the account of the user who is signed in.
abstract class AccountDeletionRepository {
  Future<Either<Failure, AccountDeletionInfo>> info();

  /// Texts a code to the account's own number.
  Future<Either<Failure, void>> sendCode();

  /// Deletes the account. It cannot be undone.
  Future<Either<Failure, void>> confirm(String code);
}
