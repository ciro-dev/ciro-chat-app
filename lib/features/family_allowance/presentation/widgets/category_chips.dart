import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/spending_category.dart';

String categoryLabel(SpendingCategory category) =>
    'allowance.categories.${category.wireName}'.tr();

/// Blockable categories as toggles, plus the always-blocked ones shown
/// locked (FR-011). In [readOnly] mode only blocked categories are shown.
class CategoryChips extends StatelessWidget {
  final Set<SpendingCategory> blocked;
  final List<SpendingCategory> alwaysBlocked;
  final ValueChanged<Set<SpendingCategory>>? onChanged;
  final bool readOnly;

  const CategoryChips({
    super.key,
    required this.blocked,
    this.alwaysBlocked = SpendingCategory.alwaysBlocked,
    this.onChanged,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final blockable = readOnly
        ? SpendingCategory.blockable.where(blocked.contains).toList()
        : SpendingCategory.blockable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in blockable)
              FilterChip(
                label: Text(categoryLabel(category)),
                selected: blocked.contains(category),
                avatar: blocked.contains(category)
                    ? const Icon(Icons.block, size: 16)
                    : null,
                showCheckmark: false,
                selectedColor: AppColors.error.withValues(alpha: 0.12),
                onSelected: readOnly || onChanged == null
                    ? null
                    : (selected) {
                        final next = Set<SpendingCategory>.of(blocked);
                        selected ? next.add(category) : next.remove(category);
                        onChanged!(next);
                      },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'allowance.settings.alwaysBlocked'.tr(),
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in alwaysBlocked)
              Chip(
                avatar: const Icon(Icons.lock_outline, size: 16),
                label: Text(categoryLabel(category)),
                backgroundColor: AppColors.surfaceVariant,
              ),
          ],
        ),
      ],
    );
  }
}
