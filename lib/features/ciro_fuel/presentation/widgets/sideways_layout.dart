import 'package:flutter/widgets.dart';

/// Draws [child] a quarter turn clockwise, for a phone held on its side with
/// its top to the left (R53). The app stays portrait for the system, so the
/// camera picture under it stays as the phone sees it. The child gets the
/// landscape size, and the safe area turned to match: the phone's top (the
/// notch) becomes the child's left and its bottom (the home indicator) the
/// child's right.
class SidewaysLayout extends StatelessWidget {
  const SidewaysLayout({super.key, required this.child});

  final Widget child;

  /// [insets] of the portrait screen, as the turned child sees them.
  static EdgeInsets turn(EdgeInsets insets) =>
      EdgeInsets.fromLTRB(insets.top, insets.right, insets.bottom, insets.left);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return RotatedBox(
      quarterTurns: 1,
      child: MediaQuery(
        data: mq.copyWith(
          size: mq.size.flipped,
          padding: turn(mq.padding),
          viewPadding: turn(mq.viewPadding),
          viewInsets: turn(mq.viewInsets),
          systemGestureInsets: turn(mq.systemGestureInsets),
        ),
        child: child,
      ),
    );
  }
}
