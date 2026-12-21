import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/di/injection.dart';
import '../../../domain/entities/fuel_failure.dart';
import '../../bloc/dashboard_capture_cubit.dart';
import '../../bloc/fuel_result_cubit.dart';
import '../../bloc/fuel_session_cubit.dart';
import '../../bloc/fuel_to_ask_cubit.dart';
import '../../bloc/pump_capture_cubit.dart';
import '../../widgets/close_session_dialog.dart';
import '../../widgets/flow_header.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/step_progress.dart';
import '../fuel_navigation.dart';
import 'dashboard_capture_view.dart';
import 'finishing_view.dart';
import 'fuel_result_view.dart';
import 'fuel_to_ask_view.dart';
import 'pump_capture_view.dart';
import 'session_expired_view.dart';

/// One route for the whole session (FR-009, FR-056): it shows the step the
/// server says is next and creates a capture Cubit per step.
class FuelSessionPage extends StatefulWidget {
  const FuelSessionPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  State<FuelSessionPage> createState() => _FuelSessionPageState();
}

class _FuelSessionPageState extends State<FuelSessionPage> {
  /// The dashboard-after Cubit stays on screen through `finishing`, so its
  /// "sending" and **Finish** states are not cut short.
  bool _afterAlive = false;

  Future<void> _confirmClose() async {
    final choice = await showCloseSessionDialog(context);
    if (!mounted) return;
    switch (choice) {
      case CloseChoice.keepGoing:
        return;
      case CloseChoice.close:
        FuelNavigation.leave(context);
      case CloseChoice.cancelSession:
        final cubit = context.read<FuelSessionCubit>();
        final messenger = ScaffoldMessenger.of(context);
        final canceled = await cubit.cancel();
        if (!mounted) return;
        if (canceled) {
          FuelNavigation.leave(context);
        } else {
          messenger.showSnackBar(
            SnackBar(
              key: const ValueKey('cancel-failed'),
              content: Text('fuel.session_cancel.failed'.tr()),
            ),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<FuelSessionCubit, FuelSessionState>(
      listenWhen: (a, b) => a.phase != b.phase,
      listener: (context, s) {
        if (s.phase == SessionPhase.gone) FuelNavigation.leave(context);
      },
      builder: (context, state) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            // The session is over on the result: Back goes home (PU-083).
            if (state.phase == SessionPhase.result) {
              FuelNavigation.leave(context);
            } else {
              _confirmClose();
            }
          },
          child: _scaffold(context, state),
        );
      },
    );
  }

  Widget _scaffold(BuildContext context, FuelSessionState state) {
    final cubit = context.read<FuelSessionCubit>();
    final session = state.session;
    final car = state.started?.car;
    final fuel =
        car?.fuelType ?? session?.carFuelTypeSnapshot ?? session?.fuelType;

    // Capture phases are full-screen camera views with their own header.
    switch (state.phase) {
      case SessionPhase.dashboardBefore:
        return _withBanner(
          state,
          BlocProvider<DashboardCaptureCubit>(
            key: const ValueKey('capture-before'),
            create: (_) => getIt<DashboardCaptureCubit>(
              param1: DashboardCaptureMode.before,
              param2: widget.sessionId,
            )..onSessionChanged = cubit.reload,
            child: DashboardCaptureView(
              mode: DashboardCaptureMode.before,
              onClose: _confirmClose,
              onSkip: null,
              capacityMl: _capacity(state),
              car: car,
              station: state.started?.station,
            ),
          ),
          dark: true,
        );
      case SessionPhase.pump:
        if (fuel == null) {
          return _plain(
            state,
            const Center(child: FuelErrorText(FuelErrorCode.carIncomplete)),
          );
        }
        return _withBanner(
          state,
          BlocProvider<PumpCaptureCubit>(
            key: const ValueKey('capture-pump'),
            create: (_) =>
                getIt<PumpCaptureCubit>(param1: widget.sessionId, param2: fuel)
                  ..onSessionChanged = cubit.reload,
            child: PumpCaptureView(onClose: _confirmClose),
          ),
          dark: true,
        );
      case SessionPhase.dashboardAfter:
        _afterAlive = true;
        return _withBanner(state, _afterView(cubit, state), dark: true);
      case SessionPhase.finishing:
        if (_afterAlive) {
          return _withBanner(state, _afterView(cubit, state), dark: true);
        }
        return _plain(
          state,
          FinishingView(
            completing: state.completing,
            error: state.error,
            onFinish: cubit.complete,
          ),
          step: 4,
        );
      case SessionPhase.fuelToAsk:
        return _plain(
          state,
          BlocProvider<FuelToAskCubit>(
            create: (_) => getIt<FuelToAskCubit>()
              ..load(
                fuel,
                capacityMl: _capacity(state),
                levelBeforeMl: state.started?.tankLevelBeforeMl,
              ),
            child: FuelToAskView(
              fuelType: fuel,
              capacityMl: _capacity(state),
              levelBeforeMl: state.started?.tankLevelBeforeMl,
              onContinue: cubit.continueToPump,
            ),
          ),
          step: 2,
          title: 'fuel.session.fueling_title'.tr(),
        );
      case SessionPhase.result:
        return _plain(
          state,
          BlocProvider<FuelResultCubit>(
            key: const ValueKey('result'),
            create: (_) => getIt<FuelResultCubit>()..open(widget.sessionId),
            child: _ResultHost(
              onStartAgain: () => FuelNavigation.startAgain(context),
              onHome: () => FuelNavigation.leave(context),
            ),
          ),
          // The receipt has its own header, whose Close goes home (PU-083).
          header: false,
        );
      case SessionPhase.expired:
        return _plain(
          state,
          SessionExpiredView(
            onStartAgain: () => FuelNavigation.startAgain(context),
            onHome: () => FuelNavigation.leave(context),
          ),
        );
      case SessionPhase.unavailable:
        return _plain(
          state,
          _Message(
            text: 'fuel.session.unavailable'.tr(),
            action: 'fuel.common.retry'.tr(),
            onAction: cubit.reload,
          ),
        );
      case SessionPhase.loading:
      case SessionPhase.gone:
        return _plain(state, const Center(child: CircularProgressIndicator()));
    }
  }

