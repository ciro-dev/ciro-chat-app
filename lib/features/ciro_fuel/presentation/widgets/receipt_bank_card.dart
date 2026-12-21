import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import 'fuel_assets.dart';
import 'fuel_style.dart';

/// The receipt's bank card (PU-081, R44): the prototype's card art as a
/// static picture. Its only live value is [amountHalalas]. The card holder
/// and number places show dots, never a name or digits: the card is not tied
/// to any card data.
///
/// Its bank, mada and network marks appear nowhere else (PU-002, PU-093).
class ReceiptBankCard extends StatelessWidget {
  const ReceiptBankCard({super.key, required this.amountHalalas});

  final int amountHalalas;

  /// The art as drawn; not data.
  static const _bankNameAr = 'مصرف الراجحي';
  static const _bankNameEn = 'alrajhi bank';
  static const _network = 'VISA';
  static const _maskedHolder = '•••• ••••';
  static const _maskedNumber = '•••• •••• •••• ••••';

  static const _white = ColorFilter.mode(Colors.white, BlendMode.srcIn);

  @override
  Widget build(BuildContext context) {
    final amount = formatMoney(Money(amountHalalas), context.locale.toString());
    return Container(
      key: const ValueKey('receipt-card'),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      decoration: BoxDecoration(
        color: FuelColors.receiptCard,
        borderRadius: BorderRadius.circular(24),
        boxShadow: FuelColors.receiptShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The bank mark and name; the masked number and holder.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SvgPicture.asset(
                      FuelAssets.bankIcon,
                      width: 38,
                      height: 38,
                      colorFilter: _white,
                    ),
                    const SizedBox(width: 10),
                    const Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _Fit(
                            Text(
                              _bankNameAr,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                          ),
                          _Fit(
                            Text(
                              _bankNameEn,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _Fit(
                      Text(
                        _maskedNumber,
                        key: ValueKey('receipt-number'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                    SizedBox(height: 4),
                    _Fit(
                      Text(
                        _maskedHolder,
                        key: ValueKey('receipt-holder'),
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // mada; contactless and the chip.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SvgPicture.asset(
                FuelAssets.mada,
                height: 24,
                colorFilter: _white,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.asset(
                    FuelAssets.contactless,
                    width: 22,
                    height: 22,
                    colorFilter: _white,
                  ),
                  const SizedBox(width: 8),
                  const _EmvChip(),
                ],
              ),
            ],
          ),
          const SizedBox(height: 22),
          // The network label; the amount paid.
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const _Fit(
                Text(
                  _network,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'fuel.result.amount_paid'.tr(),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontFamily: FuelFont.family,
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 6,
                      children: [
                        Text(
                          amount,
                          key: const ValueKey('receipt-amount'),
                          style: const TextStyle(
                            fontFamily: FuelFont.family,
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                        Text(
                          'fuel.common.sar'.tr(),
                          style: const TextStyle(
                            fontFamily: FuelFont.family,
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Card art that shrinks rather than overflows at large text sizes.
class _Fit extends StatelessWidget {
  const _Fit(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: child);
}

class _EmvChip extends StatelessWidget {
  const _EmvChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 31,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE5E7EB), Color(0xFFBCC3CC)],
        ),
        border: Border.all(color: Colors.white60, width: 0.8),
      ),
      child: CustomPaint(painter: _EmvChipLinesPainter()),
    );
  }
}

/// The chip's contact lines, from the prototype's card.
class _EmvChipLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF6B7280).withValues(alpha: 0.55)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(0, size.height * 0.34),
      Offset(size.width * 0.35, size.height * 0.34),
      paint,
    );
    canvas.drawLine(
      Offset(0, size.height * 0.66),
      Offset(size.width * 0.35, size.height * 0.66),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.65, size.height * 0.34),
      Offset(size.width, size.height * 0.34),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.65, size.height * 0.66),
      Offset(size.width, size.height * 0.66),
      paint,
    );

    canvas.drawLine(
      Offset(size.width * 0.35, 0),
      Offset(size.width * 0.35, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.65, 0),
      Offset(size.width * 0.65, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.35, size.height * 0.5),
      Offset(size.width * 0.65, size.height * 0.5),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
