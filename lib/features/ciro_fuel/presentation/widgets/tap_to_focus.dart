import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The tap-to-focus layer over the camera preview (R52, PU-025): a tap
/// focuses and meters there, and a ring shows where, as the phone's own
/// camera does. It sits under the header, the hints and the controls, so
/// their taps never reach it.
class TapToFocus extends StatefulWidget {
  const TapToFocus({super.key, required this.onFocus, this.picture});

  /// Called with the tapped point of the camera picture, (0, 0) at the top
  /// left to (1, 1) at the bottom right.
  final ValueChanged<Offset> onFocus;

  /// The portrait size of the camera picture drawn under this layer with
  /// `BoxFit.cover`, read at each tap. Null, or a null result, when the
  /// picture fills the layer exactly.
  final Size? Function()? picture;

  /// Where [tap] on a [view]-sized layer falls in a [picture] drawn over it
  /// with `BoxFit.cover` (cropped evenly on the long side): (0, 0) at the
  /// top left to (1, 1) at the bottom right.
  static Offset coverPoint(Offset tap, Size view, Size picture) {
    if (view.isEmpty || picture.isEmpty) return const Offset(0.5, 0.5);
    final scale = math.max(
      view.width / picture.width,
      view.height / picture.height,
    );
    final width = picture.width * scale;
    final height = picture.height * scale;
    final left = (view.width - width) / 2;
    final top = (view.height - height) / 2;
    return Offset(
      ((tap.dx - left) / width).clamp(0.0, 1.0),
      ((tap.dy - top) / height).clamp(0.0, 1.0),
    );
  }

  @override
  State<TapToFocus> createState() => _TapToFocusState();
}

class _TapToFocusState extends State<TapToFocus> {
  Offset? _ring;
  int _taps = 0;

  void _onTapUp(TapUpDetails details) {
    final size = context.size;
    if (size == null || size.isEmpty) return;
    final picture = widget.picture?.call() ?? size;
    widget.onFocus(TapToFocus.coverPoint(details.localPosition, size, picture));
    setState(() {
      _ring = details.localPosition;
      _taps++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ring = _ring;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: _onTapUp,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (ring != null)
            Positioned(
              left: ring.dx - FocusRing.side / 2,
              top: ring.dy - FocusRing.side / 2,
              // A new key per tap restarts the animation.
              child: FocusRing(key: ValueKey(_taps)),
            ),
        ],
      ),
    );
  }
}

/// The ring drawn where the preview was tapped: it settles from a little
/// larger, stays a moment, then fades. With animations turned off it only
/// shows and hides.
class FocusRing extends StatefulWidget {
  const FocusRing({super.key});

  static const double side = 72;

  /// From the tap until the ring is gone.
  static const Duration shown = Duration(milliseconds: 1600);

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: FocusRing.shown,
  )..forward();

  late final Animation<double> _scale = Tween<double>(begin: 1.35, end: 1)
      .animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(0, 0.15, curve: Curves.easeOut),
        ),
      );

  late final Animation<double> _opacity = Tween<double>(begin: 1, end: 0)
      .animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(0.75, 1, curve: Curves.easeIn),
        ),
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Opacity(
          opacity: still ? (_controller.isCompleted ? 0 : 1) : _opacity.value,
          child: Transform.scale(scale: still ? 1 : _scale.value, child: child),
        ),
        child: Container(
          width: FocusRing.side,
          height: FocusRing.side,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 6),
            ],
          ),
        ),
      ),
    );
  }
}
