import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/routing/app_router.dart';
import '../../domain/entities/user_profile.dart';
import '../bloc/profile_cubit.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_failure_text.dart';
import '../widgets/profile_header.dart';

class QrCodeScreen extends StatefulWidget {
  const QrCodeScreen({super.key});

  @override
  State<QrCodeScreen> createState() => _QrCodeScreenState();
}

class _QrCodeScreenState extends State<QrCodeScreen> {
  @override
  void initState() {
    super.initState();
    // Always, not only when nothing is loaded: the link changes when the user
    // changes their Ciro ID on another device.
    context.read<ProfileCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    final scaffoldBgColor = const Color(0xFFF5F5F7);

    return Scaffold(
      backgroundColor: scaffoldBgColor,
      appBar: AppBar(
        backgroundColor: scaffoldBgColor,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'profile_qr_code_title'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Colors.black,
            fontSize: 17,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share, size: 24),
            onPressed: () {},
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24.0,
                  vertical: 24.0,
                ),
                child: Column(
                  children: [
                    BlocBuilder<ProfileCubit, ProfileState>(
                      builder: (context, state) {
                        final profile = state.profile;
                        return profile == null
                            ? _buildPending(state)
                            : _buildCard(profile, state);
                      },
                    ),
                    const SizedBox(height: 32),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Text(
                        'profile_qr_code_desc'.tr(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey[600],
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () => context.push(AppRouterName.scanCiroId),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4CA440),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'profile_scan_btn'.tr(),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {},
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF4CA440),
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    child: Text(
                      'profile_reset_qr_btn'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Stands in for the QR code until the server sends its link.
  Widget _buildPending(ProfileState state) {
    final failure = state.loadFailure;
    return failure == null || state.loading
        ? const ProfileLoading()
        : ProfileLoadError(
            failure: failure,
            onRetry: context.read<ProfileCubit>().load,
          );
  }

  Widget _buildCard(UserProfile profile, ProfileState state) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 36),
          padding: const EdgeInsets.only(
            top: 48,
            bottom: 40,
            left: 24,
            right: 24,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                profile.chosenName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              if (profile.ciroId.isEmpty)
                _buildMissingCiroId()
              else ...[
                CiroIdLine(ciroId: profile.ciroId),
                const SizedBox(height: 32),
                if (profile.profileLink.isEmpty) ...[
                  if (state.loading || state.loadFailure != null)
                    _buildPending(state),
                ] else
                  QrImageView(
                    data: profile.profileLink,
                    version: QrVersions.auto,
                    size: 240,
                    padding: EdgeInsets.zero,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Colors.black,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Colors.black,
                    ),
                    embeddedImage: const AssetImage('assets/AppLogo.png'),
                    embeddedImageStyle: const QrEmbeddedImageStyle(
                      size: Size(48, 48),
                    ),
                  ),
              ],
            ],
          ),
        ),
        Positioned(
          top: 0,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
            ),
            child: ProfileAvatar(
              avatarUrl: profile.avatarUrl,
              name: profile.chosenName,
              radius: 32,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMissingCiroId() {
    return Column(
      children: [
        const SizedBox(height: 16),
        Text(
          'profile_qr_no_ciro_id'.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: Colors.grey[600]),
        ),
        TextButton(
          onPressed: () => context.push(AppRouterName.profileInfo),
          style: TextButton.styleFrom(foregroundColor: const Color(0xFF4CA440)),
          child: Text('profile_ciro_id_add'.tr()),
        ),
      ],
    );
  }
}
