import 'dart:convert';

import '../../domain/entities/allowance_settings.dart';
import '../../domain/entities/spending_category.dart';
import 'json_read.dart';

class AllowanceSettingsModel extends AllowanceSettings {
  const AllowanceSettingsModel({
    required super.childId,
    required super.monthlyAmount,
    required super.payoutDay,
    required super.dailyLimit,
    required super.perPurchaseMax,
    required super.blockedCategories,
    super.alwaysBlockedCategories,
    required super.purchaseNotifications,
    super.nextPayoutDate,
    super.updatedAt,
  });

  static List<SpendingCategory> _categories(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((e) => SpendingCategory.fromWire(e?.toString()))
        .whereType<SpendingCategory>()
        .toList(growable: false);
  }

  factory AllowanceSettingsModel.fromJson(Map<String, dynamic> json) {
    final always = _categories(json['alwaysBlockedCategories']);
    return AllowanceSettingsModel(
      childId: readString(json['childId']),
      monthlyAmount: readMoney(json['monthlyAmountHalalas']),
      payoutDay: readInt(json['payoutDay'], 1).clamp(1, 31),
      dailyLimit: readMoney(json['dailyLimitHalalas']),
      perPurchaseMax: readMoney(json['perPurchaseMaxHalalas']),
      blockedCategories: _categories(
        json['blockedCategories'],
      ).where((c) => !c.isAlwaysBlocked).toList(growable: false),
      alwaysBlockedCategories: always.isEmpty
          ? SpendingCategory.alwaysBlocked
          : always,
      purchaseNotifications: readBool(json['purchaseNotifications'], true),
      nextPayoutDate: readStringOrNull(json['nextPayoutDate']),
      updatedAt: readDate(json['updatedAt']),
    );
  }

  factory AllowanceSettingsModel.fromEntity(AllowanceSettings e) {
    if (e is AllowanceSettingsModel) return e;
    return AllowanceSettingsModel(
      childId: e.childId,
      monthlyAmount: e.monthlyAmount,
      payoutDay: e.payoutDay,
      dailyLimit: e.dailyLimit,
      perPurchaseMax: e.perPurchaseMax,
      blockedCategories: e.blockedCategories,
      alwaysBlockedCategories: e.alwaysBlockedCategories,
      purchaseNotifications: e.purchaseNotifications,
      nextPayoutDate: e.nextPayoutDate,
      updatedAt: e.updatedAt,
    );
  }

  /// Body of `PUT /allowance/children/{childId}/settings` (all fields required).
  Map<String, dynamic> toRequestJson() => {
    'monthlyAmountHalalas': monthlyAmount.halalas,
    'payoutDay': payoutDay,
    'dailyLimitHalalas': dailyLimit.halalas,
    'perPurchaseMaxHalalas': perPurchaseMax.halalas,
    'blockedCategories': blockedCategories.map((c) => c.wireName).toList(),
    'purchaseNotifications': purchaseNotifications,
  };

  Map<String, dynamic> toJson() => {
    'childId': childId,
    ...toRequestJson(),
    'alwaysBlockedCategories': alwaysBlockedCategories
        .map((c) => c.wireName)
        .toList(),
    'nextPayoutDate': nextPayoutDate,
    'currency': 'SAR',
    'updatedAt': writeDate(updatedAt),
  };

  Map<String, Object?> toDbMap({DateTime? syncedAt}) => {
    'child_user_id': childId,
    'settings_json': jsonEncode(toJson()),
    'synced_at': toMillis(syncedAt),
  };

  static AllowanceSettingsModel? fromDbMap(Map<String, Object?> row) {
    final json = decodeJsonMap(row['settings_json']);
    if (json == null) return null;
    return AllowanceSettingsModel.fromJson(json);
  }
}
