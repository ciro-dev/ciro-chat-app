import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../../domain/entities/family_role.dart';
import '../../../domain/entities/money.dart';
import '../../../domain/entities/simulation.dart';
import '../../../domain/entities/spending_category.dart';
import '../../bloc/allowance_simulator_cubit.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/amount_input.dart';
import '../../widgets/decline_reason_text.dart';
import '../../widgets/money_text.dart';

/// Hidden allowance simulator (FR-060–062). Registered only when compiled
/// with `ENABLE_DEV_TOOLS`. Needs an [AllowanceSimulatorCubit] above it.
class AllowanceSimulatorPage extends StatefulWidget {
  const AllowanceSimulatorPage({super.key});

  @override
  State<AllowanceSimulatorPage> createState() => _AllowanceSimulatorPageState();
}

class _AllowanceSimulatorPageState extends State<AllowanceSimulatorPage> {
  final _merchant = TextEditingController(text: 'School canteen');
  final _amount = TextEditingController(text: '25');
  final _count = TextEditingController(text: '2');
  final _refundAmount = TextEditingController();
  final _topUpAmount = TextEditingController(text: '100');
  SpendingCategory _category = SpendingCategory.foodDining;
  String? _refundOf;
  DateTime? _asOf;

  @override
  void dispose() {
    _merchant.dispose();
    _amount.dispose();
    _count.dispose();
    _refundAmount.dispose();
    _topUpAmount.dispose();
    super.dispose();
  }

  AllowanceSimulatorCubit get _cubit => context.read<AllowanceSimulatorCubit>();

  Money _money(TextEditingController c) => Money.tryParse(c.text) ?? Money.zero;

