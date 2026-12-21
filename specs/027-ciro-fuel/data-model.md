# Data Model: Ciro Fuel (027)

**Date**: 2026-12-06 | **Plan**: [plan.md](plan.md) | **Research**: [research.md](research.md) | **API**: [contracts/rest-api.md](contracts/rest-api.md)

Three layers of data:
1. **Backend (MongoDB)**: existing collections, plus the fields that backend tasks B-01…B-18 add (§1).
2. **Phone cache (SQLite `ciro_fuel.db` v1)**: read-only copies for offline display, plus the remembered open session (§2).
3. **Domain (Dart)**: entities, enums, rules and state machines that Cubits use (§3–§5).

Units everywhere in the app (R20):

| Quantity | Unit |
|---|---|
| Money | integer **halalas** |
| Unit price | integer **milli-SAR** (thousandths) |
| Volume | integer **milliliters** |
| Distance | whole **km** |

The backend's decimal SAR and liters are converted at the model boundary (§6).

---

## 1. Backend collections (`../ciro-app-backend-local`)

Existing fields are listed in contracts/rest-api.md. Only the **changes** are listed here.

### 1.1 `paymentverifications` (B-01, B-02, B-14)

| Field | Type | Rule | Task |
|---|---|---|---|
| `odometerBeforeKm` | Number (int) | optional, 0–1,999,999 | B-01 |
| `distanceToEmptyBeforeKm` | Number (int) | optional, 0–1,500 | B-01 |
| `dashboardQrValue` | String | optional, ≤ 256 characters, dashboard-before only | B-01 |
| `dashboardQrMatchesCar` | Boolean | set by the server: `dashboardQrValue` (prefix removed) == `car.nfcId` | B-01 |
| `ocrRawBefore` | String | optional, ≤ 4,000 characters | B-01 |
| `odometerAfterKm` | Number (int) | optional, 0–1,999,999 | B-01 |
| `distanceToEmptyAfterKm` | Number (int) | optional, 0–1,500 | B-01 |
| `ocrRawAfter` | String | optional, ≤ 4,000 characters | B-01 |
| `ocrRawPump` | String | optional, ≤ 4,000 characters | B-01 |
| `status` | adds `canceled` (terminal) | excluded from `ACTIVE_PAYMENT_VERIFICATION_STATUSES` | B-14 |

The request fields are named `odometerKm`, `distanceToEmptyKm` and `ocrRaw` (one set per call). The server stores them under the step-specific names above. Responses expose them as `readings: { before: {...}, after: {...}, pump: { ocrRaw } }` (contracts/rest-api.md §2.9).

The response also gains `fuelTransaction` (B-02). It is computed by a lookup on the unique `paymentVerification` index, not stored.

### 1.2 `cirofueltransactions` (B-12)

| Field | Type | Rule |
|---|---|---|
| `failureReason` | String enum | `insufficient_balance` \| `transfer_error`; set together with `status: failed` |

### 1.3 `cars` (B-17, B-18)

| Field | Change |
|---|---|
| `ownershipCategory` | new, enum `private \| family \| business`, default `private` (replaces `car-ownerships` for new code) |
| `plateKey` | new, unique: the plate with Arabic letters mapped to their Latin equivalents and Arabic-Indic digits to ASCII, so one plate can't be registered twice (G-23) |
| `tankCapacity` | `min: 1` (G-24) |
| `deletedAt` | new: soft delete keeps the name and plate for history (G-25) |
| `requireDashboardQr` | *(2026-12-18, B-27)* new, boolean, default `false`. Set by the main owner on create and update; returned with the car to owners and drivers (FR-044, G-39) |

---

## 2. Phone cache: `ciro_fuel.db` v1

Owned by `FuelLocalDataSource` (`@lazySingleton`). Every write emits on a broadcast `Stream<FuelTable>`, and Cubits re-read the tables they follow. `clearAll()` deletes every row, empties `FuelEvidenceCacheManager`, deletes `tmp/fuel_evidence/`, and emits each table once. It **does not close streams** (constitution V-A step 8, amendment 1.6.0).

**Nothing in this database is ever sent to the server.** Writes come only from server responses (constitution III, online-only writes).

