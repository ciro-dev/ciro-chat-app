import 'dart:async';

import 'package:injectable/injectable.dart';

import '../../domain/entities/link_code.dart';

/// Carries realtime events that are not cache writes (for now only
/// `familyLinkClaimed`) from [AllowanceRealtimeSync] to the repositories,
/// so the repositories never depend on the sync class itself.
@lazySingleton
class AllowanceEventBus {
  final StreamController<LinkClaim> _linkClaims =
      StreamController<LinkClaim>.broadcast();

  Stream<LinkClaim> get linkClaims => _linkClaims.stream;

  void addLinkClaim(LinkClaim claim) {
    if (!_linkClaims.isClosed) _linkClaims.add(claim);
  }
}
