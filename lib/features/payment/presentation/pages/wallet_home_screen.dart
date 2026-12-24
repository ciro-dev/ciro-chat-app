import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../../core/routing/app_router.dart';
import '../widgets/wallet_quick_action_button.dart';
import '../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../family_allowance/presentation/widgets/children_section.dart';
import '../../../family_allowance/presentation/widgets/parent_balance_card.dart';
import '../../../family_allowance/presentation/widgets/dev_tools_tap_target.dart';
import '../../../ciro_fuel/presentation/widgets/fuel_entry_tile.dart';
import '../../../profile/presentation/bloc/profile_cubit.dart';
import '../../../profile/presentation/widgets/profile_avatar.dart';

class WalletHomeScreen extends StatefulWidget {
  const WalletHomeScreen({super.key});

  @override
  State<WalletHomeScreen> createState() => _WalletHomeScreenState();
}

class _WalletHomeScreenState extends State<WalletHomeScreen>
    with WidgetsBindingObserver {
  bool _balanceVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 026 FR-026: the balance is refreshed when the app comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<ParentWalletCubit>().refresh();
    }
  }

  void _toggleBalanceVisibility() =>
      setState(() => _balanceVisible = !_balanceVisible);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _buildHeader(context)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                // 026 FR-026: the user's real Ciro wallet balance.
                child: BlocBuilder<ParentWalletCubit, ParentWalletState>(
                  builder: (context, wallet) => ParentBalanceCard(
                    state: wallet,
                    visible: _balanceVisible,
                    onToggleVisibility: _toggleBalanceVisibility,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Center(
                child: WalletQuickActionButton(
                  label: 'wallet.addMoney'.tr(),
                  icon: Icons.add_circle,
                  onTap: () => context.push(AppRouterName.fuelTopUp),
                ),
              ),
            ),
            // 027 FR-001: Ciro Fuel entry.
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: FuelEntryTile(),
              ),
            ),
            // 026: parent / not-yet-linked users manage children here (FR-076).
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: ChildrenSection(),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: SizedBox(
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Color(0xFF1A1A1A)),
                onPressed: () => context.pop(),
                padding: EdgeInsets.zero,
                alignment: AlignmentDirectional.centerStart,
              ),
            ),
            Align(
              alignment: Alignment.center,
              // 026 FR-060: 7 taps open the hidden simulator (dev builds only).
              child: DevToolsTapTarget(
                child: Image.asset(
                  'assets/bd563dcd9d7f8c94622a4f349454f5162e5b8a79.png',
                  width: 180,
                  height: 90,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const Text(
                    'ciro WALLET',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: BlocBuilder<ProfileCubit, ProfileState>(
                builder: (context, state) => ProfileAvatar(
                  avatarUrl: state.profile?.avatarUrl ?? '',
                  name: state.profile?.chosenName ?? '',
                  radius: 18,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
