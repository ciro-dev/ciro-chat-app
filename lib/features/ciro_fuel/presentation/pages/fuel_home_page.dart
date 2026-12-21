import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../family_allowance/presentation/widgets/last_updated_label.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/person.dart';
import '../../domain/entities/transaction_item.dart';
import '../bloc/fuel_home_cubit.dart';
import '../widgets/car_tile.dart';
import '../widgets/driver_tile.dart';
import '../widgets/flow_header.dart';
import '../widgets/fuel_assets.dart';
import '../widgets/fuel_error_text.dart';
import '../widgets/fuel_logo.dart';
import '../widgets/fuel_page_text.dart';
import '../widgets/fuel_style.dart';
import '../widgets/fuel_wallet_card.dart';
import '../widgets/home_side_switch.dart';
import '../widgets/icon_box.dart';
import '../widgets/section_header.dart';
import '../widgets/session_summary_card.dart';
import '../widgets/transaction_tile.dart';
import '../widgets/vehicle_hero_card.dart';
import 'fuel_navigation.dart';

/// Opens [location] on top of the home. The home reloads when it is on top
/// again (`didPopNext`), not when this push returns: Start hands its place to
/// the session (`pushReplacement`), so Start's push never returns.
void _open(BuildContext context, String location) {
  unawaited(context.push<void>(location));
}

/// Fuel home, laid out like the real UI's owner home (design/screens.md §8):
/// the Ciro wallet with **Top up** and this month's figures (FR-060, FR-083,
/// R-10), **Start fueling**, the banner that resumes an open session
/// (FR-056), the cars, the drivers (R-11), the newest fuelings and the
/// prices and stations links.
class FuelHomePage extends StatefulWidget {
  const FuelHomePage({super.key});

  @override
  State<FuelHomePage> createState() => _FuelHomePageState();
}

