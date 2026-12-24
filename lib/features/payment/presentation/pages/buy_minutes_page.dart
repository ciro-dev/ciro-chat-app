import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/routing/safe_pop.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../../../ciro_fuel/presentation/widgets/fuel_error_text.dart';
import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../translation/presentation/widgets/translation_notice.dart';
import '../../../translation/presentation/widgets/translation_page.dart';
import '../../domain/entities/minutes_package.dart';
import '../bloc/buy_minutes_cubit.dart';
import '../widgets/buy_minutes_link.dart';
import 'checkout_webview_page.dart';

const _bodyText = TranslationPage.bodyText;
const _selectedFill = Color(0xFFF1F9ED);
const _choiceBorder = Color(0xFFD5D9DC);
const _price = TextStyle(fontSize: 17, fontWeight: FontWeight.w700);

String _minutes(MinutesPackage package) =>
    translationMinutes(package.minutes * 60);

/// Buy translation minutes: the balance, the packages and the payment result.
class BuyMinutesPage extends StatelessWidget {
  const BuyMinutesPage({super.key, required this.from});

  final BuyMinutesFrom from;

  Future<void> _pay(BuildContext context, Uri url) async {
    final cubit = context.read<BuyMinutesCubit>();
    await CheckoutWebViewPage.open(context, url);
    if (!cubit.isClosed) cubit.onPayPageClosed();
  }

  Future<void> _askNewPrice(BuildContext context) async {
    final cubit = context.read<BuyMinutesCubit>();
    final package = cubit.state.selected!;
    final agreed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => TranslationPage.themed(_NewPrice(package)),
    );
    if (cubit.isClosed) return;
    agreed == true ? cubit.buy() : cubit.refuseNewPrice();
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<BuyMinutesCubit, BuyMinutesState>(
        listenWhen: (a, b) => a.step != b.step,
        listener: (context, state) {
          if (state.step == BuyMinutesStep.priceChanged) _askNewPrice(context);
          final url = state.payPage;
          if (url != null) _pay(context, url);
        },
        builder: (context, state) {
          final cubit = context.read<BuyMinutesCubit>();
          final close = OutlinedButton(
            onPressed: context.popIfCurrent,
            child: Text('buy_minutes.close'.tr()),
          );
          return switch (state.step) {
            BuyMinutesStep.confirming => _Result(
              icon: Icons.schedule,
              color: const Color(0xFF24597F),
              background: AppColors.secondaryLight,
              title: 'buy_minutes.confirming_title'.tr(),
              text: 'buy_minutes.confirming_body'.tr(),
              buttons: [close],
            ),
            BuyMinutesStep.waitingForApproval => _Result(
              icon: Icons.schedule,
              color: const Color(0xFF24597F),
              background: AppColors.secondaryLight,
              title: 'buy_minutes.approval_title'.tr(),
              text: 'buy_minutes.approval_body'.tr(),
              buttons: [close],
            ),
            BuyMinutesStep.stillPending || BuyMinutesStep.onTheWay => _Result(
              icon: Icons.schedule,
              color: const Color(0xFF24597F),
              background: AppColors.secondaryLight,
              title: state.step == BuyMinutesStep.onTheWay
                  ? 'buy_minutes.on_the_way_title'.tr()
                  : 'buy_minutes.pending_title'.tr(),
              text: state.step == BuyMinutesStep.onTheWay
                  ? 'buy_minutes.on_the_way_body'.tr()
                  : 'buy_minutes.pending_body'.tr(),
              buttons: [
                FilledButton(
                  onPressed: cubit.checkAgain,
                  child: Text('buy_minutes.check_again'.tr()),
                ),
                close,
              ],
            ),
            BuyMinutesStep.done => _Result(
              icon: Icons.check_rounded,
              color: AppColors.primaryDark,
              background: AppColors.primaryLight,
              title: 'buy_minutes.done_title'.tr(
                namedArgs: {'minutes': _minutes(state.selected!)},
              ),
              text: state.remainingSeconds == null
                  ? 'buy_minutes.done_body_no_balance'.tr()
                  : 'buy_minutes.done_body'.tr(
                      namedArgs: {
                        'minutes': translationMinutes(state.remainingSeconds!),
                      },
                    ),
              buttons: _doneButtons(context),
            ),
            BuyMinutesStep.failed => _Result(
              icon: Icons.priority_high_rounded,
              color: const Color(0xFFB3261E),
              background: const Color(0xFFFDECEC),
              title: 'buy_minutes.failed_title'.tr(),
              text: 'buy_minutes.failed_body'.tr(),
              buttons: [
                FilledButton(
                  onPressed: cubit.chooseAgain,
                  child: Text('buy_minutes.try_again'.tr()),
                ),
                OutlinedButton(
                  onPressed: context.popIfCurrent,
                  child: Text('buy_minutes.cancel'.tr()),
                ),
              ],
            ),
            _ => TranslationPage(
              title: 'buy_minutes.title'.tr(),
              body: _Packages(state),
            ),
          };
        },
      );

  List<Widget> _doneButtons(BuildContext context) => switch (from) {
    BuyMinutesFrom.call => [
      FilledButton(
        onPressed: context.popIfCurrent,
        child: Text('buy_minutes.back_to_call'.tr()),
      ),
    ],
    BuyMinutesFrom.profile || BuyMinutesFrom.talkTranslate => [
      FilledButton(
        onPressed: () => from == BuyMinutesFrom.talkTranslate
            ? context.popIfCurrent()
            : context.pushReplacement(AppRouterName.talkTranslate),
        child: Text('buy_minutes.start_translating'.tr()),
      ),
      OutlinedButton(
        onPressed: () => context.go(AppRouterName.home),
        child: Text('buy_minutes.back_to_chats'.tr()),
      ),
    ],
  };
}

