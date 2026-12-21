import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../family_allowance/presentation/widgets/allowance_error_text.dart';
import '../../../family_allowance/presentation/widgets/last_updated_label.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/rules/liters_display.dart';
import 'fuel_assets.dart';
import 'fuel_logo.dart';
import 'fuel_style.dart';
import 'masked_value.dart';

/// The owner's Ciro wallet on Fuel home (FR-060, PU-091–PU-093), drawn like
/// the prototype's wallet card: the painted background and nozzle, the Ciro
/// logo, **Top up**, the wallet's name and balance with the eye, and this
/// month's spending and liters (FR-083).
///
/// The eye shows or hides the balance and both figures together; they start
/// hidden (PU-092). No bank name, logo or card-network mark (PU-093).
class FuelWalletCard extends StatelessWidget {
  const FuelWalletCard({
    super.key,
    required this.state,
    required this.visible,
    required this.onToggleVisibility,
    required this.onTopUp,
    this.spentHalalas,
    this.litersMl,
  });

  final ParentWalletState state;
  final bool visible;
  final VoidCallback onToggleVisibility;
  final VoidCallback onTopUp;

  /// This month's figures; left out for a user with no car of their own.
  final int? spentHalalas;
  final int? litersMl;

  @override
  Widget build(BuildContext context) {
    final wallet = state.wallet;
    final offline = state.errorCode == 'OFFLINE' && wallet?.syncedAt != null;
    final note = const TextStyle(color: Colors.white70, fontSize: 12);
    return Container(
      key: const ValueKey('wallet-card'),
      decoration: BoxDecoration(
        gradient: FuelColors.wallet,
        borderRadius: BorderRadius.circular(FuelRadius.sheet),
        boxShadow: FuelColors.walletShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: WalletCardBackgroundPainter()),
          ),
          PositionedDirectional(
            start: -10,
            top: -5,
            child: ExcludeSemantics(
              child: Opacity(
                opacity: 0.85,
                child: Image.asset(
                  FuelAssets.fuelNozzle,
                  width: 150,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FuelLogo(height: 26, onDark: true),
                ),
                const SizedBox(height: 18),
                _BalanceSection(
                  state: state,
                  visible: visible,
                  onToggleVisibility: onToggleVisibility,
                  onTopUp: onTopUp,
                ),
                if (offline) ...[
                  const SizedBox(height: 6),
                  LastUpdatedLabel(syncedAt: wallet!.syncedAt, style: note),
                ] else if (wallet == null && state.errorCode != null) ...[
                  const SizedBox(height: 6),
                  Text(allowanceErrorMessage(state.errorCode), style: note),
                ],
                if (spentHalalas != null && litersMl != null) ...[
                  const SizedBox(height: 18),
                  Container(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                  const SizedBox(height: 14),
                  _Statistics(
                    spentHalalas: spentHalalas!,
                    litersMl: litersMl!,
                    masked: !visible,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// **Top up**, the wallet's name and balance with the eye, and the wallet
/// badge, as the prototype's `wallet_balance_section.dart`. With large text
/// the pill moves under the balance instead of squeezing it.
class _BalanceSection extends StatelessWidget {
  const _BalanceSection({
    required this.state,
    required this.visible,
    required this.onToggleVisibility,
    required this.onTopUp,
  });

  final ParentWalletState state;
  final bool visible;
  final VoidCallback onToggleVisibility;
  final VoidCallback onTopUp;

  @override
  Widget build(BuildContext context) {
    final wallet = state.wallet;
    final Widget balance;
    if (wallet == null && !state.loaded) {
      balance = const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
      );
    } else {
      balance = MaskedValue(
        key: const ValueKey('wallet-balance'),
        text: wallet == null
            ? '—'
            : formatMoney(wallet.balance, context.locale.toString()),
        unit: 'allowance.currency'.tr(),
        masked: wallet != null && !visible,
        style: TextStyle(
          fontFamily: FuelFont.family,
          color: Colors.white.withValues(alpha: 0.95),
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
        unitStyle: TextStyle(
          fontFamily: FuelFont.family,
          color: Colors.white.withValues(alpha: 0.85),
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
      );
    }
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'fuel.home.wallet_title'.tr(),
          style: const TextStyle(
            fontFamily: FuelFont.family,
            color: Colors.white70,
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            _Eye(visible: visible, onTap: onToggleVisibility),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: balance,
              ),
            ),
          ],
        ),
      ],
    );
    final pill = _TopUpPill(onTap: onTopUp);
    const badge = _WalletBadge();
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    if (large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: details),
              const SizedBox(width: 10),
              badge,
            ],
          ),
          const SizedBox(height: 14),
          pill,
        ],
      );
    }
    return Row(
      children: [
        const SizedBox(width: 8),
        pill,
        const SizedBox(width: 10),
        Expanded(child: details),
        const SizedBox(width: 8),
        badge,
      ],
    );
  }
}

/// The eye that shows or hides the balance and the month's figures.
class _Eye extends StatelessWidget {
  const _Eye({required this.visible, required this.onTap});

  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const ValueKey('balance-toggle'),
      tooltip: visible
          ? 'fuel.home.hide_balance'.tr()
          : 'fuel.home.show_balance'.tr(),
      onPressed: onTap,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: Icon(
        visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        color: Colors.white,
        size: 20,
      ),
    );
  }
}

