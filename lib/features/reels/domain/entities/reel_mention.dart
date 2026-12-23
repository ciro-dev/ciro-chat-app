import 'package:equatable/equatable.dart';

/// A resolved `@ciroId` mention inside a reel description (FR-047).
class ReelMention extends Equatable {
  const ReelMention({required this.userId, required this.ciroId});

  final String userId;
  final String ciroId;

  @override
  List<Object?> get props => [userId, ciroId];
}
