import 'package:fpdart/fpdart.dart';

import '../entities/fuel_enums.dart';
import '../entities/fuel_failure.dart';
import '../entities/fuel_session.dart';
import '../entities/readings.dart';

/// The fueling session. Writes are online-only (constitution III); reads go
/// network → `ciro_fuel.db` → [watchSession].
abstract interface class FuelSessionRepository {
  /// Starts a session from a tag id (tap or car QR) and the phone position.
  Future<Either<FuelFailure, StartedSession>> start({
    required String tagId,
    required double lat,
    required double lng,
  });

  Future<Either<FuelFailure, FuelSession>> sendDashboardBefore(
    String id,
    DashboardReading reading,
    EvidencePhoto evidence,
  );

  /// [carFuelType] is always the car's (FR-041).
  Future<Either<FuelFailure, FuelSession>> sendPumpReading(
    String id,
    PumpReading reading,
    FuelType carFuelType,
    EvidencePhoto evidence,
  );

  /// [tankLevelBeforeMl] is the level before fueling (API.md §9.2), the
  /// one picked at step 1. [reading] stays on the phone.
  Future<Either<FuelFailure, FuelSession>> sendDashboardAfter(
    String id,
    DashboardReading reading,
    int tankLevelBeforeMl,
    EvidencePhoto evidence,
  );

  /// Keeps the tank level picked at step 1 with the remembered session, for
  /// step 3. Local only.
  Future<void> saveTankLevelBefore(String id, int levelMl);

  Future<Either<FuelFailure, FuelSession>> complete(String id);

  /// Marks the session for the owner's review because [step] locked on a
  /// suspected photo (FR-091, R47). Online only; calling it again is safe.
  /// The session comes back with its `ownerReview` set.
  Future<Either<FuelFailure, FuelSession>> requestOwnerReview(
    String id,
    CaptureStep step,
  );

  /// Gives the open session up on this phone: the remembered session is
  /// forgotten and the result is the session marked canceled. The server has
  /// no cancel route (API.md §9): the session expires there after 30 idle
  /// minutes, and starting a new one frees an abandoned slot.
  Future<Either<FuelFailure, FuelSession>> cancel(String id);

  /// `GET :id` → cache. The Cubits follow [watchSession], not this result.
  Future<Either<FuelFailure, FuelSession>> refreshSession(String id);

  /// Reads one of my sessions as its driver. Network only: nothing is
  /// cached, and the remembered active session is left alone.
  Future<Either<FuelFailure, FuelSession>> loadSession(String id);

  /// My newest open session as a driver (`GET /payment-verification/me`), or
  /// `null`. Written to the cache.
  Future<Either<FuelFailure, StartedSession?>> restoreActive();

  /// The session remembered on this phone (FR-056), without the network.
  Future<StartedSession?> cachedActive();

  /// The cached session and its transaction, again after every cache write.
  Stream<StartedSession?> watchSession(String id);

  /// Deletes the remembered session once its result screen is done.
  Future<void> releaseSession(String id);
}
