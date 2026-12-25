import 'package:equatable/equatable.dart';

/// What a report is about. Reels have their own report route.
class ReportTarget extends Equatable {
  const ReportTarget.user(this.id) : type = 'user';

  /// [id] is the `clientMessageId`, the one id both phones and the server know.
  const ReportTarget.message(this.id) : type = 'message';

  const ReportTarget.status(this.id) : type = 'status';

  /// A comment under a reel.
  const ReportTarget.comment(this.id) : type = 'comment';

  /// A group chat; [id] is its room id.
  const ReportTarget.group(this.id) : type = 'group';

  final String type;
  final String id;

  @override
  List<Object?> get props => [type, id];
}