  Widget _afterView(FuelSessionCubit cubit, FuelSessionState state) =>
      BlocProvider<DashboardCaptureCubit>(
        key: const ValueKey('capture-after'),
        create: (_) => getIt<DashboardCaptureCubit>(
          param1: DashboardCaptureMode.after,
          param2: widget.sessionId,
        )..onSessionChanged = cubit.reload,
        child: DashboardCaptureView(
          mode: DashboardCaptureMode.after,
          onClose: _confirmClose,
          capacityMl: _capacity(state),
          // The level was picked at step 1; ask here only when this phone
          // doesn't have it (the session began on another phone).
          askTankLevel: state.started?.tankLevelBeforeMl == null,
          car: state.started?.car,
          station: state.started?.station,
          session: state.session,
          tankLevelBeforeMl: state.started?.tankLevelBeforeMl,
        ),
      );

  static int? _capacity(FuelSessionState state) =>
      state.started?.car?.tankCapacityMl ??
      state.session?.carTankCapacityMlSnapshot;

  /// A light page: header, progress for a numbered step (design/screens.md
  /// §8, R-2), offline note. With no [step] there is no step label and no
  /// progress (loading, result, expired). With no [header] the body draws
  /// its own (the result).
  Widget _plain(
    FuelSessionState state,
    Widget body, {
    int? step,
    String? title,
    bool header = true,
  }) {
    return Scaffold(
      backgroundColor: FuelColors.background,
      body: FuelPageText(
        child: SafeArea(
          child: Column(
            children: [
              if (header)
                FlowHeader(
                  title: title ?? 'fuel.start.title'.tr(),
                  stepLabel: step == null
                      ? null
                      : 'fuel.capture.step_label'.tr(namedArgs: {'n': '$step'}),
                  onClose: _confirmClose,
                ),
              if (step != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: StepProgress(current: step),
                ),
              if (state.offline) const _OfflineNote(),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  Widget _withBanner(
    FuelSessionState state,
    Widget child, {
    required bool dark,
  }) {
    if (!state.offline) return child;
    return Stack(
      children: [
        child,
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(child: _OfflineNote()),
        ),
      ],
    );
  }
}

class _OfflineNote extends StatelessWidget {
  const _OfflineNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('offline-note'),
      width: double.infinity,
      color: FuelColors.warningLight,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        'fuel.session.offline_note'.tr(),
        style: const TextStyle(fontSize: 13),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    required this.action,
    required this.onAction,
  });

  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('message-action'),
            onPressed: onAction,
            child: Text(action),
          ),
        ],
      ),
    ),
  );
}

/// The result view plus the app-lifecycle hooks for the payment polling.
class _ResultHost extends StatefulWidget {
  const _ResultHost({required this.onStartAgain, required this.onHome});

  final VoidCallback onStartAgain;
  final VoidCallback onHome;

  @override
  State<_ResultHost> createState() => _ResultHostState();
}

class _ResultHostState extends State<_ResultHost> with WidgetsBindingObserver {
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cubit = context.read<FuelResultCubit>();
    if (state == AppLifecycleState.resumed) {
      cubit.onAppResumed();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      cubit.onAppPaused();
    }
  }

  @override
  Widget build(BuildContext context) =>
      FuelResultView(onStartAgain: widget.onStartAgain, onHome: widget.onHome);
}
