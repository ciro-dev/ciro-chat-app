import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/theme/app_colors.dart';

/// Every backend `error` code the UI has text for (contracts/rest-api.md).
const Set<String> kAllowanceErrorCodes = {
  'LEDGER_UNAVAILABLE',
  'CHILD_NOT_FOUND',
  'NOT_A_LINKED_CHILD',
  'LINK_CODE_INVALID_OR_EXPIRED',
  'LINK_CODE_ALREADY_USED',
  'LINK_CODE_NOT_CLAIMED',
  'CANNOT_LINK_SELF',
  'CHILD_ALREADY_LINKED',
  'ACCOUNT_IS_PARENT',
  'ACCOUNT_IS_CHILD',
  'MAX_CHILDREN_REACHED',
  'PER_PURCHASE_ABOVE_DAILY_LIMIT',
  'INSUFFICIENT_FUNDS',
  'AMOUNT_EXCEEDS_CHILD_BALANCE',
  'PAYOUT_NOT_PAYABLE',
  'CARD_INACTIVE',
  'REQUEST_ALREADY_PENDING',
  'REQUEST_ALREADY_RESOLVED',
  'APPROVED_AMOUNT_INVALID',
  'REFUND_EXCEEDS_REMAINING',
  'IDEMPOTENCY_KEY_REQUIRED',
  'WATCH_REQUIRES_LINKED_CHILD',
  'RATE_LIMITED',
  'BIOMETRIC_UNAVAILABLE',
};

/// The failure's backend code, `OFFLINE` for connection problems, or null.
String? allowanceErrorCodeOf(Failure failure) {
  if (failure is ServerFailure) return failure.code;
  if (failure is NetworkFailure) return 'OFFLINE';
  return null;
}

/// Translation key for an error code. Raw backend messages are never shown
/// (constitution VII); unknown codes fall back to a generic message.
String allowanceErrorKey(String? code) {
  if (code == null) return 'allowance.errors.generic';
  if (code == 'OFFLINE') return 'allowance.errors.offline';
  if (kAllowanceErrorCodes.contains(code)) return 'allowance.errors.$code';
  return 'allowance.errors.generic';
}

String allowanceErrorMessage(String? code) => allowanceErrorKey(code).tr();

class AllowanceErrorText extends StatelessWidget {
  final String? code;
  final TextAlign textAlign;

  const AllowanceErrorText(
    this.code, {
    super.key,
    this.textAlign = TextAlign.start,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      allowanceErrorMessage(code),
      textAlign: textAlign,
      style: const TextStyle(color: AppColors.error, fontSize: 13),
    );
  }
}