class _FuelHomePageState extends State<FuelHomePage> with RouteAware {
  // The balance stays hidden until tapped, like the wallet home.
  bool _balanceVisible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) fuelRouteObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    fuelRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// Back from a page opened on top: the session there may have ended.
  @override
  void didPopNext() {
    final cubit = context.read<FuelHomeCubit>();
    if (!cubit.isClosed) unawaited(cubit.load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FuelColors.background,
      body: FuelPageText(
        child: SafeArea(
          bottom: false,
          child: BlocBuilder<FuelHomeCubit, FuelHomeState>(
            builder: (context, state) {
              return RefreshIndicator(
                onRefresh: () async {
                  await context.read<FuelHomeCubit>().refreshCars();
                  if (context.mounted) {
                    await context.read<ParentWalletCubit>().refresh();
                  }
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
                  children: [
                    const _TopBar(),
                    if (state.showSideSwitch) ...[
                      const SizedBox(height: 4),
                      HomeSideSwitch(
                        side: state.side,
                        onChanged: context.read<FuelHomeCubit>().selectSide,
                      ),
                      const SizedBox(height: 16),
                    ] else
                      const SizedBox(height: 12),
                    if (state.side == FuelHomeSide.owner)
                      ..._ownerSide(context, state)
                    else
                      ..._driverSide(context, state),
                    const SizedBox(height: 28),
                    const _InfoLinks(),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// What I own (design R-17, owner side): the wallet, the unpaid banner,
  /// Start fueling, Vehicles, drivers and history. Never the cars I only
  /// drive.
  List<Widget> _ownerSide(BuildContext context, FuelHomeState state) => [
    BlocBuilder<ParentWalletCubit, ParentWalletState>(
      builder: (context, wallet) => FuelWalletCard(
        state: wallet,
        visible: _balanceVisible,
        onToggleVisibility: () =>
            setState(() => _balanceVisible = !_balanceVisible),
        onTopUp: () => _open(context, AppRouterName.fuelTopUp),
        spentHalalas: state.cars.isEmpty ? null : state.monthly.spentHalalas,
        litersMl: state.cars.isEmpty ? null : state.monthly.litersMl,
      ),
    ),
    const SizedBox(height: 20),
    if (state.unpaid.isNotEmpty) ...[
      _UnpaidBanner(
        items: state.unpaid,
        onTopUp: () => _open(context, AppRouterName.fuelTopUp),
        onView: () => _open(
          context,
          AppRouterName.fuelTransactionPath(state.unpaid.first.transaction.id),
        ),
        onDismiss: context.read<FuelHomeCubit>().dismissUnpaid,
      ),
      const SizedBox(height: 16),
    ],
    ..._startBlock(context, state),
    const SizedBox(height: 28),
    _CarsSection(state: state),
    if (state.cars.isNotEmpty &&
        (state.driversCount > 0 || state.sentPending > 0)) ...[
      const SizedBox(height: 28),
      _DriversSection(state: state),
    ],
    if (state.cars.isNotEmpty) ...[
      const SizedBox(height: 28),
      _SpendingSection(state: state),
    ],
  ];

  /// What I drive for someone else (design R-17, driver side): Start
  /// fueling, "My cars" (FR-075) and the invitations (FR-072).
  List<Widget> _driverSide(BuildContext context, FuelHomeState state) => [
    ..._startBlock(context, state),
    const SizedBox(height: 28),
    _DrivingSection(cars: state.drivingCars),
    if (state.pendingInvitations > 0) ...[
      const SizedBox(height: 16),
      _InvitationsEntry(
        count: state.pendingInvitations,
        onTap: () => _open(context, AppRouterName.fuelInvitations),
      ),
    ],
  ];

  /// The resume banner and Start fueling, on both sides (FR-002, FR-056).
  List<Widget> _startBlock(BuildContext context, FuelHomeState state) {
    final active = state.active;
    return [
      if (active != null) ...[
        _ResumeBanner(
          active,
          onResume: () =>
              _open(context, AppRouterName.fuelSessionPath(active.session.id)),
        ),
        const SizedBox(height: 16),
      ],
      _StartCard(onStart: () => _open(context, AppRouterName.fuelStart)),
    ];
  }
}

/// The prototype's top bar (PU-090): Back at the start side (R-16), the Ciro
/// Fuel logo in the middle, and the user's avatar in a green ring at the end
/// side. There is no picture of the user here, so the ring holds the neutral
/// placeholder (PU-005).
class _TopBar extends StatelessWidget {
  const _TopBar();

  static const _backShadow = [
    BoxShadow(
      color: Color(0x14000000),
      blurRadius: 9,
      spreadRadius: 1,
      offset: Offset(0, 4),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    return SizedBox(
      key: const ValueKey('home-top-bar'),
      height: 64,
      child: Row(
        children: [
          HeaderButton(
            icon: Icons.arrow_back_ios_new_rounded,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onTap: navigator.canPop() ? () => navigator.maybePop() : null,
            size: 40,
            radius: 12,
            shadow: _backShadow,
            borderColor: Colors.black26,
          ),
          const Expanded(child: Center(child: FuelLogo(height: 30))),
          const _AvatarRing(),
        ],
      ),
    );
  }
}

/// A green ring, a white ring, and the person icon on light green.
class _AvatarRing extends StatelessWidget {
  const _AvatarRing();

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: SizedBox(
        key: ValueKey('home-avatar'),
        width: 40,
        height: 40,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CircleAvatar(backgroundColor: FuelColors.detect, radius: 20),
            CircleAvatar(backgroundColor: Colors.white, radius: 18),
            CircleAvatar(
              backgroundColor: FuelColors.primaryLight,
              radius: 16,
              child: Icon(
                Icons.person_rounded,
                size: 20,
                color: FuelColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row of cards that scrolls sideways; every card takes the height of the
/// tallest, so a large text size grows the row instead of overflowing.
class _CardRow extends StatelessWidget {
  const _CardRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class _CarsSection extends StatelessWidget {
  const _CarsSection({required this.state});

  final FuelHomeState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FuelHomeCubit>();
    final failed = state.carsError != null && !state.offline;
    final error = Column(
      key: const ValueKey('cars-error'),
      children: [
        if (state.cars.isEmpty) Text('fuel.home.cars_error'.tr()),
        const SizedBox(height: 4),
        FuelErrorText(
          state.carsError ?? FuelErrorCode.unknown,
          textAlign: TextAlign.center,
        ),
        TextButton(
          key: const ValueKey('cars-retry'),
          onPressed: cubit.refreshCars,
          child: Text('fuel.common.retry'.tr()),
        ),
      ],
    );
    return Column(
      key: const ValueKey('cars-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'fuel.home.my_cars'.tr(),
          actionLabel: 'fuel.home.add_car'.tr(),
          actionKey: const ValueKey('add-car'),
          actionSvg: FuelAssets.plus,
          onAction: () => _open(context, AppRouterName.fuelCarNew),
        ),
        if (state.offline && state.carsSyncedAt != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: LastUpdatedLabel(
              key: const ValueKey('cars-last-updated'),
              syncedAt: state.carsSyncedAt,
            ),
          ),
        const SizedBox(height: 8),
        if (!state.carsLoaded)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (state.cars.isEmpty && failed)
          error
        else if (state.cars.isEmpty)
          _EmptyCars(onAdd: () => _open(context, AppRouterName.fuelCarNew))
        else ...[
          _CardRow(
            children: [
              for (final car in state.cars)
                CarCard(
                  car: car,
                  onTap: () =>
                      _open(context, AppRouterName.fuelCarPath(car.id)),
                ),
            ],
          ),
          if (failed)
            Padding(padding: const EdgeInsets.only(top: 8), child: error),
        ],
      ],
    );
  }
}

/// The drivers of my cars with the categories of the cars they drive (R-11),
/// and how many of my invitations are still open.
class _DriversSection extends StatelessWidget {
  const _DriversSection({required this.state});

  final FuelHomeState state;

  @override
  Widget build(BuildContext context) {
    final ids = state.driverIds;
    return Column(
      key: const ValueKey('drivers-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: 'fuel.home.drivers_title'.tr()),
        Text(
          'fuel.home.drivers_row'.tr(
            namedArgs: {
              'drivers': '${state.driversCount}',
              'pending': '${state.sentPending}',
            },
          ),
          key: const ValueKey('drivers-row'),
          style: const TextStyle(color: FuelColors.textSecondary),
        ),
        if (ids.isNotEmpty) ...[
          const SizedBox(height: 12),
          _CardRow(
            children: [
              for (final id in ids)
                DriverCard(
                  person: state.people[id] ?? Person(id: id),
                  categories: state.categoriesOf(id),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// This month's newest fuelings in one card (FR-083). The month's totals are
/// on the wallet card.
class _SpendingSection extends StatelessWidget {
  const _SpendingSection({required this.state});

  final FuelHomeState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('spending-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'fuel.home.history_title'.tr(),
          actionLabel: 'fuel.history.see_all'.tr(),
          actionKey: const ValueKey('see-history'),
          onAction: () => _open(context, AppRouterName.fuelTransactionsPath()),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: fuelCardDecoration(),
          child: state.recent.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'fuel.history.empty_title'.tr(),
                    key: const ValueKey('recent-empty'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: FuelColors.textSecondary),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < state.recent.length; i++) ...[
                      if (i > 0) const Divider(),
                      TransactionTile(
                        item: state.recent[i],
                        inCard: true,
                        onTap: () => _open(
                          context,
                          AppRouterName.fuelTransactionPath(
                            state.recent[i].transaction.id,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// Anyone can look up prices and partner stations (FR-084, FR-085).
class _InfoLinks extends StatelessWidget {
  const _InfoLinks();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _LinkTile(
            key: const ValueKey('open-prices'),
            icon: Icons.sell_outlined,
            label: 'fuel.prices.title'.tr(),
            onTap: () => _open(context, AppRouterName.fuelPrices),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _LinkTile(
            key: const ValueKey('open-stations'),
            svg: FuelAssets.pin,
            label: 'fuel.stations.title'.tr(),
            onTap: () => _open(context, AppRouterName.fuelStations),
          ),
        ),
      ],
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    super.key,
    this.icon,
    this.svg,
    required this.label,
    required this.onTap,
  });

  /// A Material icon where design §9.3 has no prototype icon ([svg]).
  final IconData? icon;
  final String? svg;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FuelColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FuelRadius.tile),
        side: const BorderSide(color: FuelColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(FuelRadius.tile),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              svg != null
                  ? IconBox.svg(svg!, size: 44, radius: 14)
                  : IconBox(icon!, size: 44, radius: 14),
              const SizedBox(height: 10),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InvitationsEntry extends StatelessWidget {
  const _InvitationsEntry({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FuelColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FuelRadius.tile),
        side: const BorderSide(color: FuelColors.primary),
      ),
      child: InkWell(
        key: const ValueKey('invitations-entry'),
        borderRadius: BorderRadius.circular(FuelRadius.tile),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const IconBox(Icons.mail_outline_rounded, size: 44, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'fuel.home.invitations_waiting'.tr(
                    namedArgs: {'n': '$count'},
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: FuelColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "My cars" on the driver side: the cars I drive for someone else
/// (FR-075). One car takes the real UI's hero card (`step1-verifi.png`),
/// several scroll sideways, none says no owner added me yet.
class _DrivingSection extends StatelessWidget {
  const _DrivingSection({required this.cars});

  final List<Car> cars;

  @override
  Widget build(BuildContext context) {
    void openCar(Car car) => _open(context, AppRouterName.fuelCarPath(car.id));
    return Column(
      key: const ValueKey('driving-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: 'fuel.home.driving_title'.tr()),
        const SizedBox(height: 8),
        if (cars.isEmpty)
          Container(
            key: const ValueKey('driving-empty'),
            padding: const EdgeInsets.all(20),
            decoration: fuelCardDecoration(radius: FuelRadius.tile),
            child: Text(
              'fuel.home.driving_empty'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: FuelColors.textSecondary),
            ),
          )
        else if (cars.length == 1)
          VehicleHeroCard(
            key: ValueKey('driving-hero-${cars.single.id}'),
            car: cars.single,
            caption: 'fuel.home.assigned_car'.tr(),
            ownerName: cars.single.owner?.name,
            onTap: () => openCar(cars.single),
          )
        else
          _CardRow(
            children: [
              for (final car in cars)
                CarCard(car: car, onTap: () => openCar(car)),
            ],
          ),
      ],
    );
  }
}

class _EmptyCars extends StatelessWidget {
  const _EmptyCars({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('cars-empty'),
      padding: const EdgeInsets.all(20),
      decoration: fuelCardDecoration(),
      child: Column(
        children: [
          const IconBox.svg(FuelAssets.car, size: 64, radius: 20),
          const SizedBox(height: 12),
          Text(
            'fuel.home.empty_title'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            'fuel.home.empty_body'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: FuelColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const ValueKey('empty-add-car'),
            onPressed: onAdd,
            icon: SvgPicture.asset(
              FuelAssets.plus,
              width: 20,
              height: 20,
              colorFilter: const ColorFilter.mode(
                FuelColors.primary,
                BlendMode.srcIn,
              ),
            ),
            label: Text('fuel.home.add_car'.tr()),
          ),
        ],
      ),
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: fuelCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBox.svg(
                FuelAssets.greenFuel,
                size: 52,
                radius: FuelRadius.iconBox,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'fuel.home.start_subtitle'.tr(),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('start-fueling'),
            onPressed: onStart,
            style: FilledButton.styleFrom(
              backgroundColor: FuelColors.primary,
              minimumSize: const Size.fromHeight(FuelSizes.button),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(FuelRadius.button),
              ),
              textStyle: FuelText.button,
            ),
            icon: SvgPicture.asset(
              FuelAssets.fuel,
              width: 20,
              height: 20,
              colorFilter: const ColorFilter.mode(
                Colors.white,
                BlendMode.srcIn,
              ),
            ),
            label: Text('fuel.home.start_fueling'.tr()),
          ),
        ],
      ),
    );
  }
}

/// FR-055: the failed fueling at the top of home, with **Top up**. The
/// wording names no reason: the owner's response doesn't carry one.
class _UnpaidBanner extends StatelessWidget {
  const _UnpaidBanner({
    required this.items,
    required this.onTopUp,
    required this.onView,
    required this.onDismiss,
  });

  final List<TransactionItem> items;
  final VoidCallback onTopUp;
  final VoidCallback onView;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final body = items.length == 1
        ? 'fuel.home.unpaid_body_one'.tr(
            namedArgs: {'car': transactionCarLabel(items.first)},
          )
        : 'fuel.home.unpaid_body_many'.tr(namedArgs: {'n': '${items.length}'});
    return Container(
      key: const ValueKey('unpaid-banner'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FuelColors.errorLight,
        borderRadius: BorderRadius.circular(FuelRadius.tile),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBox(
                Icons.error_outline_rounded,
                size: 40,
                radius: 12,
                color: FuelColors.error,
                background: FuelColors.surface,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'fuel.home.unpaid_title'.tr(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('unpaid-dismiss'),
                tooltip: 'fuel.home.unpaid_dismiss'.tr(),
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(body, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('unpaid-top-up'),
                onPressed: onTopUp,
                child: Text('fuel.home.unpaid_top_up'.tr()),
              ),
              TextButton(
                key: const ValueKey('unpaid-view'),
                onPressed: onView,
                child: Text('fuel.home.unpaid_view'.tr()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResumeBanner extends StatelessWidget {
  const _ResumeBanner(this.active, {required this.onResume});

  final StartedSession active;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    // The step the driver comes back to (design/screens.md §8, R-2).
    final step = switch (active.session.status) {
      SessionStatus.tagScanned => 1,
      SessionStatus.dashboardBeforeDone => 2,
      SessionStatus.pumpDone => 3,
      SessionStatus.dashboardAfterDone ||
      SessionStatus.manualReviewPending => 4,
      _ => 1,
    };
    final body = active.session.awaitingOwner
        ? 'fuel.home.resume_awaiting'.tr()
        : '${'fuel.home.resume_body'.tr()} '
              '(${'fuel.home.resume_step'.tr(namedArgs: {'n': '$step'})})';
    return Container(
      key: const ValueKey('resume-banner'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FuelColors.surface,
        borderRadius: BorderRadius.circular(FuelRadius.card),
        border: Border.all(color: FuelColors.primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBox(Icons.timelapse_rounded, size: 44, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'fuel.home.resume_title'.tr(),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: const TextStyle(
              color: FuelColors.textSecondary,
              height: 1.5,
            ),
          ),
          if (active.car != null || active.station != null) ...[
            const SizedBox(height: 12),
            SessionSummaryCard(car: active.car, station: active.station),
          ],
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('resume'),
            onPressed: () =>
                context.push(AppRouterName.fuelSessionPath(active.session.id)),
            child: Text('fuel.home.resume_button'.tr()),
          ),
        ],
      ),
    );
  }
}
