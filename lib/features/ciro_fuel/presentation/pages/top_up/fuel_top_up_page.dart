import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../../payment/presentation/widgets/wallet_numpad.dart';
import '../../../domain/entities/fuel_failure.dart';
import '../../bloc/fuel_top_up_cubit.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import 'fuel_checkout_webview_page.dart';

/// Top up the wallet by EdfaPay checkout (R22).
class FuelTopUpPage extends StatelessWidget {
  const FuelTopUpPage({super.key, this.returnPrefixes});

  /// Overridable in tests; defaults to the app configuration.
  final List<String>? returnPrefixes;

  Future<void> _openCheckout(BuildContext context, Uri url) async {
    final cubit = context.read<FuelTopUpCubit>();
    final returned = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => FuelCheckoutWebViewPage(
          url: url,
          returnPrefixes:
              returnPrefixes ?? AppConstants.fuelCheckoutReturnUrlPrefixes,
        ),
      ),
    );
    if (cubit.isClosed) return;
    if (returned == true) {
      cubit.onReturnUrl();
    } else {
      cubit.onWebViewClosed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<FuelTopUpCubit, FuelTopUpState>(
      listenWhen: (a, b) =>
          a.step != TopUpStep.paying && b.step == TopUpStep.paying,
      listener: (context, state) {
        final url = state.redirectUrl;
        if (url != null) _openCheckout(context, url);
      },
      builder: (context, state) {
        return Scaffold(
          backgroundColor: FuelColors.background,
          appBar: FuelAppBar(title: Text('fuel.top_up.title'.tr())),
          body: FuelPageText(
            child: SafeArea(
              child: switch (state.step) {
                TopUpStep.done => _Done(state),
                TopUpStep.failed => _Failed(),
                TopUpStep.stillPending => _StillPending(),
                TopUpStep.confirming => _Waiting('fuel.top_up.confirming'.tr()),
                _ => _Amount(state),
              },
            ),
          ),
        );
      },
    );
  }
}

class _Amount extends StatefulWidget {
  const _Amount(this.state);

  final FuelTopUpState state;

  @override
  State<_Amount> createState() => _AmountState();
}

class _AmountState extends State<_Amount> {
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final cubit = context.read<FuelTopUpCubit>();
    final creating =
        state.step == TopUpStep.creating || state.step == TopUpStep.paying;
    final needsEmail = state.step == TopUpStep.needsEmail;
    return Padding(
      padding: FuelSizes.page,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Text(
            'fuel.top_up.amount_label'.tr(),
            style: const TextStyle(color: FuelColors.textSecondary),
          ),
          const SizedBox(height: 6),
          Text(
            key: const ValueKey('top-up-amount'),
            state.amountInput.isEmpty
                ? '0 ${'fuel.common.sar'.tr()}'
                : '${state.amountInput} ${'fuel.common.sar'.tr()}',
            style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'fuel.top_up.limits'.tr(),
            key: const ValueKey('top-up-limits'),
            style: TextStyle(
              color: state.amountInput.isNotEmpty && !state.amountValid
                  ? FuelColors.error
                  : FuelColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          if (state.error != null && !needsEmail)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FuelErrorText(state.error!, textAlign: TextAlign.center),
            ),
          if (state.error == FuelErrorCode.checkoutProfileIncomplete)
            TextButton(
              key: const ValueKey('open-profile'),
              onPressed: () => context.push(AppRouterName.profile),
              child: Text('fuel.top_up.profile_link'.tr()),
            ),
          const Spacer(),
          if (needsEmail) ...[
            Text(
              'fuel.top_up.email_title'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text('fuel.top_up.email_body'.tr(), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('top-up-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: 'fuel.top_up.email_label'.tr(),
                errorText: state.emailInvalid
                    ? 'fuel.top_up.email_invalid'.tr()
                    : null,
                filled: true,
                fillColor: FuelColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(FuelRadius.iconBox),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('top-up-email-continue'),
                onPressed: () => cubit.submitEmail(_email.text),
                child: Text('fuel.top_up.email_continue'.tr()),
              ),
            ),
          ] else ...[
            WalletNumpad(
              onDigitTap: cubit.typeDigit,
              onBackspace: cubit.backspace,
              onNext: cubit.pay,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('top-up-pay'),
                onPressed: state.amountValid && !creating ? cubit.pay : null,
                child: Text(
                  creating
                      ? 'fuel.top_up.creating'.tr()
                      : 'fuel.top_up.pay'.tr(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'fuel.top_up.secure'.tr(),
              style: const TextStyle(
                fontSize: 12,
                color: FuelColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(text, key: const ValueKey('top-up-waiting')),
      ],
    ),
  );
}

class _Done extends StatelessWidget {
  const _Done(this.state);

  final FuelTopUpState state;

  @override
  Widget build(BuildContext context) {
    final amount = formatMoney(
      Money(state.amountHalalas ?? 0),
      context.locale.toString(),
      currency: 'fuel.common.sar'.tr(),
    );
    return _Outcome(
      icon: Icons.check_circle,
      color: FuelColors.primary,
      title: 'fuel.top_up.done_title'.tr(),
      body: 'fuel.top_up.done_body'.tr(namedArgs: {'amount': amount}),
      primary: FilledButton(
        key: const ValueKey('top-up-done'),
        onPressed: () => context.canPop()
            ? context.pop()
            : context.go(AppRouterName.fuelHome),
        child: Text('fuel.common.done'.tr()),
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _Outcome(
    icon: Icons.error_outline,
    color: FuelColors.error,
    title: 'fuel.top_up.failed_title'.tr(),
    body: 'fuel.top_up.failed_body'.tr(),
    primary: FilledButton(
      key: const ValueKey('top-up-retry'),
      onPressed: context.read<FuelTopUpCubit>().retry,
      child: Text('fuel.top_up.try_again'.tr()),
    ),
  );
}

class _StillPending extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _Outcome(
    icon: Icons.hourglass_bottom,
    color: FuelColors.warning,
    title: 'fuel.top_up.pending_title'.tr(),
    body: 'fuel.top_up.pending_body'.tr(),
    primary: FilledButton(
      key: const ValueKey('top-up-check-again'),
      onPressed: context.read<FuelTopUpCubit>().checkAgain,
      child: Text('fuel.top_up.check_again'.tr()),
    ),
    secondary: TextButton(
      key: const ValueKey('top-up-close'),
      onPressed: () =>
          context.canPop() ? context.pop() : context.go(AppRouterName.fuelHome),
      child: Text('fuel.common.close'.tr()),
    ),
  );
}

class _Outcome extends StatelessWidget {
  const _Outcome({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.primary,
    this.secondary,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final Widget primary;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 72, color: color),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(height: 1.4),
        ),
        const SizedBox(height: 24),
        SizedBox(width: double.infinity, child: primary),
        if (secondary != null) secondary!,
      ],
    ),
  );
}
