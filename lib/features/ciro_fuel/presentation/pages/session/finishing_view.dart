import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../domain/entities/fuel_failure.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_style.dart';

/// The after step is in and `complete` has not gone through (FR-047). It runs
/// on entry; **Finish** calls `complete` again after a failure.
class FinishingView extends StatefulWidget {
  const FinishingView({
    super.key,
    required this.completing,
    required this.error,
    required this.onFinish,
  });

  final bool completing;
  final FuelErrorCode? error;
  final VoidCallback onFinish;

  @override
  State<FinishingView> createState() => _FinishingViewState();
}

class _FinishingViewState extends State<FinishingView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.completing && widget.error == null)
        widget.onFinish();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.fact_check_outlined,
              size: 56,
              color: FuelColors.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'fuel.session.finishing_title'.tr(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'fuel.session.finishing_body'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: FuelColors.textSecondary,
                height: 1.4,
              ),
            ),
            if (widget.error != null) ...[
              const SizedBox(height: 12),
              FuelErrorText(widget.error!, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('finish'),
              onPressed: widget.completing ? null : widget.onFinish,
              child: widget.completing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text('fuel.session.finish_button'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
