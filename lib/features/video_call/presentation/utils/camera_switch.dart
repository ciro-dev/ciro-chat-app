import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

/// Switches [track] to the front or back camera. Returns false if it failed.
///
/// Restarts the track with new capture options rather than flipping the
/// native track in place (`Helper.switchCamera`). In-place flipping leaves
/// `currentOptions` on the front camera, so LiveKit's auto mirror keeps
/// mirroring the rear camera's preview.
Future<bool> flipCamera(LocalVideoTrack track, {required bool toFront}) async {
  final position = toFront ? CameraPosition.front : CameraPosition.back;
  try {
    if (track.currentOptions is CameraCaptureOptions) {
      // Keeps the current resolution and frame rate.
      await track.setCameraPosition(position);
    } else {
      await track.restartTrack(CameraCaptureOptions(cameraPosition: position));
    }
    return true;
  } catch (e) {
    debugPrint('[flipCamera] Failed to switch camera: $e');
    return false;
  }
}
