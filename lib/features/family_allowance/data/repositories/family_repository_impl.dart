import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import '../../domain/entities/link_code.dart';
import '../../domain/entities/money.dart';
import '../../domain/repositories/family_repository.dart';
import '../datasources/allowance_local_data_source.dart';
import '../datasources/family_remote_data_source.dart';
import '../realtime/allowance_event_bus.dart';
import 'allowance_guard.dart';

@LazySingleton(as: FamilyRepository)
class FamilyRepositoryImpl implements FamilyRepository {
  FamilyRepositoryImpl(this._remote, this._local, this._events);

  final FamilyRemoteDataSource _remote;
  final AllowanceLocalDataSource _local;
  final AllowanceEventBus _events;

  static const _tag = 'FamilyRepo';

  @override
  Stream<FamilyState> watchFamilyState() => _local.watchFamilyState();

  @override
  Stream<List<ChildListItem>> watchChildren() => _local.watchChildren();

  @override
  Future<FamilyState> getCachedFamilyState() => _local.getFamilyState();

  @override
  Future<Either<Failure, FamilyState>> refresh() =>
      guardAllowance(_tag, () async {
        final me = await _remote.getMe();
        await _local.replaceFamily(me);
        return _local.getFamilyState();
      });

  @override
  Future<Either<Failure, LinkCode>> createLinkCode() =>
      guardAllowance(_tag, _remote.createLinkCode);

  @override
  Future<Either<Failure, LinkCode>> getCurrentLinkCode() =>
      guardAllowance(_tag, _remote.getCurrentLinkCode);

  @override
  Future<Either<Failure, Unit>> cancelLinkCode() =>
      guardAllowance(_tag, () async {
        await _remote.cancelLinkCode();
        return unit;
      });

  @override
  Future<Either<Failure, LinkPreview>> previewLinkCode(String code) =>
      guardAllowance(_tag, () => _remote.preview(code));

  @override
  Future<Either<Failure, Unit>> claimLinkCode(String code) =>
      guardAllowance(_tag, () async {
        await _remote.claim(code);
        return unit;
      });

  @override
  Future<Either<Failure, ChildListItem>> confirmLink() =>
      guardAllowance(_tag, () async {
        final child = await _remote.confirm();
        await _local.setRole(FamilyRole.parent);
        await _local.upsertChildItem(child);
        return child;
      });

  @override
  Future<Either<Failure, Money>> unlinkChild(
    String childId,
  ) => guardAllowance(_tag, () async {
    final returned = await _remote.unlinkChild(childId);
    await _local.removeChild(childId);
    // Best effort: brings the role back to `none` when this was the last child.
    await refresh();
    return returned;
  });

  @override
  Stream<LinkClaim> watchLinkClaims() => _events.linkClaims;
}
