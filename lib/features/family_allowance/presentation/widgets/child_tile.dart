import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/url_utils.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/money.dart';
import 'money_text.dart';

class ChildAvatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final double radius;

  const ChildAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.radius = 22,
  });

  @override
  Widget build(BuildContext context) {
    final url = UrlUtils.resolveMediaUrl(avatarUrl);
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primaryLight,
      foregroundImage: url.isEmpty
          ? null
          : NetworkImage(url, headers: UrlUtils.authHeadersFor(url)),
      child: Text(
        initial,
        style: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class CardStatusBadge extends StatelessWidget {
  final CardStatus status;

  const CardStatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      CardStatus.active => AppColors.success,
      CardStatus.paused => AppColors.warning,
      CardStatus.inactive => AppColors.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'allowance.cardStatus.${status.wireName}'.tr(),
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// One row of "My children": balance, spent today, card status and a badge
/// when a request is waiting (US1, US7-1).
class ChildTile extends StatelessWidget {
  final ChildListItem child;
  final VoidCallback? onTap;

  const ChildTile({super.key, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Badge(
              isLabelVisible: child.hasPendingRequest,
              backgroundColor: AppColors.warning,
              smallSize: 12,
              child: ChildAvatar(name: child.name, avatarUrl: child.avatarUrl),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Wrap, not Row: at large text sizes the card badge drops to its own line
                  // instead of overflowing, and a long name still ellipsizes.
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        child.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      CardStatusBadge(status: child.cardStatus),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${'allowance.children.spentToday'.tr()}:',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      _ScaledMoney(
                        child.spentToday,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  if (child.hasPendingRequest)
                    Text(
                      'allowance.children.pending'.tr(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.warning,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Capped, with the amount scaled down rather than cut off.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _ScaledMoney(
                    child.balance,
                    alignment: AlignmentDirectional.centerEnd,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'allowance.children.balance'.tr(),
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An amount that shrinks to fit its space instead of being cut off with an
/// ellipsis: a truncated balance would read as a different number.
class _ScaledMoney extends StatelessWidget {
  final Money money;
  final TextStyle style;
  final AlignmentGeometry alignment;

  const _ScaledMoney(
    this.money, {
    required this.style,
    this.alignment = AlignmentDirectional.centerStart,
  });

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: MoneyText(money, style: style),
    );
  }
}
