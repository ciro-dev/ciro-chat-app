import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../payment/presentation/widgets/buy_minutes_link.dart';
import '../../../translation/presentation/widgets/translation_consent_dialog.dart';
import '../../../translation/presentation/widgets/translation_notice.dart';
import '../../../translation/presentation/widgets/translation_page.dart';
import '../bloc/talk_translate_cubit.dart';
import '../widgets/talk_bubble.dart';
import '../widgets/talk_controls.dart';

/// Two people talk through one phone. Each holds their own button and speaks,
/// and the other reads and hears it in their language.
class TalkTranslatePage extends StatefulWidget {
  const TalkTranslatePage({super.key});

  @override
  State<TalkTranslatePage> createState() => _TalkTranslatePageState();
}

class _TalkTranslatePageState extends State<TalkTranslatePage> {
  late final _cubit = context.read<TalkTranslateCubit>();
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<TalkNotice>? _notices;

  @override
  void initState() {
    super.initState();
    _notices = _cubit.notices.listen(_tell);
    _lifecycle = AppLifecycleListener(onHide: () => _cubit.interrupt());
  }

  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    // Not in this frame: it would change the state while the page is built.
    final language = context.locale.languageCode;
    scheduleMicrotask(() {
      if (!_cubit.isClosed) unawaited(_cubit.open(language));
    });
  }

  @override
  void dispose() {
    unawaited(_notices?.cancel());
    _lifecycle.dispose();
    super.dispose();
  }

  void _tell(TalkNotice notice) {
    if (!mounted) return;
    if (notice == TalkNotice.outOfMinutes) {
      unawaited(_showOutOfMinutes());
      return;
    }
    if (notice == TalkNotice.consentNeeded) {
      unawaited(_askConsent());
      return;
    }
    final key = switch (notice) {
      TalkNotice.tryAgain => 'try_again',
      TalkNotice.offline => 'offline',
      TalkNotice.holdLonger => 'hold_longer',
      TalkNotice.microphoneRefused => 'microphone_refused',
      TalkNotice.unsupportedLanguage => 'unsupported_language',
      TalkNotice.busy => 'busy',
      TalkNotice.serviceOutage ||
      TalkNotice.outOfMinutes ||
      TalkNotice.consentNeeded => 'service_outage',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('talk_translate.$key'.tr()),
          action: notice == TalkNotice.microphoneRefused
              ? SnackBarAction(
                  label: 'talk_translate.open_settings'.tr(),
                  onPressed: () => unawaited(openAppSettings()),
                )
              : null,
        ),
      );
  }

  bool _asking = false;

  /// The finger is not on the button any more after it, so an allowed
  /// translation starts with the next press.
  Future<void> _askConsent() async {
    // Two people can press at the same time.
    if (_asking) return;
    _asking = true;
    await askTranslationConsent(context);
    _asking = false;
  }

  Future<void> _showOutOfMinutes() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => TranslationPage.themed(_OutOfMinutes(onBuy: _buy)),
  );

  /// Opens the buy screen, and reads the new balance after it.
  Future<void> _buy(Future<void> Function() open) async {
    await open();
    if (mounted) await _cubit.loadBalance();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<TalkTranslateCubit, TalkTranslateState>(
    builder: (context, state) => TranslationPage(
      title: 'talk_translate.title'.tr(),
      actions: [
        BuyMinutesLink(
          from: BuyMinutesFrom.talkTranslate,
          builder: (_, open) => _Balance(
            state.remainingSeconds,
            onTap: state.canSpeak ? () => unawaited(_buy(open)) : null,
          ),
          otherwise: _Balance(state.remainingSeconds),
        ),
        const SizedBox(width: 20),
      ],
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: LayoutBuilder(
          builder: (context, size) => Column(
            children: [
              Expanded(
                child: state.turns.isEmpty
                    ? const _Start()
                    : _Conversation(state),
              ),
              const SizedBox(height: 16),
              // Scrolls only when large text leaves too little room.
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: size.maxHeight * 0.75),
                child: SingleChildScrollView(
                  reverse: true,
                  child: state.inCall ? const _InCall() : TalkControls(state),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Conversation extends StatelessWidget {
  const _Conversation(this.state);

  final TalkTranslateState state;

  @override
  Widget build(BuildContext context) {
    final turns = state.turns;
    // Upside down, so the newest turn stays in view as its text grows.
    return ListView.separated(
      reverse: true,
      itemCount: turns.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final turn = turns[turns.length - 1 - index];
        final playing = state.playing == turn.id;
        return TalkBubble(
          turn,
          key: ValueKey(turn.id),
          playing: playing,
          onReplay: playing || state.canSpeak
              ? () => unawaited(
                  context.read<TalkTranslateCubit>().replay(turn.id),
                )
              : null,
        );
      },
    );
  }
}

/// Shown until someone speaks.
class _Start extends StatelessWidget {
  const _Start();

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        children: [
          // The logo, faded toward white. `cover` cuts the empty space above and
          // below the bubbles.
          Image.asset(
            'assets/icons/logo.png',
            width: 172,
            height: 112,
            fit: BoxFit.cover,
            color: Colors.white.withValues(alpha: 0.72),
            colorBlendMode: BlendMode.srcATop,
            excludeFromSemantics: true,
          ),
          const SizedBox(height: 20),
          Text(
            'talk_translate.start_title'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(
              'talk_translate.start_body'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                height: 1.7,
                color: TranslationPage.bodyText,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The call has the microphone, so there are no buttons.
class _InCall extends StatelessWidget {
  const _InCall();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      spacing: 14,
      children: [
        const Icon(Icons.phone_in_talk_outlined, color: AppColors.primaryDark),
        Expanded(
          child: Text(
            'talk_translate.in_call'.tr(),
            style: const TextStyle(
              fontSize: 16,
              height: 1.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

/// The minutes left. A tap opens the buy screen.
class _Balance extends StatelessWidget {
  const _Balance(this.seconds, {this.onTap});

  final int? seconds;
  final VoidCallback? onTap;

  // Its text grows no larger than the app bar's title does.
  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Material(
      color: AppColors.surface,
      shape: const StadiumBorder(side: BorderSide(color: Color(0xFFE0E0E0))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              const Icon(
                Icons.schedule,
                size: 20,
                color: AppColors.primaryDark,
              ),
              Text(
                seconds == null ? '…' : translationMinutes(seconds!),
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _OutOfMinutes extends StatelessWidget {
  const _OutOfMinutes({required this.onBuy});

  final Future<void> Function(Future<void> Function() open) onBuy;

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.pop(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'talk_translate.out_title'.tr(),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          BuyMinutesLink(
            from: BuyMinutesFrom.talkTranslate,
            builder: (_, open) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 24,
              children: [
                _text('talk_translate.out_body'),
                FilledButton(
                  onPressed: () {
                    close();
                    unawaited(onBuy(open));
                  },
                  child: Text('talk_translate.buy'.tr()),
                ),
              ],
            ),
            otherwise: _text('talk_translate.out_body_no_shop'),
          ),
          OutlinedButton(
            onPressed: close,
            child: Text('talk_translate.not_now'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _text(String key) => Text(
    key.tr(),
    style: const TextStyle(
      fontSize: 16,
      height: 1.7,
      color: TranslationPage.bodyText,
    ),
  );
}
