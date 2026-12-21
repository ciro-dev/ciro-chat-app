import 'dart:io' show Platform;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/services/system_settings_service.dart';
import '../../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../domain/entities/car.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../bloc/fuel_start_cubit.dart';
import '../fuel_navigation.dart';
import '../../widgets/flow_header.dart';
import '../../widgets/fuel_assets.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/icon_box.dart';
import '../../widgets/low_balance_hint.dart';
import '../../widgets/vehicle_hero_card.dart';

/// Before step 1: the four steps, then tap the car tag or scan the car QR
/// code (FR-010 to FR-016). Once the session opens, the car's hero card and
/// the station (design/screens.md §8, R-1, R-2).
class FuelStartPage extends StatefulWidget {
  const FuelStartPage({super.key, this.isAndroid, this.openSettings});

  /// Test seams.
  final bool? isAndroid;
  final SystemSettingsService? openSettings;

  @override
  State<FuelStartPage> createState() => _FuelStartPageState();
}

class _FuelStartPageState extends State<FuelStartPage>
    with WidgetsBindingObserver {
  late final SystemSettingsService _settings =
      widget.openSettings ?? SystemSettingsService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<FuelStartCubit>().init();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cubit = context.read<FuelStartCubit>();
    if (state == AppLifecycleState.paused) cubit.onAppPaused();
    if (state == AppLifecycleState.resumed) cubit.recheck();
  }

  bool get _android => widget.isAndroid ?? Platform.isAndroid;

  Future<void> _scanQr() async {
    final cubit = context.read<FuelStartCubit>();
    final raw = await context.push<String>(AppRouterName.fuelStartQr);
    if (raw != null && mounted) await cubit.startWithQr(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FuelColors.background,
      body: FuelPageText(
        child: SafeArea(
          child: _WalletBalanceBridge(
            child: Column(
              children: [
                FlowHeader(
                  title: 'fuel.start.title'.tr(),
                  stepLabel: 'fuel.start.subtitle'.tr(),
                  onBack: () => FuelNavigation.leave(context),
                ),
                Expanded(
                  child: BlocBuilder<FuelStartCubit, FuelStartState>(
                    builder: (context, state) {
                      final bar = _bottomBar(context, state);
                      return Column(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              padding: FuelSizes.page,
                              child: _content(context, state),
                            ),
                          ),
                          if (bar != null)
                            Padding(padding: FuelSizes.bottomBar, child: bar),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, FuelStartState state) {
    final cubit = context.read<FuelStartCubit>();
    switch (state) {
      case StartChecking():
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(48),
            child: CircularProgressIndicator(),
          ),
        );
      case StartReady(:final availability, :final assignedCar):
        return _ready(availability, assignedCar);
      case StartReadingTag():
        return _busy(
          'fuel.start.tap_waiting'.tr(),
          icon: Icons.nfc,
          action: TextButton(
            onPressed: cubit.onAppPaused,
            child: Text('fuel.start.tap_cancel'.tr()),
          ),
        );
      case StartLocating():
        return _busy('fuel.start.locating'.tr());
      case StartStarting():
        return _busy('fuel.start.starting'.tr());
      case StartLocationProblem(:final problem):
        return _locationProblem(context, cubit, problem);
      case StartError(:final code):
        return _problem(
          FuelErrorText(code, textAlign: TextAlign.center),
          cubit,
        );
      case StartQrNotCiro():
        return _problem(
          Text(
            'fuel.start.qr_not_ciro'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: FuelColors.error, height: 1.4),
          ),
          cubit,
        );
      case StartStarted(:final started, :final hint):
        final station = started.station;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            VehicleHeroCard(car: started.car),
            const SizedBox(height: 26),
            Text('fuel.start.started_title'.tr(), style: FuelText.sectionTitle),
            if (station != null) ...[
              const SizedBox(height: 14),
              StationCard(station: station),
            ],
            if (hint != null) ...[
              const SizedBox(height: 12),
              LowBalanceHintBanner(
                balanceHalalas: hint.balanceHalalas,
                onTopUp: () => context.push(AppRouterName.fuelTopUp),
              ),
            ],
            const SizedBox(height: 16),
          ],
        );
    }
  }

  /// The full-width main button under the page (PU-010): **Start** before the
  /// tap, then **Start** into the session once the server opened it.
  Widget? _bottomBar(BuildContext context, FuelStartState state) {
    final cubit = context.read<FuelStartCubit>();
    switch (state) {
      case StartReady(:final availability):
        final nfc = availability == TagAvailability.enabled;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MainButton(
              // No NFC: Start scans the car QR code instead (PU-012, R-1).
              key: ValueKey(nfc ? 'tap' : 'scan-qr'),
              label: 'fuel.start.begin'.tr(),
              onPressed: nfc ? cubit.startWithTag : _scanQr,
            ),
            if (nfc) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                key: const ValueKey('scan-qr'),
                onPressed: _scanQr,
                icon: SvgPicture.asset(
                  FuelAssets.qr,
                  width: 18,
                  height: 18,
                  colorFilter: const ColorFilter.mode(
                    FuelColors.primary,
                    BlendMode.srcIn,
                  ),
                ),
                label: Text('fuel.start.scan_qr'.tr()),
              ),
            ],
          ],
        );
      case StartStarted(:final started):
        return _MainButton(
          key: const ValueKey('continue'),
          label: 'fuel.start.begin'.tr(),
          onPressed: () =>
              FuelNavigation.openSession(context, started.session.id),
        );
      default:
        return null;
    }
  }

  /// PU-010, PU-011: the vehicle card, the four steps and the reminder.
  Widget _ready(TagAvailability a, Car? assignedCar) {
    // R-2: four numbered steps; the tag tap that opens the session is not one
    // of them.
    final steps = [
      (FuelAssets.qr, 'fuel.start.s1'.tr(), 'fuel.start.s1_sub'.tr()),
      (FuelAssets.greenFuel, 'fuel.start.s2'.tr(), 'fuel.start.s2_sub'.tr()),
      (FuelAssets.car, 'fuel.start.s3'.tr(), 'fuel.start.s3_sub'.tr()),
      (FuelAssets.credit, 'fuel.start.s4'.tr(), 'fuel.start.s4_sub'.tr()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        VehicleHeroCard(car: assignedCar),
        const SizedBox(height: 26),
        Text('fuel.start.steps_title'.tr(), style: FuelText.sectionTitle),
        const SizedBox(height: 14),
        _ProcessStepsCard(steps: steps),
        const SizedBox(height: 20),
        _NoteRow(
          key: const ValueKey('reminder'),
          leading: SvgPicture.asset(FuelAssets.pin, width: 16, height: 16),
          text: 'fuel.start.partner_reminder'.tr(),
        ),
        const SizedBox(height: 10),
        if (a == TagAvailability.enabled)
          _NoteRow(
            key: const ValueKey('tap-prompt'),
            leading: const Icon(
              Icons.nfc_rounded,
              size: 16,
              color: FuelColors.textSecondary,
            ),
            text: 'fuel.start.tap_hint'.tr(),
          )
        else ...[
          Container(
            key: const ValueKey('nfc-note'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: FuelColors.warningLight,
              borderRadius: BorderRadius.circular(FuelRadius.iconBox),
            ),
            child: Text(
              a == TagAvailability.disabled
                  ? 'fuel.start.nfc_off'.tr()
                  : 'fuel.start.nfc_unsupported'.tr(),
              style: const TextStyle(height: 1.5),
            ),
          ),
          if (a == TagAvailability.disabled && _android)
            TextButton(
              key: const ValueKey('nfc-settings'),
              onPressed: _settings.openNfcSettings,
              child: Text('fuel.start.open_nfc_settings'.tr()),
            ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _busy(String text, {IconData? icon, Widget? action}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        if (icon == null)
          const CircularProgressIndicator()
        else
          IconBox(icon, size: 88, radius: 44),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
        if (action != null) action,
      ],
    ),
  );

  Widget _locationProblem(
    BuildContext context,
    FuelStartCubit cubit,
    LocationProblem p,
  ) {
    final text = switch (p) {
      LocationProblem.denied => 'fuel.start.location_denied'.tr(),
      LocationProblem.deniedForever =>
        'fuel.start.location_denied_forever'.tr(),
      LocationProblem.serviceOff => 'fuel.start.location_service_off'.tr(),
      LocationProblem.timeout => 'fuel.start.location_timeout'.tr(),
    };
    final settingsAction = switch (p) {
      LocationProblem.deniedForever => (
        'fuel.start.open_settings'.tr(),
        _settings.openAppSettings,
      ),
      LocationProblem.serviceOff => (
        'fuel.start.open_settings'.tr(),
        _settings.openLocationSettings,
      ),
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          const IconBox(
            Icons.location_off_outlined,
            size: 76,
            radius: 38,
            color: FuelColors.warning,
            background: FuelColors.warningLight,
          ),
          const SizedBox(height: 12),
          Text(
            'fuel.start.location_denied_title'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            key: const ValueKey('location-text'),
            textAlign: TextAlign.center,
            style: const TextStyle(height: 1.4),
          ),
          const SizedBox(height: 20),
          if (settingsAction != null)
            FilledButton(
              key: const ValueKey('location-settings'),
              onPressed: () => settingsAction.$2(),
              child: Text(settingsAction.$1),
            ),
          TextButton(
            key: const ValueKey('try-again'),
            onPressed: cubit.reset,
            child: Text('fuel.common.retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _problem(Widget message, FuelStartCubit cubit) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      children: [
        const IconBox(
          Icons.error_outline_rounded,
          size: 76,
          radius: 38,
          color: FuelColors.error,
          background: FuelColors.errorLight,
        ),
        const SizedBox(height: 12),
        message,
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('try-again'),
          onPressed: cubit.reset,
          child: Text('fuel.common.retry'.tr()),
        ),
      ],
    ),
  );
}

/// Forwards the wallet balance to the cubit when family_allowance's cubit is
/// in scope (the router provides it); nothing else.
class _WalletBalanceBridge extends StatelessWidget {
  const _WalletBalanceBridge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    ParentWalletCubit? wallet;
    try {
      wallet = context.read<ParentWalletCubit>();
    } catch (_) {
      return child;
    }
    final cubit = context.read<FuelStartCubit>();
    cubit.setOwnerBalance(wallet.state.wallet?.balance.halalas);
    return BlocListener<ParentWalletCubit, ParentWalletState>(
      listener: (_, s) => cubit.setOwnerBalance(s.wallet?.balance.halalas),
      child: child,
    );
  }
}

/// The prototype's 56 px primary button (radius 18).
class _MainButton extends StatelessWidget {
  const _MainButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: FuelSizes.button,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: FuelColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(FuelSizes.button),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FuelRadius.button),
        ),
        textStyle: FuelText.button,
      ),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}

/// The white card of process steps (PU-011): a light green icon badge, a
/// title and a line, with hairlines between.
class _ProcessStepsCard extends StatelessWidget {
  const _ProcessStepsCard({required this.steps});

  final List<(String, String, String)> steps;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    decoration: BoxDecoration(
      color: FuelColors.surface,
      borderRadius: BorderRadius.circular(FuelRadius.card),
      boxShadow: FuelColors.cardShadow,
    ),
    child: Column(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0)
            const Divider(height: 20, thickness: 1, color: FuelColors.divider),
          Padding(
            key: ValueKey('step-${i + 1}'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                IconBox.svg(steps[i].$1, size: 46, radius: 14),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        steps[i].$2,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: FuelColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        steps[i].$3,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: FuelColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

/// A small centered note with an icon, like the station reminder.
class _NoteRow extends StatelessWidget {
  const _NoteRow({super.key, required this.leading, required this.text});

  final Widget leading;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      leading,
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: FuelColors.textSecondary,
            height: 1.4,
          ),
        ),
      ),
    ],
  );
}
