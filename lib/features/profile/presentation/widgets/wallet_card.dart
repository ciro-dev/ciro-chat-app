import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../family_allowance/presentation/widgets/allowance_error_text.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';

/// The user's Ciro wallet balance. Offline it keeps showing the last known one.
class WalletCard extends StatefulWidget {
  final ParentWalletState state;

  const WalletCard({super.key, required this.state});

  @override
  State<WalletCard> createState() => _WalletCardState();
}

class _WalletCardState extends State<WalletCard> {
  bool _isVisible = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [Color(0xFF1B8A34), Color(0xFF1E88E5)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4.0),
            child: Icon(
              Icons.account_balance_wallet_outlined,
              color: Colors.white,
              size: 36,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'profile_current_balance'.tr(),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                const SizedBox(height: 4),
                _buildAmount(context),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _isVisible = !_isVisible),
            child: Icon(
              _isVisible ? Icons.visibility : Icons.visibility_off,
              color: Colors.white,
              size: 24,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmount(BuildContext context) {
    final wallet = widget.state.wallet;
    if (wallet == null) {
      if (!widget.state.loaded) {
        return const SizedBox(
          height: 24,
          width: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: Colors.white,
          ),
        );
      }
      return Text(
        allowanceErrorMessage(widget.state.errorCode),
        style: const TextStyle(color: Colors.white, fontSize: 14),
      );
    }
    // Scaled down, never cut off: a balance must always read in full.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        _isVisible
            ? formatMoney(
                wallet.balance,
                context.locale.toString(),
                currency: 'allowance.currency'.tr(),
              )
            : '***',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
