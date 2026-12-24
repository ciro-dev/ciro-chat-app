import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Pops that run at most once per route.
///
/// A second pop of a route that is already leaving (a double tap, or a
/// listener that fires during the exit transition) completes go_router's
/// push future twice (`Bad state: Future already completed`) or hits the
/// navigator while it is locked (`'!_debugLocked': is not true`). Once a
/// route's pop starts it is no longer current, so these checks turn the
/// second call into a no-op.
extension SafePop on BuildContext {
  /// Whether this context's route is mounted and still on top.
  bool get isRouteCurrent {
    if (!mounted) return false;
    return ModalRoute.of(this)?.isCurrent ?? true;
  }

  /// Pops this context's route only when it is still on top.
  void popIfCurrent<T extends Object?>([T? result]) {
    if (isRouteCurrent && canPop()) pop<T>(result);
  }

  /// Pops this context's route when it is on top and something is under it;
  /// otherwise goes to [fallback]. Does nothing when the route is leaving.
  void popOrGo(String fallback) {
    if (!isRouteCurrent) return;
    if (canPop()) {
      pop();
    } else {
      go(fallback);
    }
  }
}

/// For a screen that ends by itself, maybe while another page covers it: a call
/// can end during a purchase, and that purchase must stay open.
mixin LeavesOnce<T extends StatefulWidget> on State<T> {
  bool _leaving = false;
  late String _fallback;

  /// Closes this screen, once. Under another page it waits until it is back on
  /// top. Goes to [fallback] when nothing is under it.
  void leave({required String fallback}) {
    if (_leaving || !mounted) return;
    _leaving = true;
    _fallback = fallback;
    // Sheets and dialogs over this screen belong to it.
    final own = ModalRoute.of(context);
    Navigator.of(context).popUntil((r) => r == own || r is! PopupRoute);
    context.popOrGo(fallback);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // [ModalRoute.of] notifies when the page above goes away.
    if (_leaving && context.isRouteCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.popOrGo(_fallback);
      });
    }
  }
}
