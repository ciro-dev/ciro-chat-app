import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/family_role.dart';
import '../bloc/family_role_cubit.dart';

/// `/wallet` entry point (FR-076): a linked child gets the allowance home,
/// everyone else the wallet. The role comes from the cached family state, so
/// it works offline. Needs a [FamilyRoleCubit] above it.
class WalletEntryPage extends StatefulWidget {
  final WidgetBuilder childHomeBuilder;
  final WidgetBuilder walletBuilder;

  const WalletEntryPage({
    super.key,
    required this.childHomeBuilder,
    required this.walletBuilder,
  });

  @override
  State<WalletEntryPage> createState() => _WalletEntryPageState();
}

class _WalletEntryPageState extends State<WalletEntryPage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context.read<FamilyRoleCubit>().start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<FamilyRoleCubit>().refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FamilyRoleCubit, FamilyRoleState>(
      buildWhen: (a, b) => a.role != b.role || a.loaded != b.loaded,
      builder: (context, state) {
        if (!state.loaded) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return state.role == FamilyRole.child
            ? widget.childHomeBuilder(context)
            : widget.walletBuilder(context);
      },
    );
  }
}