```sql
CREATE TABLE fuel_cars (
  id TEXT PRIMARY KEY,
  relation TEXT NOT NULL,            -- 'owner' | 'driver'
  owner_id TEXT NOT NULL,
  owner_name TEXT, owner_avatar_url TEXT,      -- driver view (B-05)
  brand TEXT NOT NULL, model TEXT NOT NULL,
  license_plate TEXT NOT NULL,
  vehicle_category TEXT NOT NULL,
  fuel_type TEXT,                    -- nullable: backend may return none
  tank_capacity_ml INTEGER,          -- nullable for the same reason
  lifetime_km INTEGER NOT NULL,
  image_url TEXT,
  is_active INTEGER NOT NULL,
  has_tag INTEGER NOT NULL,          -- nfcId != null
  tag_suffix TEXT,                   -- last 4 chars of nfcId, owner rows only (FR-069)
  driver_ids TEXT NOT NULL,          -- JSON array of user ids
  ownership_category TEXT,           -- 'private'|'family'|'business'
  ownership_id TEXT,                 -- car-ownerships record (R24), null after B-17
  updated_at TEXT NOT NULL,          -- server updatedAt (ISO-8601)
  synced_at INTEGER NOT NULL         -- epoch ms when written
);
CREATE INDEX idx_fuel_cars_relation ON fuel_cars(relation);

CREATE TABLE fuel_prices (
  fuel_type TEXT PRIMARY KEY,        -- gasoline_91 … kerosene
  price_milli INTEGER NOT NULL,      -- SAR × 1000
  updated_at TEXT NOT NULL,          -- server updatedAt ("last updated", FR-084)
  synced_at INTEGER NOT NULL
);

CREATE TABLE fuel_stations (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL, address TEXT NOT NULL,
  lat REAL NOT NULL, lng REAL NOT NULL,       -- from location.coordinates [lng, lat]
  fuel_types TEXT NOT NULL,                   -- JSON array
  is_active INTEGER NOT NULL,
  synced_at INTEGER NOT NULL
);

CREATE TABLE fuel_transactions (
  id TEXT PRIMARY KEY,               -- UUID
  owner_id TEXT NOT NULL, car_id TEXT NOT NULL,
  driver_id TEXT NOT NULL, station_id TEXT NOT NULL,
  verification_id TEXT NOT NULL,
  fuel_type TEXT NOT NULL,
  amount_halalas INTEGER NOT NULL,   -- amountPaid × 100
  liters_ml INTEGER NOT NULL,        -- amountRefueled × 1000
  status TEXT NOT NULL,              -- pending|processing|completed|failed|canceled
  failure_reason TEXT,               -- B-12
  detail_json TEXT,                  -- populated detail (B-16), when fetched
  created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
  synced_at INTEGER NOT NULL
);
CREATE INDEX idx_fuel_tx_owner_created ON fuel_transactions(owner_id, created_at DESC);
CREATE UNIQUE INDEX idx_fuel_tx_verification ON fuel_transactions(verification_id);

CREATE TABLE fuel_invitations (     -- filled once B-06 exists
  id TEXT PRIMARY KEY,
  direction TEXT NOT NULL,           -- 'sent' | 'received'
  owner_id TEXT NOT NULL, driver_id TEXT NOT NULL, car_id TEXT NOT NULL,
  status TEXT NOT NULL,              -- sent|accepted|rejected
  car_json TEXT,                     -- car summary for display
  counterpart_name TEXT, counterpart_avatar_url TEXT,
  created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
  synced_at INTEGER NOT NULL
);

CREATE TABLE fuel_people (          -- display names for driver/owner ids
  id TEXT PRIMARY KEY,
  name TEXT, avatar_url TEXT,
  synced_at INTEGER NOT NULL
);

CREATE TABLE fuel_active_session (  -- at most one row (FR-056)
  id TEXT PRIMARY KEY,               -- verification id
  car_json TEXT NOT NULL,            -- car shown at start (FR-012)
  station_json TEXT NOT NULL,
  status TEXT NOT NULL,              -- last status the server returned
  server_updated_at TEXT NOT NULL,   -- for the advisory expiry countdown
  accepted_readings_json TEXT,       -- values the server ACCEPTED, for display only
  started_by_owner INTEGER NOT NULL, -- owner fueling own car (skip/entry without request)
  saved_at INTEGER NOT NULL
);

CREATE TABLE fuel_sync_meta (
  collection TEXT PRIMARY KEY,       -- 'cars','prices','stations','transactions','invitations'
  last_synced_at INTEGER NOT NULL    -- drives LastUpdatedLabel (FR-007)
);
```

**Not cached**:
- The wallet balance. It belongs to family_allowance's `parent_wallet` cache through `ParentWalletCubit` (F16).
- Locked values that haven't been sent (R16).
- Evidence image bytes. They sit only in `FuelEvidenceCacheManager`, which is cleared at logout.

**Migrations**: v1 only. Future versions use `onUpgrade` steps, as `ciro_allowance.db` does.

---

## 3. Domain (`lib/features/ciro_fuel/domain/`)

Every entity extends `Equatable`. Entities import nothing but `equatable`.

### 3.1 Enums

