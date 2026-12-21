import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_constants.dart';

/// Hidden entry to the allowance simulator (FR-060): [tapsNeeded] quick taps
/// on [child]. In builds without `ENABLE_DEV_TOOLS` it returns [child] as is,
/// so production builds carry no entry point.
class DevToolsTapTarget extends StatefulWidget {
  final Widget child;
  final int tapsNeeded;

  const DevToolsTapTarget({
    super.key,
    required this.child,
    this.tapsNeeded = 7,
  });

  @override
  State<DevToolsTapTarget> createState() => _DevToolsTapTargetState();
}

class _DevToolsTapTargetState extends State<DevToolsTapTarget> {
  int _taps = 0;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  void _onTap() {
    _taps++;
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () => _taps = 0);
    if (_taps >= widget.tapsNeeded) {
      _taps = 0;
      context.push(AppRouterName.walletDevSimulator);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AppConstants.kDevTools) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _onTap,
      child: widget.child,
    );
  }
}
