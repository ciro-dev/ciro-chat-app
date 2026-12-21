import 'package:equatable/equatable.dart';

import 'money.dart';
import 'spending_category.dart';

class AllowanceSettings extends Equatable {
  final String childId;
  final Money monthlyAmount;
  final int payoutDay;
  final Money dailyLimit;
  final Money perPurchaseMax;
  final List<SpendingCategory> blockedCategories;
  final List<SpendingCategory> alwaysBlockedCategories;
  final bool purchaseNotifications;
  final String? nextPayoutDate;
  final DateTime? updatedAt;

  const AllowanceSettings({
    required this.childId,
    required this.monthlyAmount,
    required this.payoutDay,
    required this.dailyLimit,
    required this.perPurchaseMax,
    required this.blockedCategories,
    this.alwaysBlockedCategories = SpendingCategory.alwaysBlocked,
    required this.purchaseNotifications,
    this.nextPayoutDate,
    this.updatedAt,
  });

  AllowanceSettings copyWith({
    Money? monthlyAmount,
    int? payoutDay,
    Money? dailyLimit,
    Money? perPurchaseMax,
    List<SpendingCategory>? blockedCategories,
    bool? purchaseNotifications,
  }) {
    return AllowanceSettings(
      childId: childId,
      monthlyAmount: monthlyAmount ?? this.monthlyAmount,
      payoutDay: payoutDay ?? this.payoutDay,
      dailyLimit: dailyLimit ?? this.dailyLimit,
      perPurchaseMax: perPurchaseMax ?? this.perPurchaseMax,
      blockedCategories: blockedCategories ?? this.blockedCategories,
      alwaysBlockedCategories: alwaysBlockedCategories,
      purchaseNotifications:
          purchaseNotifications ?? this.purchaseNotifications,
      nextPayoutDate: nextPayoutDate,
      updatedAt: updatedAt,
    );
  }

  @override
  List<Object?> get props => [
    childId,
    monthlyAmount,
    payoutDay,
    dailyLimit,
    perPurchaseMax,
    blockedCategories,
    alwaysBlockedCategories,
    purchaseNotifications,
    nextPayoutDate,
    updatedAt,
  ];
}