| Enum | Values | Wire value |
|---|---|---|
| `FuelType` | `gasoline91, gasoline95, gasoline98, diesel, kerosene` | `gasoline_91` … `kerosene` |
| `VehicleCategory` | `sedan, suv, crossover, pickupTruck, hatchback, coupe, minivan, commercialVan, truck` | `sedan`, `suv`, `crossover`, `pickup_truck`, … |
| `OwnershipCategory` | `private, family, business` | same |
| `SessionStatus` | `tagScanned, dashboardBeforeDone, pumpDone, dashboardAfterDone, accepted, rejected, expired, canceled` | `nfc-scanned`, `dashboard-before-fueling`, `pump-reading-captured`, `dashboard-after-fueling`, `accepted`, `rejected`, `expired`, `canceled` (B-14) |
| `RejectionReason` | `carFuelTypeMismatch, stationFuelTypeUnsupported, litersExceedTank, unitPriceMismatch, totalMismatch` | `car-fuel-type-mismatch`, `station-fuel-type-unsupported`, `fuel-volume-exceeds-tank-capacity`, `unit-price-mismatch`, `total-amount-mismatch` |
| `PaymentStatus` | `pending(0), processing(1), completed(2), failed(2), canceled(2)` | same; the number is the forward-only weight (§5.3) |
| `PaymentFailureReason` | `insufficientBalance, transferError, unknown` | `insufficient_balance`, `transfer_error`, absent (B-12) |
| `InvitationStatus` | `sent, accepted, rejected` | same |
| `TopUpStatus` | `initiating, pending, completed, failed` | same |
| `GaugePosition` | `empty(0/4), quarter(1/4), half(2/4), threeQuarters(3/4), full(4/4)` | not sent; turned into liters |
| `ScanField` | `odometer, dte, liters, unitPrice, total` | — |
| `ScanFieldState` | `notFound, reading, locked` | — (FR-023) |
| `PumpWarning` | `stationFuelUnsupported, litersOverTank, priceMismatch, totalMismatch` | — (FR-042) |
| `CaptureStep` | `dashboardBefore, pump, dashboardAfter` | image type: `dashboard-before`, `pump`, `dashboard-after` |
| `TagAvailability` | `enabled, disabled, unsupported` | — |

### 3.2 Cars and people

```dart
class Car extends Equatable {
  final String id;
  final String ownerId;
  final CarRelation relation;            // owner | driver
  final Person? owner;                   // driver view (B-05)
  final String brand, model, licensePlate;
  final VehicleCategory vehicleCategory;
  final FuelType? fuelType;              // null → can't fuel (spec edge case)
  final int? tankCapacityMl;             // null or 0 → can't fuel
  final int lifetimeKm;
  final String? imageUrl;                // resolved in presentation
  final bool isActive, hasTag;
  final String? tagSuffix;               // last 4 chars of nfcId, main owner only (FR-069); never the full UID
  final List<String> driverIds;
  final OwnershipCategory? ownershipCategory;
  final String? ownershipRecordId;       // R24, until B-17
  final DateTime updatedAt;
  bool get canBeFueled => isActive && hasTag && fuelType != null && (tankCapacityMl ?? 0) > 0;
}

class CarDraft extends Equatable {       // add / edit form (FR-061)
  final String brand, model, plateInput; // plateInput as typed
  final VehicleCategory? vehicleCategory;
  final FuelType? fuelType;
  final String tankCapacityInput, lifetimeKmInput;
  final String? tagId;                   // scanned tag UID (FR-069), uppercase hex; null = no tag
  final OwnershipCategory ownershipCategory;
  // localPhotoPath / uploadedPhotoUrl removed (A-4): the server sets the image.
}

class Person extends Equatable { final String id; final String? name; final String? avatarUrl; }
```

### 3.3 Stations and prices

```dart
class Station extends Equatable {
  final String id, name, address;
  final double lat, lng;
  final Set<FuelType> fuelTypes;
  final bool isActive;
}

class FuelPrices extends Equatable {
  final Map<FuelType, int> priceMilli;   // per liter
  final DateTime updatedAt;              // "last updated" (FR-084)
  int? halalasFor(FuelType t);           // null unless whole halalas (display 2 dp)
}
```

### 3.4 Fueling session