  Future<void> _pickAsOf() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _asOf ?? now,
      firstDate: now.subtract(const Duration(days: 400)),
      lastDate: now.add(const Duration(days: 400)),
    );
    if (date != null && mounted) {
      // 06:00 Asia/Riyadh = 03:00Z: the daily payout job's hour.
      setState(() => _asOf = DateTime.utc(date.year, date.month, date.day, 3));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('allowance.sim.title'.tr())),
      body: BlocBuilder<AllowanceSimulatorCubit, AllowanceSimulatorState>(
        builder: (context, state) {
          return ListView(
            padding: const EdgeInsets.all(AppConstants.spacingMd),
            children: [
              if (state.busy) const LinearProgressIndicator(),
              if (state.errorCode != null) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: state.errorCode == 'amount'
                      ? Text(
                          'allowance.sim.amountInvalid'.tr(),
                          style: const TextStyle(color: AppColors.error),
                        )
                      : state.errorCode == 'noChild'
                      ? Text(
                          'allowance.sim.noChild'.tr(),
                          style: const TextStyle(color: AppColors.error),
                        )
                      : AllowanceErrorText(state.errorCode),
                ),
              ],
              if (state.role == FamilyRole.parent) _childPicker(state),
              _section('allowance.sim.purchaseTitle'.tr(), [
                TextField(
                  controller: _merchant,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: 'allowance.sim.merchant'.tr(),
                    border: const OutlineInputBorder(),
                  ),
                ),
                DropdownButtonFormField<SpendingCategory>(
                  initialValue: _category,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'allowance.sim.category'.tr(),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (final c in SpendingCategory.values)
                      DropdownMenuItem(
                        value: c,
                        child: Text('allowance.categories.${c.wireName}'.tr()),
                      ),
                  ],
                  onChanged: (c) => setState(() => _category = c ?? _category),
                ),
                const SizedBox(height: AppConstants.spacingSm),
                AmountTextField(
                  controller: _amount,
                  label: 'allowance.sim.amount'.tr(),
                ),
                const SizedBox(height: AppConstants.spacingSm),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: state.busy
                            ? null
                            : () => _cubit.purchase(
                                merchantName: _merchant.text.trim().isEmpty
                                    ? 'Test'
                                    : _merchant.text.trim(),
                                category: _category,
                                amount: _money(_amount),
                              ),
                        child: Text('allowance.sim.purchase'.tr()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spacingSm),
                Row(
                  children: [
                    SizedBox(
                      width: 84,
                      child: TextField(
                        controller: _count,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'allowance.sim.count'.tr(),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppConstants.spacingSm),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: state.busy
                            ? null
                            : () => _cubit.purchaseSimultaneous(
                                count: int.tryParse(_count.text) ?? 2,
                                merchantName: _merchant.text.trim().isEmpty
                                    ? 'Test'
                                    : _merchant.text.trim(),
                                category: _category,
                                amount: _money(_amount),
                              ),
                        child: Text(
                          'allowance.sim.purchaseN'.tr(
                            namedArgs: {
                              'count': '${int.tryParse(_count.text) ?? 2}',
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ]),
              _refundSection(state),
              _section('allowance.sim.topUpTitle'.tr(), [
                AmountTextField(
                  controller: _topUpAmount,
                  label: 'allowance.sim.amount'.tr(),
                ),
                const SizedBox(height: AppConstants.spacingSm),
                FilledButton(
                  onPressed: state.busy
                      ? null
                      : () => _cubit.parentTopUp(_money(_topUpAmount)),
                  child: Text('allowance.sim.topUp'.tr()),
                ),
              ]),
              _section('allowance.sim.jobsTitle'.tr(), [
                // Wrap, not Row: at large text sizes the date button drops below the label.
                Wrap(
                  spacing: AppConstants.spacingSm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _asOf == null
                          ? 'allowance.sim.asOfNone'.tr()
                          : 'allowance.sim.asOf'.tr(
                              namedArgs: {
                                'date': DateFormat.yMMMd().format(
                                  _asOf!.toLocal(),
                                ),
                              },
                            ),
                    ),
                    TextButton(
                      onPressed: _pickAsOf,
                      child: Text('allowance.sim.pickDate'.tr()),
                    ),
                    if (_asOf != null)
                      IconButton(
                        tooltip: 'allowance.cancel'.tr(),
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _asOf = null),
                      ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: state.busy
                            ? null
                            : () => _cubit.runJob('payouts', asOf: _asOf),
                        child: Text('allowance.sim.runPayouts'.tr()),
                      ),
                    ),
                    const SizedBox(width: AppConstants.spacingSm),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: state.busy
                            ? null
                            : () => _cubit.runJob('reminders', asOf: _asOf),
                        child: Text('allowance.sim.runReminders'.tr()),
                      ),
                    ),
                  ],
                ),
              ]),
              Padding(
                padding: const EdgeInsets.only(
                  top: AppConstants.spacingMd,
                  bottom: AppConstants.spacingXs,
                ),
                child: Text(
                  'allowance.sim.results'.tr(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (state.results.isEmpty)
                Text(
                  'allowance.sim.noResults'.tr(),
                  style: const TextStyle(color: AppColors.textSecondary),
                )
              else
                for (final r in state.results) _ResultTile(result: r),
            ],
          );
        },
      ),
    );
  }

  Widget _childPicker(AllowanceSimulatorState state) {
    if (state.children.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
        child: Text(
          'allowance.sim.noChild'.tr(),
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingMd),
      child: DropdownButtonFormField<String>(
        initialValue: state.selectedChildId,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'allowance.sim.child'.tr(),
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final c in state.children)
            DropdownMenuItem(value: c.childId, child: Text(c.name)),
        ],
        onChanged: (id) {
          if (id != null) _cubit.selectChild(id);
        },
      ),
    );
  }

  Widget _refundSection(AllowanceSimulatorState state) {
    final refundable = state.refundable;
    if (_refundOf != null &&
        !refundable.any((p) => p.transactionId == _refundOf))
      _refundOf = null;
    return _section('allowance.sim.refundTitle'.tr(), [
      if (refundable.isEmpty)
        Text(
          'allowance.sim.refundNone'.tr(),
          style: const TextStyle(color: AppColors.textSecondary),
        )
      else ...[
        DropdownButtonFormField<String>(
          initialValue: _refundOf,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'allowance.sim.refundOriginal'.tr(),
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final p in refundable)
              DropdownMenuItem(
                value: p.transactionId,
                child: Text(
                  '${p.merchantName} · ${formatMoney(p.remaining, context.locale.toString(), currency: 'allowance.currency'.tr())}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (id) {
            setState(() {
              _refundOf = id;
              final record = refundable.where((p) => p.transactionId == id);
              if (record.isNotEmpty)
                _refundAmount.text = record.first.remaining.toInputString();
            });
          },
        ),
        const SizedBox(height: AppConstants.spacingSm),
        AmountTextField(
          controller: _refundAmount,
          label: 'allowance.sim.amount'.tr(),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        FilledButton(
          onPressed: state.busy || _refundOf == null
              ? null
              : () => _cubit.refund(
                  originalTransactionId: _refundOf!,
                  amount: _money(_refundAmount),
                ),
          child: Text('allowance.sim.refund'.tr()),
        ),
      ],
    ]);
  }

  Widget _section(String title, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppConstants.spacingMd),
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          ...children,
        ],
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  final SimulatorResult result;

  const _ResultTile({required this.result});

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    final currency = 'allowance.currency'.tr();
    String fmt(Money m) => formatMoney(m, locale, currency: currency);

    final title = switch (result.kind) {
      SimulatorResultKind.purchase => 'allowance.sim.resultPurchase'.tr(
        namedArgs: {'merchant': result.label},
      ),
      SimulatorResultKind.refund => 'allowance.sim.resultRefund'.tr(
        namedArgs: {'merchant': result.label},
      ),
      SimulatorResultKind.topUp => 'allowance.sim.resultTopUp'.tr(),
      SimulatorResultKind.job => 'allowance.sim.resultJob'.tr(
        namedArgs: {'job': result.job ?? ''},
      ),
    };

    Widget status;
    Color color;
    if (result.errorCode != null) {
      color = AppColors.error;
      status = Text(
        allowanceErrorMessage(result.errorCode),
        style: TextStyle(color: color, fontSize: 13),
      );
    } else if (result.kind == SimulatorResultKind.purchase) {
      final ok = result.approved == true;
      color = ok ? AppColors.success : AppColors.error;
      status = ok
          ? Text(
              'allowance.sim.approved'.tr(),
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            )
          : Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'allowance.sim.declined'.tr(),
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
                if (result.declineReason != null) ...[
                  const Text(' · '),
                  DeclineReasonText(
                    result.declineReason!,
                    style: TextStyle(color: color),
                  ),
                ],
              ],
            );
    } else if (result.kind == SimulatorResultKind.refund) {
      color = AppColors.success;
      status = Text(
        result.creditedTo == RefundRecipient.formerParent
            ? 'allowance.sim.creditedFormerParent'.tr()
            : 'allowance.sim.creditedChild'.tr(),
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      );
    } else if (result.kind == SimulatorResultKind.job) {
      color = AppColors.success;
      status = Text(
        'allowance.sim.processed'.tr(
          namedArgs: {'count': '${result.processed ?? 0}'},
        ),
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      );
    } else {
      color = AppColors.success;
      status = Text(
        'allowance.sim.walletBalance'.tr(
          namedArgs: {'balance': fmt(result.balance ?? Money.zero)},
        ),
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      );
    }

    final figures =
        result.balance != null && result.kind != SimulatorResultKind.topUp
        ? 'allowance.sim.figures'.tr(
            namedArgs: {
              'balance': fmt(result.balance!),
              'spent': fmt(result.spentToday ?? Money.zero),
              'available': fmt(result.availableToday ?? Money.zero),
            },
          )
        : null;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (result.amount != null) Text(fmt(result.amount!)),
              ],
            ),
            const SizedBox(height: 4),
            status,
            if (figures != null) ...[
              const SizedBox(height: 2),
              Text(
                figures,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
