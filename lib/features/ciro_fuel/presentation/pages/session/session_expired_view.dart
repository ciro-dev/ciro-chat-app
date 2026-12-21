import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../widgets/fuel_style.dart';

/// The session ended (FR-054): expired, canceled or a 410. Starting again means
/// tapping the tag or scanning the QR code.
class SessionExpiredView extends StatelessWidget {
  const SessionExpiredView({
    super.key,
    required this.onStartAgain,
    required this.onHome,
  });

  final VoidCallback onStartAgain;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.timer_off_outlined,
              size: 60,
              color: FuelColors.textSecondary,
            ),
            const SizedBox(height: 16),
            Text(
              'fuel.session.expired_title'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'fuel.session.expired_body'.tr(),
              key: const ValueKey('expired-body'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: FuelColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('start-again'),
              onPressed: onStartAgain,
              child: Text('fuel.session.start_again'.tr()),
            ),
            TextButton(
              key: const ValueKey('expired-home'),
              onPressed: onHome,
              child: Text('fuel.common.close'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