```dart
class FuelSession extends Equatable {
  final String id;
  final String carId, driverId, stationId;
  final SessionStatus status;
  final FuelType? fuelType;
  final int? litersMl, unitPriceMilli, totalHalalas;          // as sent
  final int? publishedPriceMilli, calculatedTotalHalalas;     // after finish
  final int? tankLevelMl;
  final List<RejectionReason> rejectionReasons;
  final FuelType? carFuelTypeSnapshot;
  final int? carTankCapacityMlSnapshot;
  final String? carOwnerIdSnapshot;
  final Set<FuelType>? stationFuelTypesSnapshot;
  final SessionReadings readings;                             // B-01; empty before
  final SessionPaymentRef? payment;                           // B-02
  final bool ownerWalletCoversFullTank;                       // B-15; default true = no hint
  final Set<CaptureStep> evidenceUploaded;                    // from *_image fields being set
  final DateTime createdAt, updatedAt;
  final DateTime? completedAt;
  CaptureStep? get nextStep;                                  // §5.1
}

class DashboardReading extends Equatable { final int odometerKm; final int? dteKm; final String? qrValue; }
class PumpReading extends Equatable {
  final int litersMl;
  final int litersDecimals;      // 2 or 3: the decimals shown on the pump (FR-004); 44.72 → 2, 30.000 → 3.
                                 // Display rule (§4 "Liters display"): a read value keeps these decimals;
                                 // a server value shows 3 decimals if ml % 10 != 0, else 2.
  final int unitPriceMilli;
  final int totalHalalas;
}

class EvidencePhoto extends Equatable {   // local, until the step is accepted
  final String filePath;                  // tmp/fuel_evidence/…jpg
  final String ocrRaw;                    // ≤ 4,000 characters
  final DateTime capturedAt;
}

class SessionReadings extends Equatable {
  final DashboardReading? before, after;
  final bool beforeSkipped, afterSkipped;          // G-34
  final bool pumpEnteredByOwner;                   // G-37
  final DateTime? skippedBeforeAt, skippedAfterAt, pumpEnteredAt;
}

class SessionPaymentRef extends Equatable {
  final String transactionId;
  final PaymentStatus status;
  final PaymentFailureReason? failureReason;
  final int amountHalalas;
}

class StartedSession extends Equatable {  // POST /payment-verification result + display data
  final FuelSession session;
  final Car? car;                         // from cache or B-05; null → id-only header
  final Station? station;                 // from cache; null → fetched by id
}
```

### 3.5 Transactions

```dart
class FuelTransaction extends Equatable {
  final String id, ownerId, carId, driverId, stationId, verificationId;
  final FuelType fuelType;
  final int amountHalalas, litersMl;
  final PaymentStatus status;
  final PaymentFailureReason? failureReason;
  final DateTime createdAt, updatedAt;
  final FuelTransactionDetail? detail;    // B-16
}

class FuelTransactionDetail extends Equatable {
  final Car? car; final Person? driver; final Station? station;
  final int? unitPriceMilli;
  final SessionReadings readings;
  final bool evidenceVisible;             // B-16 owner access
}

class TransactionFilter extends Equatable {   // FR-080
  final String? carId, driverId;
  final DateTime? month;                      // first day of a calendar month, Asia/Riyadh
  final Set<PaymentStatus> statuses;
  bool get isEmpty;
}

class MonthlyTotals extends Equatable { final int spentHalalas; final int litersMl; } // completed only (FR-083)
```

### 3.6 Errors

`FuelFailure extends Failure` carries a `FuelErrorCode`. Presentation shows `fuel.errors.<code>`.

