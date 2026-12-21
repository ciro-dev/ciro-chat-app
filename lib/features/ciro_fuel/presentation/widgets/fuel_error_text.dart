import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_failure.dart';
import 'fuel_style.dart';

/// The user-facing text for a [FuelErrorCode]. Never shows a raw message.
String fuelErrorMessage(FuelErrorCode code) => 'fuel.errors.${code.name}'.tr();

class FuelErrorText extends StatelessWidget {
  const FuelErrorText(this.code, {super.key, this.style, this.textAlign});

  final FuelErrorCode code;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    fuelErrorMessage(code),
    textAlign: textAlign,
    style:
        style ??
        const TextStyle(fontSize: 14, color: FuelColors.error, height: 1.4),
  );
}