class _Packages extends StatelessWidget {
  const _Packages(this.state);

  final BuyMinutesState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BuyMinutesCubit>();
    final selected = state.selected;
    final busy = state.step != BuyMinutesStep.choosing;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            children: [
              _Balance(state.remainingSeconds),
              const SizedBox(height: 16),
              if (state.step == BuyMinutesStep.loading)
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (state.step == BuyMinutesStep.loadFailed) ...[
                _error(context, state.error ?? FuelErrorCode.unknown),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: cubit.load,
                  child: Text('buy_minutes.try_again'.tr()),
                ),
              ] else if (state.packages.isEmpty)
                Text(
                  'buy_minutes.none'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, color: _bodyText),
                )
              else ...[
                Text(
                  'buy_minutes.choose'.tr(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final package in state.packages)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _PackageTile(
                      package,
                      selected: package == selected,
                      onTap: busy ? null : () => cubit.select(package),
                    ),
                  ),
                if (state.error != null) ...[
                  const SizedBox(height: 12),
                  _error(context, state.error!),
                ],
                const SizedBox(height: 16),
                for (final note in const [
                  'note_no_expiry',
                  'note_where',
                  'note_group',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'buy_minutes.$note'.tr(),
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.6,
                        color: _bodyText,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (selected != null && state.step != BuyMinutesStep.loading)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: FilledButton(
              key: const ValueKey('buy-minutes'),
              onPressed: busy ? null : cubit.buy,
              child: Text(
                'buy_minutes.buy'.tr(
                  namedArgs: {'minutes': _minutes(selected)},
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  Widget _error(BuildContext context, FuelErrorCode code) => Column(
    children: [
      Text(
        code == FuelErrorCode.notFound
            ? 'buy_minutes.gone'.tr()
            : fuelErrorMessage(code),
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.error, height: 1.5),
      ),
      if (code == FuelErrorCode.checkoutEmailRequired ||
          code == FuelErrorCode.checkoutProfileIncomplete)
        TextButton(
          onPressed: () => context.push(AppRouterName.profile),
          child: Text('buy_minutes.open_profile'.tr()),
        ),
    ],
  );
}

class _Balance extends StatelessWidget {
  const _Balance(this.seconds);

  final int? seconds;

  @override
  Widget build(BuildContext context) {
    final text = seconds == null ? '…' : translationMinutes(seconds!);
    // "180 minutes" has a big number and a small unit. Other forms, such as
    // "less than a minute", have no number.
    final number = RegExp(r'^\d+').stringMatch(text) ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      decoration: const BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadiusDirectional.only(
          topStart: Radius.circular(28),
          topEnd: Radius.circular(28),
          bottomStart: Radius.circular(6),
          bottomEnd: Radius.circular(28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'buy_minutes.balance'.tr(),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Color(0xFF2C5F18),
            ),
          ),
          Text.rich(
            key: const ValueKey('minutes-balance'),
            TextSpan(
              children: [
                TextSpan(
                  text: number,
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                TextSpan(text: text.substring(number.length)),
              ],
            ),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _PackageTile extends StatelessWidget {
  const _PackageTile(this.package, {required this.selected, this.onTap});

  final MinutesPackage package;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    checked: selected,
    child: Material(
      color: selected ? _selectedFill : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: selected ? AppColors.primaryDark : _choiceBorder,
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 26,
                  color: selected ? AppColors.primaryDark : _choiceBorder,
                ),
                const SizedBox(width: 14),
                Expanded(child: _PackageLine(package, size: 19)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// The minutes and their price. The price moves to a second line when both
/// don't fit, so a large text size never cuts it.
class _PackageLine extends StatelessWidget {
  const _PackageLine(this.package, {required this.size});

  final MinutesPackage package;
  final double size;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    children: [
      Text(
        _minutes(package),
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w700),
      ),
      if (package.storePrice case final price?)
        Text(price, style: _price)
      else
        MoneyText(Money(package.priceHalalas), style: _price),
    ],
  );
}

class _NewPrice extends StatelessWidget {
  const _NewPrice(this.package);

  final MinutesPackage package;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'buy_minutes.price_changed_title'.tr(),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Text(
            'buy_minutes.price_changed_body'.tr(),
            style: const TextStyle(fontSize: 16, height: 1.7, color: _bodyText),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: _selectedFill,
              borderRadius: BorderRadius.circular(20),
            ),
            child: _PackageLine(package, size: 18),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'buy_minutes.price_changed_accept'.tr(),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('buy_minutes.cancel'.tr()),
          ),
        ],
      ),
    ),
  );
}

class _Result extends StatelessWidget {
  const _Result({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.text,
    required this.buttons,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String text;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => TranslationPage(
    body: Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(
                        color: background,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(52),
                          topRight: Radius.circular(52),
                          bottomRight: Radius.circular(52),
                          bottomLeft: Radius.circular(10),
                        ),
                      ),
                      child: Icon(icon, size: 52, color: color),
                    ),
                    const SizedBox(height: 26),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 26,
                        height: 1.4,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 310),
                      child: Text(
                        text,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          height: 1.7,
                          color: _bodyText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          for (final button in buttons)
            Padding(padding: const EdgeInsets.only(top: 12), child: button),
        ],
      ),
    ),
  );
}
