import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/routing/app_router.dart';
import '../../domain/entities/minutes_package.dart';
import '../bloc/minutes_shop.dart';

/// Where the user came from, and so where they go after buying.
enum BuyMinutesFrom { profile, call, talkTranslate }

/// A way into the buy screen. It is there only while the server has minutes for
/// sale: in production that needs a real payment provider first.
class BuyMinutesLink extends StatefulWidget {
  const BuyMinutesLink({
    super.key,
    required this.from,
    required this.builder,
    this.otherwise = const SizedBox.shrink(),
  });

  final BuyMinutesFrom from;

  /// [open] still works after the sheet or message with this link has closed.
  /// It completes when the user comes back from the buy screen.
  final Widget Function(BuildContext context, Future<void> Function() open)
  builder;

  /// Shown while there is nothing for sale.
  final Widget otherwise;

  @override
  State<BuyMinutesLink> createState() => _BuyMinutesLinkState();
}

class _BuyMinutesLinkState extends State<BuyMinutesLink> {
  final _shop = getIt<MinutesShop>();

  @override
  void initState() {
    super.initState();
    unawaited(_shop.load());
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<MinutesShop, List<MinutesPackage>>(
        bloc: _shop,
        builder: (context, packages) {
          if (packages.isEmpty) return widget.otherwise;
          final router = GoRouter.of(context);
          return widget.builder(
            context,
            () => router.push(AppRouterName.buyMinutes, extra: widget.from),
          );
        },
      );
}
