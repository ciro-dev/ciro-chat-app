import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Translation key + args for "Updated …", relative to [now] (FR-074).
({String key, Map<String, String> args}) relativeUpdatedParts(
  DateTime syncedAt,
  DateTime now,
) {
  final diff = now.difference(syncedAt);
  if (diff.inMinutes < 1)
    return (key: 'allowance.relative.justNow', args: const {});
  if (diff.inHours < 1) {
    return (
      key: 'allowance.relative.minutes',
      args: {'count': '${diff.inMinutes}'},
    );
  }
  if (diff.inDays < 1) {
    return (
      key: 'allowance.relative.hours',
      args: {'count': '${diff.inHours}'},
    );
  }
  return (key: 'allowance.relative.days', args: {'count': '${diff.inDays}'});
}

class LastUpdatedLabel extends StatefulWidget {
  final DateTime? syncedAt;
  final TextStyle? style;

  const LastUpdatedLabel({super.key, required this.syncedAt, this.style});

  @override
  State<LastUpdatedLabel> createState() => _LastUpdatedLabelState();
}

class _LastUpdatedLabelState extends State<LastUpdatedLabel> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final syncedAt = widget.syncedAt;
    if (syncedAt == null) return const SizedBox.shrink();
    final parts = relativeUpdatedParts(syncedAt, DateTime.now());
    final time = parts.key.tr(namedArgs: parts.args);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.cloud_off_outlined,
          size: 14,
          color: AppColors.textSecondary,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            'allowance.lastUpdated'.tr(namedArgs: {'time': time}),
            style:
                widget.style ??
                const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
