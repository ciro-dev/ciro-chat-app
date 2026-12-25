import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/helpers/responsive.dart';
import '../../../chat/presentation/bloc/chat_cubit.dart';
import '../../../profile/presentation/bloc/profile_cubit.dart';
import '../../../../core/utils/phone_number.dart';
import '../widgets/call_actions.dart';

class DialpadScreen extends StatefulWidget {
  const DialpadScreen({super.key});

  @override
  State<DialpadScreen> createState() => _DialpadScreenState();
}

class _DialpadScreenState extends State<DialpadScreen> {
  String _number = '';
  // A 15-digit number after "00" or "+".
  static const int _maxDigits = 17;

  void _onKeyPress(String key) {
    if (_number.length < _maxDigits) {
      setState(() => _number += key);
    }
  }

  void _onBackspace() {
    if (_number.isNotEmpty) {
      setState(() => _number = _number.substring(0, _number.length - 1));
    }
  }

  Future<void> _call() async {
    final myPhone =
        context.read<ProfileCubit>().state.profile?.phoneNumber ?? '';
    final phone = internationalNumber(
      _number,
      countryCode: countryCodeOf(myPhone),
    );
    if (phone == null) {
      showCallMessage(context, 'calls_invalid_number');
      return;
    }
    if (phone == myPhone) {
      showCallMessage(context, 'calls_own_number');
      return;
    }
    final name = await context.read<ChatCubit>().getLocalContactName(phone);
    if (!mounted) return;
    callNumber(
      context,
      phone: phone,
      name: name.isEmpty ? phone : name,
      isVideo: false,
    );
  }

  Widget _buildDialButton(String digit) {
    return GestureDetector(
      onTap: () => _onKeyPress(digit),
      // As on a phone's own dialpad: hold 0 for the "+" of a country code.
      onLongPress: digit == '0' && _number.isEmpty
          ? () => _onKeyPress('+')
          : null,
      child: Container(
        decoration: const BoxDecoration(
          color: Color.fromARGB(255, 231, 231, 231),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          digit,
          style: AppTypography.headline1.copyWith(
            fontSize: 40.resSp,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF575656),
            height: 1.0,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              flex: 3,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 24.resW),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        _number,
                        // A number reads left to right in Arabic too.
                        textDirection: TextDirection.ltr,
                        style: AppTypography.headline1.copyWith(
                          fontSize: 36.resSp,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                      ),
                    ),
                    if (_number.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.backspace_outlined),
                        onPressed: _onBackspace,
                        color: Colors.grey[600],
                        iconSize: 28.resW,
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 7,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 40.resW),
                child: GridView.count(
                  crossAxisCount: 3,
                  mainAxisSpacing: 16.resH,
                  crossAxisSpacing: 24.resW,
                  childAspectRatio: 1.0,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildDialButton('1'),
                    _buildDialButton('2'),
                    _buildDialButton('3'),
                    _buildDialButton('4'),
                    _buildDialButton('5'),
                    _buildDialButton('6'),
                    _buildDialButton('7'),
                    _buildDialButton('8'),
                    _buildDialButton('9'),
                    _buildDialButton('*'),
                    _buildDialButton('0'),
                    _buildDialButton('#'),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(bottom: 32.resH),
              child: SizedBox(
                width: 72.resW,
                height: 72.resW,
                child: FloatingActionButton(
                  backgroundColor: const Color(0xFF4CAF50),
                  onPressed: _call,
                  shape: const CircleBorder(),
                  elevation: 0,
                  child: Icon(Icons.call, color: Colors.white, size: 32.resW),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
