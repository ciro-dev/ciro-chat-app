import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/app_colors.dart';

String formatCountdown(Duration remaining) {
  final total = remaining.isNegative ? 0 : remaining.inSeconds;
  final minutes = (total ~/ 60).toString().padLeft(2, '0');
  final seconds = (total % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class QrCountdown extends StatelessWidget {
  final String payload;
  final Duration remaining;

  const QrCountdown({
    super.key,
    required this.payload,
    required this.remaining,
  });

  @override
  Widget build(BuildContext context) {
    final lowTime = remaining.inSeconds < 60;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF0F0F0)),
          ),
          child: QrImageView(
            data: payload,
            version: QrVersions.auto,
            size: 220,
            backgroundColor: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            formatCountdown(remaining),
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: lowTime ? AppColors.error : AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'allowance.addChild.expiresIn'.tr(
            namedArgs: {'time': formatCountdown(remaining)},
          ),
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
