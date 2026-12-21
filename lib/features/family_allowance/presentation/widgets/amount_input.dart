import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../payment/presentation/widgets/wallet_numpad.dart';
import '../../domain/entities/money.dart';

/// Validates a typed SAR amount: up to 7 whole digits, up to 2 decimals,
/// above zero unless [allowZero]. Returns a translation key on error.
String? validateAmountText(String text, {bool allowZero = false}) {
  final money = Money.tryParse(text);
  if (money == null) return 'allowance.amount.invalid';
  if (!allowZero && money.isZero) return 'allowance.amount.zero';
  return null;
}

/// Form field for amounts in settings-style forms.
class AmountTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? helperText;
  final String? errorText;
  final bool allowZero;
  final ValueChanged<String>? onChanged;

  const AmountTextField({
    super.key,
    required this.controller,
    required this.label,
    this.helperText,
    this.errorText,
    this.allowZero = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        helperMaxLines: 2,
        errorText: errorText,
        errorMaxLines: 3,
        suffixText: 'allowance.currency'.tr(),
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        final key = validateAmountText(value ?? '', allowZero: allowZero);
        return key?.tr();
      },
    );
  }
}

/// Full-screen style amount entry built on the wallet numpad (sheets for
/// top-up, pull-back and requests).
class AmountNumpadInput extends StatefulWidget {
  final ValueChanged<Money> onSubmitted;
  final Money? max;
  final String? maxErrorKey;
  final Money? initial;

  const AmountNumpadInput({
    super.key,
    required this.onSubmitted,
    this.max,
    this.maxErrorKey,
    this.initial,
  });

  @override
  State<AmountNumpadInput> createState() => _AmountNumpadInputState();
}

class _AmountNumpadInputState extends State<AmountNumpadInput> {
  late String _text = widget.initial?.toInputString() ?? '';
  String? _errorKey;

  void _append(String ch) {
    final next = _text + ch;
    if (next != '.' && !RegExp(r'^\d{0,7}(\.\d{0,2})?$').hasMatch(next)) return;
    setState(() {
      _text = next == '.' ? '0.' : next;
      _errorKey = null;
    });
  }

  void _backspace() {
    if (_text.isEmpty) return;
    setState(() {
      _text = _text.substring(0, _text.length - 1);
      _errorKey = null;
    });
  }

  void _submit() {
    final key = validateAmountText(_text);
    if (key != null) {
      setState(() => _errorKey = key);
      return;
    }
    final money = Money.tryParse(_text)!;
    final max = widget.max;
    if (max != null && money > max) {
      setState(
        () => _errorKey = widget.maxErrorKey ?? 'allowance.amount.invalid',
      );
      return;
    }
    widget.onSubmitted(money);
  }

  @override
  Widget build(BuildContext context) {
    final display = _text.isEmpty ? '0' : _text;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$display ${'allowance.currency'.tr()}',
          style: const TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        SizedBox(
          height: 36,
          child: _errorKey == null
              ? null
              : Text(
                  _errorKey!.tr(),
                  style: const TextStyle(color: AppColors.error),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: _text.contains('.') ? null : () => _append('.'),
            child: const Text(
              '.',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        WalletNumpad(
          onDigitTap: _append,
          onBackspace: _backspace,
          onNext: _submit,
        ),
      ],
    );
  }
}
