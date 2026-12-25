import 'package:fpdart/fpdart.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/blocked_person.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_reason.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';

abstract class ModerationRepository {
  /// Sends a report to the staff. Returns whether this user had reported
  /// [target] before. [customReason] goes only with [ReportReason.other].
  /// Above the daily limit of the server: [RateLimitedFailure].
  Future<Either<Failure, bool>> report(
    ReportTarget target,
    ReportReason reason, {
    String? customReason,
  });

  /// Everyone the user has blocked, by name.
  Future<Either<Failure, List<BlockedPerson>>> blockedPeople();
}
