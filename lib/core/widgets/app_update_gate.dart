import 'dart:io';

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/video_call/presentation/bloc/call_cubit.dart';
import '../di/injection.dart';
import '../network/dio_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Covers the app with a page that leads to the store while this build is
/// older than the server allows. Without an answer the app works as usual.
class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({super.key, required this.child});

  final Widget child;

  /// An app that comes back sooner does not ask again.
  static const askAgainAfter = Duration(hours: 1);

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  /// Set while the app has to be updated.
  Uri? _store;
  DateTime? _answeredAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ask();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final answeredAt = _answeredAt;
    if (_store != null ||
        answeredAt == null ||
        DateTime.now().difference(answeredAt) >= AppUpdateGate.askAgainAfter) {
      _ask();
    }
  }

  /// Android's back button must not work on the pages below.
  @override
  Future<bool> didPopRoute() async => _covers(context.read<CallCubit>().state);

  bool _covers(CallState call) =>
      _store != null && (call is CallIdle || call is CallEnded);

  Future<void> _ask() async {
    try {
      final response = await getIt<DioClient>().dio.get<dynamic>(
        '/app/version',
        queryParameters: {'platform': Platform.isIOS ? 'ios' : 'android'},
        options: Options(extra: {DioClient.skipRefreshKey: true}),
      );
      final answer = (response.data as Map)['data'] as Map;
      final build = int.parse((await PackageInfo.fromPlatform()).buildNumber);
      if (!mounted) return;
      _answeredAt = DateTime.now();
      final tooOld = build < (answer['minimumBuild'] as int);
      final store = tooOld ? Uri.parse(answer['storeUrl'] as String) : null;
      if (store == _store) return;
      if (store != null) FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _store = store);
    } catch (e) {
      debugPrint('[AppUpdateGate] No answer: $e');
    }
  }

  Future<void> _openStore() async {
    try {
      await launchUrl(_store!, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[AppUpdateGate] The store did not open: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final covered = context.select((CallCubit call) => _covers(call.state));
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (covered) BlockSemantics(child: _UpdatePage(onUpdate: _openStore)),
      ],
    );
  }
}

class _UpdatePage extends StatelessWidget {
  const _UpdatePage({required this.onUpdate});

  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      child: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const Icon(
                        Icons.system_update,
                        size: 72,
                        color: AppColors.primary,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'app_update.title'.tr(),
                        style: AppTypography.headline2,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'app_update.body'.tr(),
                        style: AppTypography.body1,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onUpdate,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
              ),
              child: Text(
                'app_update.button'.tr(),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
