import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the share sheet of the phone with [text]. [context] is the button:
/// iPadOS shows the sheet next to it, and fails without a real place.
Future<void> shareText(BuildContext context, String text) async {
  final box = context.findRenderObject() as RenderBox?;
  await SharePlus.instance.share(
    ShareParams(
      text: text,
      sharePositionOrigin: box != null && box.hasSize
          ? box.localToGlobal(Offset.zero) & box.size
          : null,
    ),
  );
}
