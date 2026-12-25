import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/core/theme/app_typography.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_reason.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';
import 'package:ciro_chat_app/features/moderation/domain/repositories/moderation_repository.dart';

/// Sends one report. Returns whether this user had reported the same before.
typedef SendReport =
    Future<Either<Failure, bool>> Function(
      ReportReason reason, {
      String? customReason,
    });

/// Asks why the user reports [target], and sends it to the staff.
Future<void> showReportSheet(BuildContext context, ReportTarget target) =>
    showReportReasons(
      context,
      titleKey: 'moderation.report_${target.type}',
      alreadyKey: 'moderation.report_already',
      send: (reason, {customReason}) => getIt<ModerationRepository>().report(
        target,
        reason,
        customReason: customReason,
      ),
    );

/// The sheet behind every report: preset reasons, and "Other" with a text.
Future<void> showReportReasons(
  BuildContext context, {
  required String titleKey,
  required String alreadyKey,
  required SendReport send,
}) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: Colors.transparent,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      _ReportSheet(titleKey: titleKey, alreadyKey: alreadyKey, send: send),
);

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.titleKey,
    required this.alreadyKey,
    required this.send,
  });

  final String titleKey;
  final String alreadyKey;
  final SendReport send;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _text = TextEditingController();
  ReportReason? _reason;
  bool _sending = false;
  String? _errorKey;

  bool get _isOther => _reason == ReportReason.other;
  bool get _canSend =>
      !_sending &&
      _reason != null &&
      (!_isOther || _text.text.trim().isNotEmpty);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _errorKey = null;
    });
    final result = await widget.send(
      _reason!,
      customReason: _isOther ? _text.text.trim() : null,
    );
    if (!mounted) return;
    result.fold(
      (failure) => setState(() {
        _sending = false;
        _errorKey = failure is RateLimitedFailure
            ? 'reels.report_rate_limited'
            : 'reels.report_failed';
      }),
      (alreadyReported) {
        final key = alreadyReported
            ? widget.alreadyKey
            : 'reels.report_success';
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(SnackBar(content: Text(key.tr())));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.spacingSm),
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppConstants.radiusLg),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      widget.titleKey.tr(),
                      style: AppTypography.subtitle1,
                    ),
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(children: [_reasons(), if (_isOther) _why()]),
                  ),
                ),
                if (_errorKey case final key?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(
                      key.tr(),
                      textAlign: TextAlign.center,
                      style: AppTypography.body2.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: ElevatedButton(
                    onPressed: _canSend ? _send : null,
                    style: AppConstants.primaryButtonStyle,
                    child: _sending
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'reels.report_submit'.tr(),
                            style: AppTypography.buttonText,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _reasons() => RadioGroup<ReportReason>(
    groupValue: _reason,
    onChanged: (value) {
      if (!_sending) setState(() => _reason = value);
    },
    child: Column(
      children: [
        for (final reason in ReportReason.values)
          RadioListTile<ReportReason>(
            value: reason,
            // The theme of the app is dark, this sheet is light.
            fillColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? AppColors.primary
                  : AppColors.textSecondary,
            ),
            title: Text(
              'reels.report_reason_${reason.code}'.tr(),
              style: AppTypography.body2.copyWith(color: AppColors.textPrimary),
            ),
          ),
      ],
    ),
  );

  Widget _why() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: TextField(
      controller: _text,
      maxLength: 500,
      maxLines: 3,
      enabled: !_sending,
      onChanged: (_) => setState(() {}),
      style: AppTypography.body1,
      decoration:
          AppConstants.inputDecoration(
            hint: 'reels.report_custom_hint'.tr(),
          ).copyWith(
            hintStyle: AppTypography.body2,
            counterStyle: AppTypography.caption,
          ),
    ),
  );
}
