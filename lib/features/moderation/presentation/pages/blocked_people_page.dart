import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/core/theme/app_typography.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/blocked_person.dart';
import 'package:ciro_chat_app/features/moderation/domain/repositories/moderation_repository.dart';
import 'package:ciro_chat_app/features/moderation/presentation/widgets/block_person.dart';

/// Everyone the user has blocked, each with an "Unblock" button. The profile
/// of a blocked person does not open any more, so this is the one place that
/// always works.
class BlockedPeoplePage extends StatefulWidget {
  const BlockedPeoplePage({super.key});

  @override
  State<BlockedPeoplePage> createState() => _BlockedPeoplePageState();
}

class _BlockedPeoplePageState extends State<BlockedPeoplePage> {
  /// Null while loading.
  Either<Failure, List<BlockedPerson>>? _result;
  final _unblocking = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _result = null);
    final result = await getIt<ModerationRepository>().blockedPeople();
    if (mounted) setState(() => _result = result);
  }

  Future<void> _unblock(BlockedPerson person) async {
    setState(() => _unblocking.add(person.id));
    final unblocked = await unblockPerson(context, person.id);
    if (!mounted) return;
    setState(() {
      _unblocking.remove(person.id);
      if (unblocked) {
        _result = _result?.map(
          (people) => [
            for (final p in people)
              if (p.id != person.id) p,
          ],
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'moderation.blocked_people'.tr(),
          style: AppTypography.subtitle1,
        ),
      ),
      body: switch (_result) {
        null => const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
        final result => result.fold(
          (_) => _Message(text: 'moderation.failed'.tr(), onRetry: _load),
          (people) => people.isEmpty
              ? _Message(text: 'moderation.blocked_people_empty'.tr())
              : ListView(children: people.map(_tile).toList()),
        ),
      },
    );
  }

  Widget _tile(BlockedPerson person) => ListTile(
    title: Text(
      person.name.isEmpty ? person.ciroId : person.name,
      style: AppTypography.body1,
    ),
    subtitle: person.ciroId.isEmpty
        ? null
        : Text(person.ciroId, style: AppTypography.caption),
    trailing: TextButton(
      onPressed: _unblocking.contains(person.id)
          ? null
          : () => _unblock(person),
      child: Text(
        'moderation.unblock'.tr(),
        style: const TextStyle(color: AppColors.primary),
      ),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center, style: AppTypography.body2),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(
                'reels.retry'.tr(),
                style: const TextStyle(color: AppColors.primary),
              ),
            ),
        ],
      ),
    ),
  );
}
