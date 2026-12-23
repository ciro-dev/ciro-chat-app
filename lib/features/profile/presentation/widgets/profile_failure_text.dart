import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/error/failures.dart';
import '../bloc/profile_cubit.dart';

/// The text for [failure]. The server's own message is never shown: it is
/// English and written for developers.
String profileFailureText(Failure failure) => _keyOf(failure).tr();

/// Like [profileFailureText], for a photo upload: there a 400 means the
/// server does not accept the file type.
String photoFailureText(Failure failure) =>
    failure is ServerFailure && failure.statusCode == 400
    ? 'profile_error_photo_type'.tr()
    : profileFailureText(failure);

String _keyOf(Failure failure) {
  if (failure is AvatarTooLargeFailure) return 'profile_error_photo_too_large';
  if (failure is! ServerFailure) return 'profile_error_generic';
  return switch (failure.statusCode) {
    413 => 'profile_error_photo_too_large',
    429 => 'profile_error_too_many',
    null when failure.code == null => 'profile_error_offline',
    _ => 'profile_error_generic',
  };
}

void showProfileMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Stands in for content that did not load.
class ProfileLoadError extends StatelessWidget {
  const ProfileLoadError({
    super.key,
    required this.failure,
    required this.onRetry,
  });

  final Failure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              profileFailureText(failure),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[700], fontSize: 14),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF4CA440),
              ),
              child: Text('profile_retry'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileLoading extends StatelessWidget {
  const ProfileLoading({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: CircularProgressIndicator(color: Color(0xFF4CA440)),
    ),
  );
}
