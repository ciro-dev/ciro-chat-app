import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/public_profile.dart';
import '../../domain/repositories/profile_repository.dart';

class CiroIdLookupState extends Equatable {
  const CiroIdLookupState({this.profile, this.failure});

  /// Both are `null` while the search runs.
  final PublicProfile? profile;
  final Failure? failure;

  /// No such user, a link that is no longer valid, or one of the two blocked
  /// the other.
  bool get notFound {
    final failure = this.failure;
    return failure is ServerFailure && failure.statusCode == 404;
  }

  @override
  List<Object?> get props => [profile, failure];
}

/// Finds the user behind a profile link.
@injectable
class CiroIdLookupCubit extends Cubit<CiroIdLookupState> {
  CiroIdLookupCubit(this._repository) : super(const CiroIdLookupState());

  final ProfileRepository _repository;

  Future<void> find(String ciroId, String code) async {
    emit(const CiroIdLookupState());
    final result = await _repository.findByProfileLink(ciroId, code);
    if (isClosed) return;
    emit(
      result.fold(
        (failure) => CiroIdLookupState(failure: failure),
        (profile) => CiroIdLookupState(profile: profile),
      ),
    );
  }
}
