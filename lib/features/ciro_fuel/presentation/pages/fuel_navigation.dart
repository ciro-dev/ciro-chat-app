import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';

/// Tells the fuel home it is on top again (`RouteAware.didPopNext`), so it
/// reloads the open session after the flow above it closes. Registered on
/// the app router.
final RouteObserver<PageRoute<dynamic>> fuelRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

/// How the fuel flow moves between its pages. The fuel routes are top level,
/// so `go` keeps only the page it opens: the chat list and the fuel home under
/// it are dropped, and Back has nothing to pop. The flow replaces its own page
/// instead, so the fuel home stays under Start and under the session.
abstract final class FuelNavigation {
  /// Back to the page under this one, the fuel home normally; the fuel home
  /// itself when nothing is under it (a page opened by an old `go`).
  static void leave(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouterName.fuelHome);
    }
  }

  /// From Start into the session: the session takes Start's place, so
  /// leaving it goes back to the fuel home, not to Start.
  static void openSession(BuildContext context, String sessionId) {
    context.pushReplacement(AppRouterName.fuelSessionPath(sessionId));
  }

  /// **Start again** after a session: Start takes the session's place.
  static void startAgain(BuildContext context) {
    context.pushReplacement(AppRouterName.fuelStart);
  }
}