/// The white **Top up** pill with the plus icon.
class _TopUpPill extends StatelessWidget {
  const _TopUpPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(FuelRadius.pill),
      child: InkWell(
        key: const ValueKey('top-up'),
        borderRadius: BorderRadius.circular(FuelRadius.pill),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(FuelAssets.plus, width: 20, height: 20),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'fuel.home.top_up'.tr(),
                  style: const TextStyle(
                    fontFamily: FuelFont.family,
                    color: Color(0xFF0A4A4B),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The wallet badge: the prototype's stroked wallet in a frosted square.
class _WalletBadge extends StatelessWidget {
  const _WalletBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(FuelRadius.iconBox),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
          width: 1.2,
        ),
      ),
      child: const Center(
        child: CustomPaint(
          size: Size(24, 24),
          painter: WalletIconPainter(color: Colors.white),
        ),
      ),
    );
  }
}

/// This month's spending and liters, masked with the balance.
class _Statistics extends StatelessWidget {
  const _Statistics({
    required this.spentHalalas,
    required this.litersMl,
    required this.masked,
  });

  final int spentHalalas;
  final int litersMl;
  final bool masked;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _Statistic(
              title: 'fuel.home.month_spent'.tr(),
              value: MaskedValue(
                key: const ValueKey('month-spent'),
                text: formatMoney(
                  Money(spentHalalas),
                  context.locale.toString(),
                ),
                unit: 'allowance.currency'.tr(),
                masked: masked,
                style: _value,
              ),
            ),
          ),
          Container(
            width: 1,
            constraints: const BoxConstraints(minHeight: 44),
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: Colors.white.withValues(alpha: 0.18),
          ),
          Expanded(
            child: _Statistic(
              title: 'fuel.home.month_liters'.tr(),
              value: MaskedValue(
                key: const ValueKey('month-liters'),
                text: LitersDisplay.format(litersMl),
                unit: 'fuel.common.liters'.tr(),
                masked: masked,
                style: _value,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _value = TextStyle(
    fontFamily: FuelFont.family,
    color: Colors.white,
    fontSize: 14,
    fontWeight: FontWeight.w400,
  );
}

class _Statistic extends StatelessWidget {
  const _Statistic({required this.title, required this.value});

  final String title;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: FuelFont.family,
            color: Colors.white.withValues(alpha: 0.82),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        DefaultTextStyle.merge(textAlign: TextAlign.center, child: value),
      ],
    );
  }
}

/// The wallet card's radial glows and faint diagonal slash, from the
/// prototype's `wallet_card_painters.dart`.
class WalletCardBackgroundPainter extends CustomPainter {
  const WalletCardBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);

    final topLeftGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.95, -0.95),
        radius: 0.9,
        colors: [
          const Color(0xFF28B463).withValues(alpha: 0.55),
          const Color(0xFF28B463).withValues(alpha: 0),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, topLeftGlow);

    final bottomRightGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.95, 0.95),
        radius: 0.85,
        colors: [
          const Color(0xFF229954).withValues(alpha: 0.45),
          const Color(0xFF229954).withValues(alpha: 0),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, bottomRightGlow);

    final slashPath = Path()
      ..moveTo(size.width * 0.36, 0)
      ..lineTo(size.width * 0.62, 0)
      ..lineTo(size.width * 0.30, size.height)
      ..lineTo(size.width * 0.04, size.height)
      ..close();
    canvas.drawPath(
      slashPath,
      Paint()..color = Colors.white.withValues(alpha: 0.04),
    );
  }

  @override
  bool shouldRepaint(covariant WalletCardBackgroundPainter oldDelegate) =>
      false;
}

/// The stroked wallet icon in the card's badge, from the prototype's
/// `wallet_card_painters.dart`.
class WalletIconPainter extends CustomPainter {
  const WalletIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path1 = Path()
      ..moveTo(21, 12)
      ..lineTo(21, 7)
      ..lineTo(5, 7)
      ..cubicTo(4.46957, 7, 3.96086, 6.78929, 3.58579, 6.41421)
      ..cubicTo(3.21071, 6.03914, 3, 5.53043, 3, 5)
      ..cubicTo(3, 4.46957, 3.21071, 3.96086, 3.58579, 3.58579)
      ..cubicTo(3.96086, 3.21071, 4.46957, 3, 5, 3)
      ..lineTo(19, 3)
      ..lineTo(19, 7);
    canvas.drawPath(path1, paint);

    final path2 = Path()
      ..moveTo(3, 5)
      ..lineTo(3, 19)
      ..cubicTo(3, 19.5304, 3.21071, 20.0391, 3.58579, 20.4142)
      ..cubicTo(3.96086, 20.7893, 4.46957, 21, 5, 21)
      ..lineTo(21, 21)
      ..lineTo(21, 16);
    canvas.drawPath(path2, paint);

    final path3 = Path()
      ..moveTo(18, 12)
      ..cubicTo(17.4696, 12, 16.9609, 12.2107, 16.5858, 12.5858)
      ..cubicTo(16.2107, 12.9609, 16, 13.4696, 16, 14)
      ..cubicTo(16, 14.5304, 16.2107, 15.0391, 16.5858, 15.4142)
      ..cubicTo(16.9609, 15.7893, 17.4696, 16, 18, 16)
      ..lineTo(22, 16)
      ..lineTo(22, 12)
      ..close();
    canvas.drawPath(path3, paint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant WalletIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