| Code | Comes from (today → after B-09) |
|---|---|
| `offline` | Dio connection error or timeout |
| `tagNotLinked` | 404 `Car not found` on start → `FUEL_CAR_NOT_FOUND` |
| `notAtStation` | 409 `No station exists within 10 meters…` → `FUEL_NO_STATION_NEARBY` (404 after B-10) |
| `stationInactive` | 409 `Station is not active` → `FUEL_STATION_INACTIVE` |
| `notDriverOfCar` | 403 `Driver is not assigned to this car` → `FUEL_NOT_CAR_DRIVER` |
| `carIncomplete` | 409 `Car fuel type is not configured` or `Car tank capacity is not configured` → `FUEL_CAR_INCOMPLETE` |
| `carBusy` | 409 `This car already has an active verification session` → `FUEL_CAR_SESSION_ACTIVE` |
| `sessionExpired` | 410 → `FUEL_SESSION_EXPIRED` |
| `stepOutOfOrder` | 409 `…step is out of order` / `…already complete` / `…changed; retry` → reload the session (R16) |
| `imageRejected` | 400 image type, size or signature → `FUEL_IMAGE_INVALID` |
| `tankLevelTooHigh` | 400 `Current tank level cannot exceed…` (can't happen with gauge math; guarded) |
| `pricesUnavailable` | 503 at finish, 500 on `GET /fuel-prices` → `FUEL_PRICES_UNAVAILABLE` |
| `plateTaken` | 500 today (F12) → 409 `FUEL_PLATE_TAKEN` (B-18) |
| `inviteExists` | 500 today on a duplicate `{owner, driver, car}` invitation → 409 `FUEL_INVITE_EXISTS` (B-08) |
| `invalidInput` | 400 validation |
| `notFound` | other 404 |
| `forbidden` | other 403 (after B-03) |
| `checkoutEmailRequired` | 400 `An email address is required…` |
| `checkoutProfileIncomplete` | 400 `A name and phone number are required…` |
| `checkoutUncertain` | 502 with `paymentId` → poll |
| `checkoutUnavailable` | 503 `EdfaPay checkout is not configured`, or 502 without `paymentId` |
| `unknown` | anything else |

### 3.7 Invitations and top-up

```dart
class DriverInvitation extends Equatable {
  final String id; final InvitationDirection direction;   // sent | received
  final Person owner, driver; final Car car;              // populated by B-06
  final InvitationStatus status; final DateTime createdAt, updatedAt;
}

class TopUpCheckout extends Equatable {
  final String paymentId, orderId; final int amountHalalas;
  final TopUpStatus status; final Uri? redirectUrl;
}
```

### 3.8 Smart camera types (domain/services, data/ocr)

```dart
// domain/services
class GuideBox extends Equatable { final double left, top, width, height; } // fractions of the preview (0–1)

class ScanProgress<R> extends Equatable {
  final Map<ScanField, ScanFieldState> fields;  // FR-023
  final R? locked;                              // non-null once locked
  final EvidencePhoto? evidence;                // with locked
}

abstract interface class DashboardReader { Stream<ScanProgress<DashboardReading>> start(GuideBox box, {required bool readQr}); Future<void> stop(); }
abstract interface class PumpReader      { Stream<ScanProgress<PumpReading>> start(GuideBox box); Future<void> stop(); }
abstract interface class CarTagReader    { Future<TagAvailability> availability(); Future<String?> readTagId(); Future<void> stop(); }
abstract interface class CurrentPositionReader { Future<PositionResult> read(); }
abstract interface class QrImageReader   { Future<String?> readQr(String imagePath); }

// data/ocr (pure Dart; never exported to presentation)
class OcrSnapshot { final List<OcrLine> lines; }
class OcrLine { final String text; final IntRect box; final List<OcrElement> elements; }
class DashboardCandidate { final int odometerKm; final int? dteKm; }
class PumpCandidate { final int litersMl, litersDecimals, unitPriceMilli, totalHalalas; }   // the stabilizer compares litersMl; litersDecimals comes from the locked frame
```

---

## 4. Rules (`domain/rules/`, pure Dart)

| Rule | Function | Behavior |
|---|---|---|
| Plate (FR-062) | `PlateRules.validate(String input)` → `PlateResult { normalized, script }` or an error | Remove whitespace; upper-case Latin. Latin: `^[ABDEGHJKLNRSTUVXZ]{3}[0-9]{1,4}$`. Arabic: `^[أابحدرسصطعقكلمنهوىي]{3}[0-9٠-٩]{1,4}$`. Mixed scripts are rejected. This matches the backend regex (`KSA_PLATE`). |
| Tank capacity (FR-061) | `parseLiters(String)` → ml | Greater than 0 and at most 300 L. Up to 3 decimals. Arabic-Indic digits accepted. |
| Total km (FR-061) | `parseKm(String)` | Whole number, 0–1,999,999. |
| Liters display (FR-004) | `LitersDisplay.format(int ml, {int? decimals})` in `liters_display.dart` | A value read from the pump keeps its own decimals (`PumpReading.litersDecimals`): `44.72` stays `44.72`, `30.000` stays `30.000`. A value from the server (no decimals known) shows 3 decimals when `ml % 10 != 0`, otherwise 2. Never rounded. |
| Pump checks (FR-042, FR-043) | `PumpChecks.warnings(PumpReading r, {required FuelType carFuel, required int tankCapacityMl, Station? station, FuelPrices? prices})` → `Set<PumpWarning>` | `stationFuelUnsupported`: `station != null && !station.fuelTypes.contains(carFuel)`. `litersOverTank`: `r.litersMl > tankCapacityMl`. `priceMismatch`: `prices != null && r.unitPriceMilli != prices.priceMilli[carFuel]`. `totalMismatch`: `r.totalHalalas != totalHalalas(r.litersMl, prices?.priceMilli[carFuel] ?? r.unitPriceMilli)`, where `totalHalalas(ml, milli) = (ml * milli + 5000) ~/ 10000`, the backend formula, so the warning predicts the backend's rejection. A missing station or price list skips that check. |
| Whole halalas (FR-043) | `isWholeHalalas(int milli)` | `milli % 10 == 0`. Applied in the parser (never a candidate) and before sending. |
| Tank level (FR-045) | `GaugePosition.levelMl(int capacityMl)` | `(capacityMl * num / 4).round()`; empty is 0, full is the capacity. |
| Odometer drop (FR-046) | `OdometerCheck.looksMisread(before, after)` | True when both exist and `after < before`. Skipped when either step was skipped (FR-034). |
| Low balance, own car (FR-016 MAY) | `coversFullTank(balanceHalalas, capacityMl, priceMilli)` | `balance >= totalHalalas(capacityMl, priceMilli)` |
| Payment order (constitution II) | `PaymentStatus.canReplace(old, new)` | `new.weight > old.weight`, or `old == new` (no-op) |

---

## 5. State machines

### 5.1 Fueling session (server-driven)

```
tag tap / QR ──POST──▶ nfc-scanned ──dashboard-before──▶ dashboard-before-fueling
   ──pump-reading──▶ pump-reading-captured ──dashboard-after──▶ dashboard-after-fueling
   ──complete──▶ accepted | rejected

any open status ──(30 min without a step)──▶ expired (server: lazily, on the next call → 410)
any open status ──cancel (B-14)──▶ canceled
accepted ──(background job)──▶ transaction pending → processing → completed | failed | canceled
```

`nextStep` (app):

| Status | App shows |
|---|---|
| `tagScanned` | Dashboard-before camera |
| `dashboardBeforeDone` | "Fuel to ask for" (FR-037) → pump camera |
| `pumpDone` | Dashboard-after camera + gauge |
| `dashboardAfterDone` | Finish (auto on entry; **Finish** button on failure, FR-047) |
| `accepted` | Result + payment polling |
| `rejected` | Result with reasons (FR-053) + **Start again** |
| `expired`, `canceled`, HTTP 410 | Expired message (FR-054); clears `fuel_active_session` |

Skip and pump-entry waiting states (G-34/G-37) are added when their contract exists (R28).

### 5.2 Capture screen (`DashboardCaptureCubit`, `PumpCaptureCubit`)

```
initializing ──camera denied──▶ permissionDenied(permanently?)
initializing ──open ok──▶ scanning
scanning ──3 equal frames──▶ locked(values, evidence, warnings)      [haptic once]
scanning ──10 s without a lock──▶ readFailed(attempts+1, canAskOwner = attempts ≥ 3 && backend supports it)
readFailed ──Rescan──▶ scanning
locked ──Rescan──▶ scanning                      (evidence deleted)
locked ──Continue──▶ locked(submit: sending)
   ──200──▶ (session moves to the next step; Cubit closes)
   ──offline──▶ locked(submit: failed(offline))  (values and photo kept, FR-006)
   ──409 out of order──▶ reload the session → step the server shows
   ──410──▶ expired
any ──camera or ML Kit failure──▶ error(code) ──Retry──▶ initializing
```

For dashboard-after, `locked` also needs a `GaugePosition` before **Continue** is enabled. Continue sends dashboard-after and then `complete` in the same action (FR-047).

### 5.3 Payment status (forward only)

`pending(0) → processing(1) → completed | failed | canceled (2, terminal)`. A poll result with a lower weight is ignored. Polling stops at weight 2 (R21).

### 5.4 Invitation

`sent → accepted | rejected` (both terminal). After B-08, an owner may send a new invitation after a rejection.

### 5.5 Top-up

```
amount ──Pay──▶ creating(idempotencyKey)
   ──200 redirectUrl──▶ paying(webview)
   ──400 email──▶ needsEmail ──email──▶ creating(same key)
   ──502 paymentId──▶ confirming
paying ──return URL or close──▶ confirming (poll GET /ciro-fuel-payment/:id)
confirming ──completed──▶ done (refresh /wallet/me) | ──failed──▶ failed | ──3 min pending──▶ stillPending
```

---

## 6. JSON → model mapping (selected)

| Backend field | Model field | Conversion |
|---|---|---|
| any response | — | Unwrap `data` from `{ success, message, data }`. Read nested maps with `Map<String, dynamic>.from(x as Map)`. |
| `unitPrice`, `authoritativeUnitPrice`, prices `gasoline_91`… | `*Milli` | `(v * 1000).round()` |
| `totalAmount`, `calculatedTotalAmount`, `amountPaid` | `*Halalas` | `(v * 100).round()` |
| `liters`, `amountRefueled`, `currentTankLevelLiters`, `tankCapacity`, `carTankCapacitySnapshot` | `*Ml` | `(v * 1000).round()` |
| `location.coordinates` | `lng, lat` | `[lng, lat]` order |
| `nfcId` | `hasTag`, `tagSuffix` | `nfcId != null && nfcId.isNotEmpty`; the suffix is its last 4 characters. The full UID is never stored or shown (FR-069). |
| `CarDraft.tagId` | `nfcId` on `POST /cars`, `PUT /cars/:id` | Sent only when set; unpair is `DELETE /cars/:id/tag` (B-26). |
| `carDashboardImageBefore`, `pumper_image`, `carDashboardImageAfter` | `evidenceUploaded` | presence only; images are fetched by route (R19) |
| `createdAt`, `updatedAt`, `completedAt` | `DateTime` | `DateTime.parse(...).toLocal()` for display; compare in UTC |
| unknown enum value | — | Map to `null` (or `unknown`) and log with `debugPrint`; never throw |

## 7. Prototype UI additions (2026-12-17)

Spec: [Prototype UI](spec.md#prototype-ui-2026-12-17). Decisions: research R37–R44. No server change and no new Mongo field.

### 7.1 Domain (plain Dart)

| Type | File | Fields | Rules |
|---|---|---|---|
| `MarkedValue` (enum) | `domain/entities/fuel_enums.dart` | `odometer, dte, liters, unitPrice, total, ciroCode` | The values a detection label can name (PU-032). Not a lock field: `ScanField` is unchanged. |
| `ValueMark` | `domain/entities/value_mark.dart` | `MarkedValue value`, `double left, top, width, height` | Fractions of the evidence photo, each in 0–1, `left + width ≤ 1`, `top + height ≤ 1`; invalid boxes are dropped, not clamped (R39). |
| `QrRead` | `domain/services/qr_image_reader.dart` | `String value`, `ValueMark? box` | `QrImageReader.readQr` returns `QrRead?` (was `String?`). |
| `FuelEstimate` | `domain/entities/fuel_estimate.dart` | `int expectedMl`, `int amountHalalas` | Built only by `fuelEstimate(...)`. |
| `fuelEstimate(capacityMl, levelBeforeMl, priceMilli)` | `domain/rules/fuel_estimate.dart` | → `FuelEstimate?` | `null` when any input is `null` or `capacityMl − levelBeforeMl ≤ 0`; amount = `totalHalalasFor(expectedMl, priceMilli)` (R41). |
| `ciroCodeMatches(codeOnPhoto, startId)` | `domain/rules/car_qr_payload.dart` | → `bool?` | Both normalized with `parseCarQrPayload`; `null` when either is missing (R38). |
| `DashboardReading` | `domain/entities/readings.dart` | + `bool? ciroCodeMatches`, + `List<ValueMark> marks` | `marks` is for the review only and isn't saved; `ciroCodeMatches` is saved with the accepted reading (7.3). |
| `PumpReading` | same | + `List<ValueMark> marks` | Review only. |
| `ScanProgress` | `domain/entities/scan_progress.dart` | + `List<ValueMark> marks` | Filled once, when the stabilizer locks (R39). |
| `StartedSession` | `domain/entities/fuel_session.dart` | + `String? startId` | The normalized tag UID or start QR. **Memory only**: never written to SQLite, never shown (G-38). `null` after a restart. |

### 7.2 Presentation states

| State | Change |
|---|---|
| `CaptureScanning` | + `bool zoomed` (PU-024, R37) |
| `CaptureLocked<R>` | the reading carries `marks`; dashboard-before: `reading.ciroCodeMatches` from `ciroCodeMatches(reading.qrValue, started.startId)` |
| `FuelToAskReady` | + `FuelEstimate? estimate` (PU-041); `FuelToAskCubit.load(fuel, {int? capacityMl, int? levelBeforeMl})` |
| `StartReady` | + `Car? assignedCar`: the one active car with a tag the user owns or drives, else `null` (PU-013, R42) |
| `FuelHomeState` | unchanged; `balanceVisible` now masks the balance and both month figures (PU-092) |
| Step 4 recap | no new state. `StepFourReview` is built from the dashboard-after `CaptureLocked` plus `FuelSessionState` (session pump values, `readings.before`, `started.tankLevelBeforeMl`, `started.station`). Tab index and page controller are view state inside the widget. |

### 7.3 SQLite `ciro_fuel.db` schema 5

| Table | Change | Upgrade 4 → 5 |
|---|---|---|
| `fuel_active_session` | + `before_reading_json TEXT`: `{ odometerKm, dteKm?, qrRead: bool, ciroCodeMatches: bool? }` of the step 1 reading the server accepted | `ALTER TABLE fuel_active_session ADD COLUMN before_reading_json TEXT` |

Written by `FuelSessionRepository` only after the dashboard-before step returns 200; never read by a write path; removed with the row; emptied by `clearAll()` (V-A step 8). `FuelSessionModel.fromActiveRow` merges it into `session.readings.before` when the server response has none (R40).

### 7.4 Receipt card visibility (PU-081, R44)

| Session / payment | Pill | `ReceiptBankCard` | "Paid to the station" |
|---|---|---|---|
| accepted · pending / processing | live status | shown, amount = `payment.amountHalalas` (else `totalHalalas`) | — |
| accepted · completed | "Paid automatically ✓" | shown | shown |
| accepted · failed | failed | hidden | — |
| manual review pending | waiting for the owner | hidden | — |
| rejected / expired | rejected / expired | hidden | — |

## 8. Photo check, gauge reading and Ciro code (2026-12-18)

Spec: Session 2026-12-18 (FR-044, FR-048, FR-049, FR-090 to FR-095). Research: R47–R50. Backend: B-27 (§1.3), manual review as in API.md §9.3.

### 8.1 Domain (plain Dart)

| Type | File | Fields | Rules |
|---|---|---|---|
| `ScanField.fuelGauge` | `domain/entities/fuel_enums.dart` | new enum value | Optional, with the D.T.E. rule (R9, R48). Step 1 only. |
| `MarkedValue.fuelGauge` | same | new enum value | The needle's box on the photo (R39). |
| `CiroCodeState` (enum) | same | `notRequired, searching, missing, wrongCar, matched, readUnverified` | Chip and review state (FR-044, R49). |
| `GaugeLevel` | `domain/entities/readings.dart` | `int eighths` (0–8) | `levelMl(capacityMl) = (capacityMl * eighths / 8).round()`. Read levels are rounded down when built (R48). |
| `DashboardReading` | same | + `GaugeLevel? gauge`, + `bool photoSuspected` | `gauge` only on step 1. |
| `PumpReading` | same | + `bool photoSuspected` | |
| `Car` | `domain/entities/car.dart` | + `bool requireCiroCode` | `false` when the server doesn't send it (older server). Shown and changed by the main owner only. |
| `CarDraft` | `domain/entities/car_draft.dart` | + `bool requireCiroCode` | Sent on create and update (B-27). |
| `OwnerReview` | `domain/entities/owner_review.dart` | `DateTime requestedAt`, `String? reason`, `DateTime? expiresAt`, `DateTime? decidedAt`, `int? approvedLitersMl`, `String? note` | From the session's `manualReview`. `isWaiting` = `decidedAt == null` and the session status is `manualReviewPending`. |
| `FuelSession` | `domain/entities/fuel_session.dart` | + `OwnerReview? ownerReview` | `null` outside manual mode. |
| `ReviewReason` | `domain/rules/review_reason.dart` | `encode(CaptureStep)` → `ciro:photo-suspected:<step>`; `decode(String?)` → `CaptureStep?` | Unknown reasons decode to `null` and show neutral words (FR-008). |
| `OdometerCheck.belowRegistered` | `domain/rules/odometer_check.dart` | `(DashboardReading?, int? lifetimeKm)` → `bool` | True when both exist and `odometerKm < lifetimeKm` (FR-049). |

### 8.2 Data (`data/ocr/`, `data/models/`)

| Type | Fields | Notes |
|---|---|---|
| `PhotoCheckResult` | `bool suspected`, `double gridShare`, `double bandRatio`, `int usablePatches` | From `PhotoCheck.inspect` on the raw lock frame (R47). |
| `GaugeCandidate` | `int eighths`, `IntRect needleBox` | From `GaugeReader.read` per step 1 frame (R48). Equality on `eighths` only. |
| `DashboardCandidate` | + `GaugeCandidate? gauge` | The stabilizer compares `odometerKm`, `dteKm` and `gauge.eighths`. |
| `PipelineUpdate` | + `bool photoSuspected` | Set on lock. |
| `CarModel` | reads `requireDashboardQr` | Missing → `false`. |
| `FuelSessionModel` | reads `manualReview` | Into `OwnerReview`. |

### 8.3 Presentation states

| State | Change |
|---|---|
| `CaptureScanning` | + `int suspectedAttempt` (0, or 1–3 after that many suspected photos on this step). The message shows over the camera while it reads again (FR-090). *(2026-12-19: replaces the planned `CaptureSuspected` state, so the field chips keep updating under the message.)* |
| `CaptureLocked<R>` | the reading carries `photoSuspected`; + `ReviewMark review` (`none`, `pending` until the session is marked on Continue, `marked`) (FR-091, FR-092) |
| `CaptureScanning` | + `CiroCodeState ciroCode` on step 1 (R49) |
| `FuelResultState` | `manualReviewPending` shows the time left from `ownerReview.expiresAt` (FR-093) |
| `OwnerReviewsState` | new: list of waiting reviews for the owner side of Fuel home |
| `OwnerReviewState` | new: session, photos, reason, time left, `litersInput`, `submit` status; `expired` and `decided` end states (FR-094) |
| `CarFormState` / `CarDetailState` | + `requireCiroCode`, + `bool ciroCodeSettingAvailable` (hidden until the server sends the field) |

### 8.4 SQLite `ciro_fuel.db` schema 6

| Table | Change | Upgrade 5 → 6 |
|---|---|---|
| `fuel_cars` | + `require_ciro_code INTEGER NOT NULL DEFAULT 0` | `ALTER TABLE fuel_cars ADD COLUMN require_ciro_code INTEGER NOT NULL DEFAULT 0` |
| `fuel_active_session` | `before_reading_json` gains `gaugeEighths?` and `photoSuspected` | none (JSON) |

`clearAll()` already empties both tables at V-A step 8. The suspected-photo count isn't stored (R47).
