# Research: Ciro Fuel (027)

**Date**: 2026-12-06 | **Plan**: [plan.md](plan.md) | **Spec**: [spec.md](spec.md)

This file has three parts:
- **Findings (F1–F24)**: facts checked in the code, the backend and the package registry.
- **Decisions (R1–R32)**: each with the decision, why, and what else was considered.
- **Backend problems**: which ones become backend tasks and which are app-side workarounds.

Versions were checked on pub.dev on 2026-12-06 against this repo's toolchain: Flutter 3.41.9, Dart 3.11.5.

---

## Part A: Findings

| # | Finding | Where |
|---|---|---|
| F1 | The backend is `../ciro-app-backend-local`, branch `main`, module `src/modules/ciro-fuel`. `../chat-app-backend` does not exist next to this repo. The other `chat-app-backend` (under `work/Node js/`) has no Ciro Fuel module. 026's backend work (wallet, family, allowance) also landed in `ciro-app-backend-local`. | file system, `MERGE_RESOLUTION_026.md` |
| F2 | There is no global route prefix. Every response is wrapped as `{ success: true, message, data }` by `GlobalResponseInterceptor`. Errors come back as `{ success: false, error, message, statusCode }` from `GlobalExceptionFilter`. For Nest's built-in exceptions, `error` is the generic name (`"Conflict"`, `"Not Found"`), so `ServerFailure.code` holds that name, not a specific code. | `src/main.ts`, `common/interceptors`, `common/filters` |
| F3 | Only `payment-verification`, `ciro-fuel-payment` (checkout and status) and `wallet` use `JwtAuthGuard`. Cars (including `PUT /cars/admin/:id`, which sets `nfcId`), car ownerships, owner drivers, invitations, transactions, stations and fuel prices (including `PUT /fuel-prices`) have no guard and take user ids from the body or the URL. | controllers |
| F4 | Session start errors, as the code really throws them: unknown or inactive tag → **404** `"Car not found"` (thrown inside `CarsService.findActiveByNfcId`, so the controller's own 404 text is never reached). No station within 10 m → **409** `"No station exists within 10 meters of this location"` (the `if (!station) 404` branch is unreachable). Station inactive, fuel type missing, tank capacity missing and car already in a session → **409**, told apart only by message text. Not owner or driver → **403**. | `payment-verifications.service.ts`, `stations.service.ts`, `cars.service.ts` |
| F5 | Step errors: out of order or already complete → 409; expired → **410**; a lost race → 409 `"Payment verification changed; retry"`; missing or wrong image → 400; prices unavailable at finish → 503. `GET /payment-verification/:id` matches `{ _id, driver }`, so only the session's driver can read it. | same |
| F6 | The image route is `GET /payment-verification/:id/images/:type` with `type` ∈ `dashboard-before`, **`pump`**, `dashboard-after`. It is not `pump-reading`. It streams a file with `Cache-Control: private, no-store`, but `GlobalResponseInterceptor` has no pass-through for `StreamableFile` and no test covers this route. The image probably comes back wrapped as JSON. **Check this with curl first** (quickstart §2.4). If it is broken, backend task B-04 fixes it. **Result (2026-12-06, autonomous run)**: confirmed by reading `GlobalResponseInterceptor`, which wrapped every return value (including a `StreamableFile`) in `{success, message, data}`, so the route returned JSON. Fixed by B-04 (pass-through); `test/ciro-fuel.e2e-spec.ts` now checks the route returns `image/jpeg` bytes. A live curl against the pre-fix server was not run. | controller, interceptor |
| F7 | The session expires 30 minutes after its **last step** (`updatedAt` against `CIRO_FUEL_PAYMENT_VERIFICATION_SESSION_TTL_MS`). A schema comment says "createdAt", but the code uses `updatedAt`. | `payment-verifications.service.ts` |
| F8 | `POST :id/complete` returns the session, not the fuel transaction. There is no lookup from a session to its transaction. The transaction is created with `status: pending`, and a BullMQ job charges the owner's wallet. | `ensureFuelTransaction`, `ciro-fuel-payments.service.ts` |
| F9 | **An insufficient balance never reaches the app as a 409.** `InsufficientFuelWalletBalanceException` is thrown and caught inside the background job, which marks the transaction `failed` without a reason. The app only sees `status: failed` on the transaction. | `ciro-fuel-payments.service.ts:72` |
| F10 | Money units: the fuel endpoints use decimal SAR numbers (`unitPrice`, `totalAmount`, `amountPaid`, prices). The finish check compares unit prices in thousandths and totals in halalas: `floor((ml × milliSAR + 5000) / 10000)`. Only checkout uses integer `amountHalalas`. | `money.util.ts`, DTOs |
| F11 | `GET /cars/:qrCode` is declared before `GET /cars/:id` with the same pattern, so `GET /cars/:id` is never reached. `:qrCode` looks the car up by **`nfcId`**. The schema's separate `qrCode` field is never used. | `cars.controller.ts` |
| F12 | A duplicate plate makes Mongo throw error 11000, which nothing catches. The app gets **500** `"An unexpected error occurred"` and can't tell it apart from other server errors. | `cars.service.ts`, filter |
| F13 | Accepting an invitation adds the driver to `car.drivers` and to the owner's `owner-drivers` list. `DELETE /owner-drivers/owner/:ownerId/drivers/:driverId` removes the driver only from `owner-drivers`, **not from `car.drivers`**, so the removed driver can still start sessions. `GET /driver-invitations` returns every invitation in the system, unpopulated. | `driver-invitations.repository.ts:56`, `owner-drivers.service.ts` |
| F14 | Transactions: `GET /ciro-fuel-transactions/owner/:id` has no sort, no paging and no populate. Rows carry ids only, with no unit price, names or photos. Evidence images are readable only by the session's driver. | transactions module |
| F15 | Checkout: `POST /ciro-fuel-payment/checkout` needs an `Idempotency-Key` UUID v4 header and `amountHalalas` between 1 and `ALLOWANCE_MAX_AMOUNT_HALALAS` (default 1,000,000). The user must have a name and phone, and an email unless `email` is sent. It returns `{ paymentId, orderId, amountHalalas, currency, status, redirectUrl, providerTransactionId, providerStatus }`. When EdfaPay's answer is uncertain it returns **502** with `paymentId`. The EdfaPay webhook credits the **shared Ciro wallet** with a `TOP_UP` entry. | `ciro-fuel-payment.*` |
| F16 | `GET /wallet/me` → `{ accountId, balanceHalalas, currency, frozen }`. family_allowance's `ParentWalletCubit` already loads it and caches it. | wallet controller, `allowance_remote_data_source.dart` |
| F17 | The app's existing wallet top-up (`WalletAddAmountScreen`) is a **mock**. It builds a fake success result from `WalletMockData` and calls no endpoint. `PaymentRemoteDataSource` posts raw card data to `/payment/charge`. Nothing uses it for wallet top-up. | `lib/features/payment` |
| F18 | Toolchain limits: `google_mlkit_text_recognition` / `_barcode_scanning` / `_commons` **0.17.0 and later need Flutter ≥ 3.44 and Dart ^3.12**. The newest versions that fit are **text recognition 0.16.0, barcode scanning 0.15.0 and commons 0.12.0**. `camera` 0.12.1 and later also need 3.44; the app stays on the locked `camera` 0.11.4 (CameraX 0.6.30 on Android). `app_settings` 9.x needs 3.44. `nfc_manager` 4.4.0 needs Dart ^3.11.4, which fits. `webview_flutter` 4.14.1 needs Flutter ≥ 3.38, which fits. | pub.dev API |
| F19 | ML Kit native pieces in those versions: Android uses `com.google.mlkit:text-recognition:16.0.1` (bundled model) and `barcode-scanning:17.3.0`. iOS uses `GoogleMLKit/TextRecognition ~> 9.0.0` and needs **iOS 15.5**. ML Kit pods have no arm64 simulator slice; `google_mlkit_commons` ships an opt-in Podfile helper for that. | package podspecs and `build.gradle` |
| F20 | iOS today: Podfile `platform :ios, '14.0'`, a `post_install` that forces every pod to 14.0, and the Runner targets at 13.0. The watch targets are at 16.6. | `ios/Podfile`, `project.pbxproj` |
| F21 | `mobile_scanner` 7.3.0 (locked; 7.5.0 is out) uses **Apple Vision on iOS** and the **bundled ML Kit `barcode-scanning:17.3.0` on Android** (unbundled only when a Gradle property is set). `MobileScannerController.analyzeImage(path)` doesn't require `start()` on either platform. | package source |
| F22 | The camera precedent: `ReelCaptureScreen` keeps the `CameraController` in the page's `State`, and `CaptureCubit` holds only the state machine. No feature uses `startImageStream` yet. | `lib/features/reels` |
| F23 | The sibling project `../../ciro-fuel/mobile_app` (spec 008) reads NFC tag UIDs with `nfc_manager` 4.2.1 behind an `NfcReader` interface. It reads the Android `NfcTagAndroid.id`, or on iOS the MiFare / ISO 7816 / ISO 15693 identifier, as uppercase hex. It polls ISO 14443 and 15693, deliberately not FeliCa, and its iOS `Info.plist` lists the NFC Forum Type 4 AIDs. | `lib/core/nfc/*`, `ios/Runner/*` |
| F24 | `LocationService.getCurrentLocation(context)` needs a `BuildContext`, shows English-only dialogs and reverse-geocodes, which needs the network on iOS. `ContactsService.syncContacts()` returns registered Ciro contacts as `ChatSession`s with `contactUserId`. Chat upload is `POST /chat/upload` (multipart `file`) and returns the file URL. `AuthCubit.logOut` follows V-A (it also resets the map and reels Cubits, which V-A doesn't list; that is pre-existing and out of scope). | `lib/core/services`, `lib/features/contacts`, `auth_cubit.dart` |

---

## Part B: Decisions

### R1. Where backend work goes

- **Decision**: backend tasks for this feature go to `../ciro-app-backend-local`, branch `027-ciro-fuel`, under `src/modules/ciro-fuel`. contracts/rest-api.md describes that code.
- **Rationale**: F1. The request named `../chat-app-backend`, which has no fuel module. The spec already pointed at `ciro-app-backend-local`.
- **Alternatives**: none. There is only one Ciro Fuel backend.

### R2. Feature layout inside the constitution's layers

- **Decision**: `lib/features/ciro_fuel/` with `data/`, `domain/` and `presentation/`, and these sub-folders:
  - `domain/services/`: abstract device capabilities (`DashboardReader`, `PumpReader`, `CarTagReader`, `CurrentPositionReader`, `QrImageReader`). They are interfaces only and import `equatable` at most.
  - `domain/rules/`: pure Dart business rules (pump warnings FR-042/043, tank level FR-045, plate FR-062, odometer check FR-046, payment status order).
  - `data/ocr/`: frame cropping, `InputImage` building, guide-box mapping, number normalization, parsers and the stabilizer. Everything except the ML Kit call is pure Dart.
  - `data/devices/`: the NFC, location and QR-image implementations.
- **Rationale**: the constitution's tree shows the three layers, and 026 already added sub-folders (`data/realtime`, `pages/parent`). Interfaces in `domain/` keep Cubits testable without a camera or NFC. Parsers live in `data/` because they parse one engine's output.
- **Alternatives**: putting parsers in `domain/` was rejected, because they depend on the OCR engine's text-box shape. Putting reader interfaces in `domain/repositories/` was rejected, because they aren't repositories.

### R3. Text recognition engine

- **Decision**: **`google_mlkit_text_recognition: 0.16.0`** (pinned exactly; pulls `google_mlkit_commons 0.12.0`) with `TextRecognitionScript.latin`. On Android it uses the bundled model (`text-recognition:16.0.1`), so reading works from install with no download and no network (FR-021, SC-005). On iOS it uses `GoogleMLKit/TextRecognition ~> 9.0.0`.
- **Rationale**: on-device, free and offline. The Latin model reads digits, `km`, `D.T.E.`, `ODO` and `L`. Arabic labels aren't needed, because the parsers rely on numbers, units and layout. 0.16.0 is the newest version that runs on Flutter 3.41.9 (F18). Moving to 1.0.x waits for the Flutter 3.44 upgrade, a separate task.
- **Alternatives**:
  - Apple Vision on iOS through a platform channel (iOS 13+). It would keep the iOS 14 floor, but means two engines and two sets of parser calibration. Rejected.
  - Tesseract (`flutter_tesseract_ocr`): slow per frame, poor on seven-segment digits, larger. Rejected.
  - Cloud OCR (Google Vision, Textract): needs the network and costs per reading, which breaks FR-021 and SC-005. Rejected for the phone. It may be used on the backend for audits (R29).
  - A custom seven-segment TFLite model: kept as the fallback if the Phase 1 spike shows ML Kit fails on LCD pump displays (Risk #1, R30).
- **Size**: Google's bundled Latin model adds a few MB per ABI on Android and several MB on iOS. Measure the real delta in Phase 0 (quickstart §1.5), and keep the APK split per ABI.

### R4. One barcode path for the whole app

- **Decision**: **no `google_mlkit_barcode_scanning`.** `mobile_scanner` stays the only barcode library:
  - **Starting by QR** (FR-015) uses a `MobileScanner` live view with `formats: [BarcodeFormat.qrCode]`, the same as `LinkToParentScanPage`.
  - **The dashboard QR** (FR-035, optional) is read once, after the dashboard step locks, by `MobileScannerController().analyzeImage(evidencePath, formats: [qrCode])` on the evidence JPEG. The controller is disposed right after. This needs no camera session (F21).
- **Rationale**:
  - On Android, `mobile_scanner` and `google_mlkit_barcode_scanning` 0.15.0 both pull **the same artifact** (`com.google.mlkit:barcode-scanning:17.3.0`), so there is no conflict there. Adding the second plugin, though, would bring a second engine to iOS (`GoogleMLKit/BarcodeScanning` next to Apple Vision) and more app size, for a value the spec calls optional and decision-free.
  - Reading the QR from the locked frame also ties it to the same evidence photo.
- **Alternatives**: `google_mlkit_barcode_scanning` on every live frame was rejected (second iOS engine; doubles per-frame work). Replacing `mobile_scanner` everywhere with ML Kit was rejected (rewrites 026's linking screen for no gain).
- **Kept as a fallback**: if `analyzeImage` turns out unreliable on JPEGs during the Phase 1 spike, switch to `google_mlkit_barcode_scanning: 0.15.0` on the locked frame's `InputImage`. On Android the artifact versions already match, so it is safe.

### R5. Platform minimums

- **Decision**: raise **iOS to 15.5**:
  - Podfile `platform :ios, '15.5'`;
  - the `post_install` override set to `'15.5'`;
  - the Runner targets' `IPHONEOS_DEPLOYMENT_TARGET = 15.5`.

  Enable the `google_mlkit_commons` Apple Silicon simulator helper (two Podfile lines, F19). Android `minSdk` is already `max(flutter, 24)` ≥ 21, so it needs no change.
- **Rationale**: ML Kit requires 15.5 (F19). With the pods forced to 14.0, the ML Kit binaries would be linked below their minimum.
- **Cost**: users on iOS 14.0–15.4 can no longer install updates. **Product must sign off** (Risk #2). If they don't, the alternative is Apple Vision on iOS (R3, rejected for the double calibration).
- **Simulator**: the smart camera only means something on a device. With the helper, the rest of the app still runs on arm64 simulators.

### R6. Camera configuration and frame pipeline

- **Decision**:
  - `CameraController(back, ResolutionPreset.high /* 1280×720 */, enableAudio: false, imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888)`. These are the formats ML Kit's `InputImage.fromBytes` accepts on each platform (google_mlkit_commons README).
  - Capture pages are locked to portrait while open.
  - Torch through `setFlashMode(FlashMode.torch / off)` (FR-027).
  - **Frame gate**: at most **one frame in flight**, and at least **200 ms between frame starts** (about 5 fps). Frames that arrive while busy are **dropped, never queued**.
  - **Crop before ML Kit**: the guide box is mapped into buffer coordinates (R7) and copied out of the frame. NV21: even-aligned rectangle, Y rows and then interleaved VU rows at half resolution. BGRA: rows of `4 × width`, honouring the plane's `bytesPerRow`. The result goes into `InputImage.fromBytes(crop, metadata(size: cropSize, rotation, format, bytesPerRow: cropRowBytes))`. Only text inside the box is read (FR-020). Text blocks are also filtered by box afterwards as a safety net.
  - **Frame copies**: the plugin reuses `CameraImage` buffers after the callback returns. So the crop is copied synchronously, and the **full frame** of each processed frame is copied into a ring of 3, which feeds the evidence photo (R9). That is about 1.4 MB per NV21 720p frame, about 4 MB in total.
  - **Isolate rule**: Phase 1 measures crop and copy time (debug overlay plus `Timeline`). If p90 is above **8 ms** on the reference Android phone, the crop moves to one long-lived isolate (`Isolate.spawn` with `TransferableTypedData`), never `compute()` per frame, because spawning costs more than the work. JPEG encoding always runs in `Isolate.run` (R10).
  - **Stop rules**: `stopImageStream()` on lock, on Rescan reset (then restart), when the app goes to the background (`AppLifecycleState.inactive`: the controller is disposed and rebuilt on `resumed`, as the camera plugin requires), and in the Cubit's `close()`. The ML Kit recognizer is closed in `close()`.
- **Rationale**: keeps the preview smooth (FR-029, SC-006). ML Kit runs on native background threads; the only work on the UI isolate is a bounded memory copy.
- **Alternatives**:
  - Recognize full frames and filter blocks afterwards: simpler, but 2–4× the ML Kit work and it reads text outside the box. Kept only as the filter step.
  - `ResolutionPreset.veryHigh` (1080p): sharper seven-segment digits, but about twice the copy cost. Phase 1 compares both on the sample set and picks one.
  - `takePicture()` for evidence: it gives a different frame from the one read, which breaks FR-022 and SC-004. Rejected.

### R7. Guide-box mapping

- **Decision**: a pure function `GuideBoxMapper.toBuffer(guide: Rect in preview logical px, previewSize, bufferSize, rotationDegrees, fit: cover) → IntRect` (even-aligned for NV21). Unit tests cover 0/90/180/270° and both aspect ratios. **Phase 1, step 1** logs `CameraImage.width/height` and the sensor orientation on both platforms and records the rotation each platform needs. Expected: Android buffers in sensor orientation (90°); iOS checked on device, because ML Kit ignores `rotation` on iOS (README).
- **Rationale**: the mapping is where camera OCR usually breaks. A tested pure function plus a device measurement removes the guesswork.
- **Guide box sizes** (presentation constants): dashboard 86 % width × 34 % height of the preview; pump 80 % × 46 %, taller because pump displays stack three rows.

### R8. Parsers (pure Dart, unit-tested)

**Input**: `OcrSnapshot { List<OcrLine> lines }`, where each line has text, a box in crop coordinates and its elements. It is mapped once from ML Kit's `RecognizedText`, so parsers never import ML Kit.

**Normalization** (`NumberNormalizer`):
- Arabic-Indic `٠–٩` (U+0660–0669) and Eastern Arabic-Indic `۰–۹` (U+06F0–06F9) become `0–9`.
- `٫` (U+066B) becomes `.`, and `٬` (U+066C) is removed.
- OCR confusions are fixed **only inside tokens that are at least 60 % digits or separators** once a unit suffix is removed:
  - `O o D Q` → `0`
  - `I l | i !` → `1`
  - `Z z` → `2`
  - `S s $` → `5`
  - `B` → `8`
  - `g q` → `9`

  So words such as `ODO`, `TRIP` and `DTE` are never changed.
- Separators:
  - `1,234,567` or `1 234 567` is grouping, read as an integer.
  - `45,21`, `45.21` or `45.210` is a decimal: one separator followed by 1–3 digits.
  - With mixed separators, the last one is the decimal point when it is followed by 1–3 digits and the earlier ones group by 3. Anything else is not a number.
  - Integer-only fields (odometer, D.T.E.) strip every separator.

**Dashboard parser** (`DashboardTextParser` → `DashboardCandidate { odometerKm, dteKm? }`):
- Tokens next to `:`, `°`, `%`, `km/h`, `rpm`, `L/100`, `AVG`, `TRIP`, `A`/`B` trip markers, or a time pattern, are ignored.
- **Odometer**: a whole number from 0 to 1,999,999. Preferred, in order:
  1. next to `ODO`;
  2. otherwise the largest whole number with a `km` unit;
  3. otherwise the only whole number of 4 or more digits.
- **D.T.E.**: a whole number from 0 to 1,500, next to `DTE`, `D.T.E`, `RANGE`, `Rng` or `to empty`. With no label, D.T.E. is taken only when exactly two whole numbers carry `km`: the smaller becomes D.T.E. if it is ≤ 1,500.
- Miles (`mi`, `miles`) with no km gives **no candidate**. The app never converts units.

**Pump parser** (`PumpTextParser` → `PumpCandidate { litersMl, unitPriceMilli, totalHalalas }`):
1. Collect up to 6 numeric tokens with their vertical position and nearby Latin labels: `SALE|AMOUNT|TOTAL|SAR` for the total, `LIT(R)E|LITER|LTR|VOL(UME)` for liters, `PRICE|UNIT|/L|PER` for the price.
2. Build assignments:
   - from labels when every field has one;
   - otherwise from the standard stacked layout (top row total, middle liters, bottom price);
   - plus every permutation of the 3 tallest numbers.

   For tokens with no decimal point, also try putting one back: totals 2 dp, liters 2 or 3 dp, price 2 dp or 3 dp ending in 0. Seven-segment displays often lose the dot.
3. Score each assignment:
   - **consistency**: `floor((ml × milli + 5000) / 10000) == totalHalalas`, the backend's own formula (F10);
   - agreement with labels or layout;
   - plausibility (below).
4. Keep the best assignment **only if** it is consistent, or if labels or the standard layout identified every field. Otherwise the fields stay "reading" and nothing can lock.

Further rules:
- **Parsers never use the expected answer.** The published price and the tank capacity are not inputs, so a real mismatch stays visible and FR-042 can warn about it.

**Plausibility** (outside these ranges a value is not a candidate):

| Field | Range |
|---|---|
| Odometer | 0–1,999,999 km, read with at least 3 digits (R50) |
| D.T.E. | 0–1,500 km |
| Liters | 0.001–300 |
| Unit price | 0.50–9.99 SAR |
| Total | 0.01–3,000 SAR |

**FR-043**:
- A price or total that isn't a whole number of halalas is a misread and is never a candidate. `2.330` counts as 233 halalas; `2.335` is rejected.
- Liters with more than 3 decimals are rejected.

**Tests**: at least 150 recorded strings (real ML Kit output from Phase 1, plus hand-made cases for every rule above), kept as JSON fixtures under `test/features/ciro_fuel/data/ocr/fixtures/`.

### R9. Stabilizer, lock and evidence

- **Decision** (`ReadingStabilizer<C>`):
  - Each processed frame produces a candidate, or `null`. Each required field shows progress: `notFound` → `reading` (seen in the current streak) → `locked` (FR-023).
  - **Lock rule (FR-022)**: every required field holds the same normalized value in **the same 3 consecutive processed frames**. A frame with no value for a required field breaks the streak.
  - **D.T.E. is optional**. It becomes required once it was read in any of the last 3 frames. If the odometer has been stable for 6 frames (about 1.2 s) while D.T.E. still isn't, lock with `dteKm: null`. This covers the "dashboard shows no D.T.E." edge case without hanging on a flickering second value.
  - Pump fields (liters, price, total) are all required.
- **On lock**, in order:
  1. `stopImageStream()`;
  2. `HapticFeedback.lightImpact()` (R32);
  3. take the **third frame** from the ring and encode it as the evidence JPEG (R10);
  4. keep `ocrRaw`: that frame's recognized text inside the box, lines joined by `\n`, capped at 4,000 characters;
  5. on the dashboard-before step only, run `analyzeImage` for a QR on the JPEG (R4);
  6. emit `locked(values, evidence)`, shown read-only. The only action on the values is **Rescan** (FR-024), which deletes the JPEG, clears the stabilizer and restarts the stream.
- **Rationale**: matches the spec's wording exactly and keeps the evidence and `ocrRaw` from the same frame (SC-004).

### R10. Evidence photo

- **Decision**: the frame is converted to an upright RGB image with `image` 4.8.0, already a dependency (NV21 → RGB on Android, BGRA → RGB on iOS, rotated by the R7 rotation). It is scaled so the long side is at most 1,600 px and encoded as **JPEG, quality 85**, with no EXIF, inside `Isolate.run`. Expected size 150–400 KB, far below the backend's 20 MB limit. It is written to the app's temporary directory as `fuel_evidence/<verificationId>_<step>_<ts>.jpg`, sent as `MultipartFile.fromBytes(..., contentType: DioMediaType('image', 'jpeg'))`, and deleted once the step is accepted, on Rescan, or when the session ends. The backend checks JPEG magic bytes (F5), which `image` writes correctly.
- **Alternatives**:
  - PNG: 5–10× bigger. Rejected.
  - The full uncropped 1080p frame: only if R6 moves to `veryHigh`.

### R11. Capture state machine

- **Decision**: one Cubit per capture screen, `DashboardCaptureCubit(mode: before | after)` and `PumpCaptureCubit`. Their states are a `sealed` family extending `Equatable`:
  - `initializing`;
  - `scanning(progress, torchOn)`;
  - `locked(reading, evidence, warnings, submit: idle | sending | failed(code))`;
  - `readFailed(attempts, tips, canAskOwner)`;
  - `permissionDenied(permanently)`;
  - `error(code)`.

  There is **no manual-entry state**.

  Timing and counts:
  - A **10-second** timer from the start of each scan moves to `readFailed` and adds 1 to `attempts` (FR-025).
  - The count resets when the step changes (FR-026).
  - `canAskOwner` is true when `attempts >= 3` **and** the backend supports owner requests (G-34/G-37, R28). Until then, the "Can't read" screen shows tips and Rescan only.

  The dashboard-after Cubit also holds the gauge choice (R20), which starts with nothing selected (FR-045).

  `close()` stops the stream, closes the recognizer, closes the camera and deletes unsent evidence files.
- **Rationale**: the spec's state list, plus the submit sub-state the online-only rule needs (R17).

### R12. Who owns the camera

- **Decision**: a core service `ScanCamera` (`lib/core/services/scan_camera.dart`, `@lazySingleton`). It wraps one `CameraController` that exists only between `open()` and `close()`:
  - `open({format})`
  - `controller` (for `CameraPreview`)
  - `Stream<CameraImage> frames()`
  - `stopFrames()`
  - `setTorch(bool)`
  - `sensorOrientation`
  - `close()`

  The capture Cubit gets `ScanCamera` and the domain reader (`DashboardReader` / `PumpReader`) through its constructor. It calls `open()` / `close()`.

  The data-layer `DashboardReaderService` / `PumpReaderService` get the **same singleton** injected and pull frames from it. Their domain interface is `Stream<ScanProgress<R>> start(GuideBox box)` / `Future<void> stop()`. It mentions no camera type, so Cubit tests use fakes. The page builds `CameraPreview(cubit.camera.controller)`.
- **Rationale**: the user's brief puts frame handling in the data layer, behind a domain interface. A shared singleton is the only way for the preview and the reader to use one controller without the domain importing `camera`. The phone has one camera, and capture screens never overlap.
- **Alternatives**:
  - The controller in the page's `State`, as reels does (F22). That would put frame processing in the widget tree, against the brief.
  - Passing `CameraImage` through a domain interface. That would make the domain depend on `camera`, against constitution I.

### R13. NFC

- **Decision**: **`nfc_manager: 4.4.0`**, behind the domain `CarTagReader`:
  - `availability()` → `enabled | disabled | unsupported`
  - `readTagId()` → `String?`
  - `stop()`

  The implementation ports the sibling project's proven reader (F23):
  - **The tag id is the UID as uppercase hex with no separators**: `NfcTagAndroid.id` on Android; on iOS, `MiFareIos` / `Iso7816Ios` / `Iso15693Ios` `identifier`.
  - It polls `iso14443` and `iso15693`, never `iso18092` (FeliCa would need extra plist keys).
  - It calls `stopSession()` before each start; one tap gives one result.

  The iOS alert message is localized (`fuel.start.nfc_alert`).

  Platform changes:
  - **Android**: `<uses-permission android:name="android.permission.NFC"/>` and `<uses-feature android:name="android.hardware.nfc" android:required="false"/>`, so phones without NFC can still install.
  - **iOS**: in `Runner.entitlements`, `com.apple.developer.nfc.readersession.formats = [TAG]`. Turn on the "NFC Tag Reading" capability on the App ID. In `Info.plist`, add `NFCReaderUsageDescription` and `com.apple.developer.nfc.readersession.iso7816.select-identifiers` = `D2760000850101`, `D2760000850100`, `A0000006472F0001` (NFC Forum Type 4 and DESFire, as in F23). We read only the UID, so `NDEF` isn't requested. Check the entitlement at the first TestFlight upload (quickstart §1.4).
  - **NFC turned off (Android)**: "Open NFC settings" uses a small method channel in `MainActivity` (`ciro/system_settings` → `Settings.ACTION_NFC_SETTINGS`), wrapped by `SystemSettingsService` in core. `app_settings` 9.x needs Flutter 3.44 (F18). iOS has no NFC switch.
- **Contract**: contracts/nfc-qr.md. Admins must pair tags with the same UID format (backend task B-10 trims and upper-cases on both write and lookup).
- **Alternatives**:
  - Reading an NDEF record payload. Tags would need writing, and that would be a second id scheme. Rejected.
  - `flutter_nfc_kit`. No reason to differ from the sibling project. Rejected.

### R14. Starting from the car QR code; `GET /cars/:qrCode`

- **Decision**: the QR fallback (FR-015) sends the **QR's tag id as `nfcId`** to `POST /payment-verification`, with every other rule the same. The app never calls `GET /cars/:qrCode`:
  - it only returns the car's summary, so it can't start a session;
  - it is unauthenticated and gives car details to anyone holding the id;
  - it hides `GET /cars/:id` (F11).

  QR payload (contracts/nfc-qr.md): `ciro-fuel:car:<TAGID>`. A bare `<TAGID>` (8–32 hex characters) is also accepted, for stickers already printed. Anything else is rejected **in the app** as "not a Ciro Fuel car code", so a random QR code at the pump never reaches the server.

  The **dashboard QR** read during dashboard-before is **evidence only**. It is sent as `dashboardQrValue` (B-01), and the backend flags (does not reject) a value that differs from the car's tag id, for audit.
- **Rationale**: the spec's assumption ("the car QR code carries the same id as the car tag", G-35) needs no backend change to start a session. The prefix keeps stray codes out.
- **Risk**: a photographed QR can be reused. The location check and the owner-or-driver check still apply (spec G-35). Listed in plan Risks.

### R15. Location

- **Decision**: a new `CurrentPositionReader` (domain), implemented with `geolocator` 14.0.2 and `permission_handler`, with **no `BuildContext`, no dialogs and no reverse geocoding**:
  - It returns `granted(lat, lng, accuracyM) | denied | deniedForever | serviceOff | timeout`.
  - It uses `LocationAccuracy.best` with a 10 s time limit.
  - On iOS, when the user allowed only **approximate** location, it calls `Geolocator.requestTemporaryFullAccuracy(purposeKey: 'CiroFuelStation')`. This needs `NSLocationTemporaryUsageDescriptionDictionary` in `Info.plist`. Without it the station match (10 m today) can never succeed.

  The page turns each result into a localized explanation and a Settings link (spec edge cases).

  `LocationService` stays as it is for its current callers.
- **Rationale**: F24. A start screen can't depend on geocoding over the network, or on English dialogs.

### R16. Session lifecycle, resume and retries

- **Decision**:
  - `FuelSessionCubit` maps the server status to a step:

    | Server status | Step |
    |---|---|
    | `nfc-scanned` | dashboard-before |
    | `dashboard-before-fueling` | "fuel to ask for" (FR-037), then pump |
    | `pump-reading-captured` | dashboard-after |
    | `dashboard-after-fueling` | finish |
    | `accepted`, `rejected` | result |
    | `expired`, or HTTP 410 | expired |

  - **Remembering the open session** (FR-056): SQLite table `fuel_active_session` (data-model §2) stores the session id, car, station, status, `updatedAt`, and the values already **accepted by the server** (for display). When Ciro Fuel opens, an open record means `GET /payment-verification/:id`, then the step that status maps to. A `404`, `410` or a final status clears the record.
  - Values locked but **not yet sent** are never written to disk. If the app is killed they are lost and the step is rescanned, so stale evidence can never be replayed (constitution III).
  - **Lost responses**: a 409 "out of order" or "already complete", or "verification changed; retry", on a step send triggers a `GET`, and the app moves to the step the server shows (spec edge case).
  - **Finishing** is retried only through the **Finish** button. The backend treats a repeated finish on an accepted session as idempotent (F8).
  - The **expiry countdown** is `updatedAt + 30 min − now`. It is advisory only; the server decides (410).
  - **Close** (FR-057) asks for confirmation. The copy explains the 30-minute lock until B-14 adds cancel.
- **Alternatives**: a backend "my open session" lookup is B-13 (before release). Until then, resuming works only on the same phone, as the spec accepts (G-03).

### R17. Online-only writes and offline detection

- **Decision**: every write in FR-006 goes straight to the network through `FuelApi`. There is no queue, no optimistic local write, and no "done" before the server answers. A connection failure (`connectionError`, `connectionTimeout`, `SocketException`) maps to `FuelFailure.offline`, and the UI says the action needs a connection (`fuel.errors.offline`).
  - On a capture screen, the locked values and the photo stay on screen, and **Continue** stays available (spec P1 scenario 8).
  - Results reach SQLite only from server responses.
  - No pre-check with a connectivity plugin: the request result is the only truth, and the app has no connectivity listener today.
- **Rationale**: constitution III v1.5.0 explicitly covers "the dashboard scan and the pump photo as well as checkout".

### R18. Local cache, and logout order (constitution amendment)

- **Decision**: a separate SQLite file **`ciro_fuel.db` v1**, owned by `FuelLocalDataSource` (`@lazySingleton`, broadcast change stream), the same pattern as 026's `ciro_allowance.db`. It caches cars, prices, stations, transactions, invitations, people (names and avatars) and the active session (data-model §2). Reads go network → SQLite → stream → Cubit, and screens show `LastUpdatedLabel` when offline (FR-007).

  **Constitution V-A gains a step**: `FuelLocalDataSource.clearAll()` right after `AllowanceLocalDataSource.clearAll()` and before `AuthLocalDataSource.deleteTokens()`. It empties the tables and the evidence image cache (R19), deletes the `fuel_evidence/` temporary folder, and emits empty values **without closing its streams**.

  This is amendment **1.5.0 → 1.6.0 (MINOR)**. It is merged in Phase 0, before any cache code, together with `speckit-constitution.md` §1 Lifecycle step 4, the Sync Impact Report and the plan template's V line if it needs one. That is the same process as 026's amendment 1.4.0.

  Proposed text for V-A:
  ```
  7. AllowanceLocalDataSource.clearAll()    ← empties the allowance cache
  8. FuelLocalDataSource.clearAll()         ← empties the Ciro Fuel cache and evidence files
  9. AuthLocalDataSource.deleteTokens()
  ```
  Plus: "**Step 8** MUST NOT close the data source's streams, as for step 7."
- **Rationale**: the constitution requires a local Fuel cache to add its clear step to V-A by amendment first (Sync Impact Report 1.5.0). Without it, the next user on the phone would see the last owner's cars and transactions.
- **Alternatives**: tables inside `ciro_chat.db` (v19). Rejected: they would be tied to chat migrations, and the separate file follows R10 of 026.

### R19. Evidence images (Bearer header)

- **Decision**: show the images with `CachedNetworkImage` (constitution VIII-C) and a **dedicated cache manager**, `FuelEvidenceCacheManager` (`CacheManager(Config('ciroFuelEvidence', stalePeriod: 1 day, maxNrOfCacheObjects: 120, fileService: DioFileService(dioClient)))`). `DioFileService` implements `flutter_cache_manager`'s `FileService` on top of `DioClient`, so the request carries the JWT and gets the 401 refresh and retry. A static `Authorization` header would break once the token expires.

  The URL is built only from `AppConstants.apiBaseUrl` and the route (`UrlUtils.resolveMediaUrl('/payment-verification/$id/images/$type')`).

  At logout the cache is emptied (R18, step 8). Car photos are public upload URLs and use the default `CachedNetworkImage`.
- **Rationale**: VIII-A and VIII-C, plus token refresh, plus no evidence photo left on disk after logout.
- **Depends on**: F6 being fixed or confirmed (B-04), and B-16 to let owners see their drivers' photos.

### R20. Units and money

- **Decision**:
  - **Domain units are integers**: halalas for amounts, milli-SAR for unit prices (the backend compares in thousandths, F10), milliliters for liters and tank capacity, whole km for distances. Models convert at the edge with `(x * 100).round()` and `(x * 1000).round()`.
  - **Sending**: `liters` = `(ml / 1000).toStringAsFixed(3)` with trailing zeros removed. `unitPrice` and `totalAmount` = `(halalas / 100).toStringAsFixed(2)`; a unit price is sent only if it is whole halalas (FR-043). `currentTankLevelLiters` uses the same 3-decimal form. Checkout sends integer `amountHalalas`.
  - **Display**: SAR with 2 decimals through family_allowance's `Money` / `MoneyText` (presentation import, as the design inventory §5.2 decided). Liters keep the precision that was read (FR-004).
  - **Tank level** (FR-045): `GaugePosition { empty 0, quarter ¼, half ½, threeQuarters ¾, full 1 }` → `levelMl = (capacityMl × num / den).round()`. Never above capacity (SC-014).
- **Rationale**: integers avoid float drift in the FR-042 checks. They mirror the backend's formula exactly, so the warnings predict the backend's decision.

### R21. Polling the payment status

- **Decision**: a reusable `BackoffPoller`:
  - delays 2, 2, 3, 5, 8, 8… s, capped at **8 s**. The cap leaves 2 s for the request itself, so a change on the server shows within 10 s (SC-009);
  - there is no slower fallback: while the app is in the foreground, two polls are never more than 8 s apart, however long the wait;
  - stops on `completed | failed | canceled`;
  - pauses when the app is in the background and polls once straight away on `resumed`;
  - stops in `close()`.

  It is used for the session's transaction (B-02) and for the top-up status (R22). **Statuses only move forward** (constitution II, "state promotion"): `pending(0) → processing(1) → completed | failed | canceled(2)`. A lower weight is ignored, for example the backend's `returnPaymentToPending` during a retry.
- **Rationale**: no socket events exist for fuel (F8, G-12). Polling is the only option with today's endpoints. A socket event is optional later work (B-11 note).
- **Alternatives**: socket `fuelTransactionUpdated` through `ChatGateway.emitToUser`. Kept for later; polling already meets SC-009.

### R22. Top-up with EdfaPay

- **Decision**: Ciro Fuel's **Top up** opens a new flow inside `ciro_fuel` (FR-016, FR-055, FR-060):
  1. **Amount**: reuse `WalletNumpad`. Minimum 10 SAR, as the wallet's mock uses today; maximum 10,000 SAR, the backend's default cap.
  2. **Checkout**: `POST /ciro-fuel-payment/checkout`. The `Idempotency-Key` comes from `IdempotencyKeyService`, made **once per tap of Pay** and **reused on retries** of that same intent.
     - On a 400 "email required" the page asks for an email and retries with the same key.
     - On a 502 carrying `paymentId` it skips straight to step 4.
  3. **Pay**: open `redirectUrl` in a **`webview_flutter: 4.14.1`** page, only if it is `https` on `edfapay.com` or `*.edfapay.com` (the backend's own check).
     - The app bar shows the host and a lock icon.
     - A `NavigationDelegate` hands any non-`http(s)` link (bank app or `intent:` links) to `url_launcher` as an external app.
     - It closes the page when the URL starts with one of `AppConstants.fuelCheckoutReturnUrlPrefixes`, read from `.env` (`EDFAPAY_RETURN_URL_PREFIXES`) and matching the backend's `EDFAPAY_SUCCESS_URL` / `EDFAPAY_FAILURE_URL`.
     - The user can also close it at any time.
  4. **Result**: poll `GET /ciro-fuel-payment/:paymentId` (R21) until `completed` or `failed`. The webhook is the only authority, and the return URL never decides the result. Then refresh `GET /wallet/me` through `ParentWalletCubit`.
     - If the status is still pending after 3 minutes, the page says the bank hasn't confirmed yet and that the balance will update by itself.
- **Rationale**: F17. The existing top-up is a mock, and this checkout is the only real path that credits the shared wallet (F15). A webview lets the app see the return and close the page by itself, so it can always land on a clear result screen (FR-005). A system browser tab (`url_launcher` in-app browser) can't report the return on Android, and on iOS a universal link inside `SFSafariViewController` doesn't hand control back.
- **Alternatives**:
  - `url_launcher` with `LaunchMode.inAppBrowserView` (no new package; the user can see the real address bar; Apple Pay works). Second choice, if EdfaPay or security review requires a system browser. The flow stays the same and only step 3 changes, to "poll while open; the user closes the browser".
  - `flutter_inappwebview` 6.1.5: last released 2024-10. Rejected.
- **Open item**: pointing the wallet home's mock "Add amount" at this flow is out of this feature's scope, and recommended as a follow-up.

### R23. Error mapping

- **Decision**: one `FuelErrorMapper` (data layer) turns a `ServerFailure` into `FuelErrorCode` (data-model §3.6):
  - It reads the backend `error` code first, once B-09 adds stable codes.
  - Until then it reads **status plus the exact backend message**, kept as constants copied from the backend source and tested against it (contracts/rest-api.md §Errors).
  - Presentation turns each code into `fuel.errors.<code>`. Raw messages are never shown (FR-008, constitution VII).
- **Rationale**: F2 and F4. Several different failures share 409. Keeping the text matching in one file makes the switch to codes a one-file change.

### R24. Ownership category

- **Decision**: until B-17, use the existing car-ownership calls:
  - `GET /car-ownerships/owner/:ownerId` once, to map car → `{ownershipId, category}`;
  - `POST` when a car has none;
  - `PATCH /car-ownerships/:id` to change it.

  The app sends only the enum values `private | family | business`. If several records exist for one car (possible today, G-26), the most recently updated one wins, and the others are left alone.
- **Rationale**: the endpoints exist, and the workaround is safe because the app limits the values. B-17 moves the category onto the car, before release.

### R25. Car photo

- **Decision**: `image_picker` (camera or gallery, `maxWidth: 1600`, `imageQuality: 85`) → `POST /chat/upload` through `DioClient` → the returned URL is saved as `car.image`. It is shown through `UrlUtils.resolveMediaUrl` and `CachedNetworkImage` (FR-061, spec G-20).
- **Rationale**: this is the spec's clarification. No new upload endpoint is needed.

### R26. Picking a driver to invite

- **Decision**: the picker lists registered Ciro contacts from `ContactsService.syncContacts()` (`ChatSession.contactUserId`, name, avatar), the same list `ContactsScreen` shows. It hides the owner, current drivers of the car and users with a pending invitation, once B-06 makes invitations readable. It then sends `POST /driver-invitations { owner, driver, car }`.

### R27. Push notifications

- **Decision**: the backend sends `fuel.*` push types (B-11, contracts/push-notifications.md).
  - `PushNotificationService` gains `isFuelType(type)` (like `isAllowanceType`), a foreground local notification, and tap routing to `/wallet/fuel/...`.
  - No new teardown is needed, because `dispose()` already unregisters the token.
  - Until B-11 lands, owners learn about results from the home screen's recent transactions.

### R28. Owner skip and pump entry (G-34, G-37)

- **Decision**: the app side is planned, but **built only once the backend publishes its contract**:
  - the "Can't read" screen's ask-owner buttons, gated by `canAskOwner` (R11);
  - the driver's waiting screen (FR-032), which polls the session with R21 and returns to it on resume;
  - the owner's request inbox at the top of Fuel home;
  - the skip approval sheet;
  - the pump entry screen (FR-039), with the evidence frame zoomable and the FR-042 warnings on the typed numbers.

  The capture Cubits keep **no manual-entry state**. Pump entry is an owner-side Cubit (`PumpEntryCubit`) on its own screen. contracts/rest-api.md §7 lists what the app needs, marked **PROVISIONAL**.
- **Rationale**: the spec says the backend team is building these. Building screens against guessed endpoints would mean rework.

### R29. Checks on the phone can be bypassed

- **Decision**:
  - **Treat every phone-side check as UX, not security.** Anyone holding a valid JWT can call `pump-reading` with typed numbers and any image.
  - The backend keeps the locked photo, the read values and `ocrRaw` for every step (B-01), so every payment can be audited.
  - The money at risk is limited: the amount charged is `liters × the published price`, computed on the server, and liters can't exceed the tank capacity (F10).
  - Planned backend follow-up (**B-22, Later; needs product and security sign-off**): an **asynchronous re-check**. A queue job runs server-side OCR on the pump photo (Tesseract or a cloud OCR API, chosen by the backend team) and compares it with the submitted numbers. A mismatch flags the transaction for owner and ops review, and doesn't block the payment.
  - Making the check blocking is reconsidered only if fraud shows up, because it would add latency and cost per session.
  - App attestation (App Attest / Play Integrity) is a separate later hardening step.
- **Rationale**: the user's brief asks for this risk to be listed and planned. Keeping the raw text and the photo is what makes the numbers auditable at all.

### R30. Later optional phase: reading gauge bars (not built now)

*2026-12-18: the spec now reads needle fuel gauges (FR-048) with R48's method, which needs no model. This model stays the later path for bar and digital gauges.* *2026-12-20: bars with E and F are read without a model too (R54). The model stays the later path for digital gauges, bars without letters, and bars whose unlit part can't be seen.*

- **What**: a YOLO-nano class detector (YOLOv8n or YOLO11n), exported as **TFLite INT8, about 2–3 MB**. It finds the fuel gauge (needle or bar segments) and the temperature gauge in the dashboard frame and estimates the fuel fraction, which would **pre-select** the gauge position. The driver still confirms with one tap; FR-045 is unchanged, and `currentTankLevelLiters` is still computed from the chosen position. It also gives an audit signal: tank level before and after compared with the liters pumped.
- **How**: `tflite_flutter` 0.12.1 (fits Flutter 3.41) with the GPU delegate on iOS and NNAPI or GPU on Android. It runs on the same locked frame, once, not per frame. Training data: about 3–5k labeled dashboard frames, taken from consenting evidence photos once B-01 stores them.
- **Gate to start**: the Phase 3 field data shows the gauge pick is often wrong, or product wants an automatic check. Accept it only if the fraction is within ±⅛ tank in 90 % of a held-out set on the reference phones.
- **Why later**: the spec puts gauge reading out of scope (FR-030). It also needs data that only exists once the flow is in production.

### R31. Testing strategy

| Layer | Tests |
|---|---|
| Parsers, normalizer, stabilizer, mapper, rules | Plain `test`. Parsers: at least 150 fixtures. Stabilizer: scripted candidate sequences (flicker, a missing D.T.E., a value change mid-streak). Mapper: every rotation. Rules: FR-042/043/045/046/062 boundary cases. |
| Models | Parsing from `Map<dynamic, dynamic>` fixtures copied from real backend responses, plus the `{success, data}` envelope. |
| Data sources | `FuelLocalDataSource` with `sqflite_common_ffi`. `FuelApi` with a mock Dio adapter: the envelope, every error-mapper branch, offline. |
| Cubits | `bloc_test` + `mocktail` + `fake_async`: capture timers (10 s, 3 attempts), the poller, session resume, online-only submits (offline keeps `locked`). |
| Readers | `DashboardReaderService` / `PumpReaderService` with a fake `ScanCamera` and a fake recognizer that replays recorded `OcrSnapshot`s. This proves frames are dropped while busy, the stream stops on lock, and the third frame becomes evidence. |
| OCR evaluation (device) | A dev-only **Smart camera lab** page (`kDevTools`) shows live values, timings and fps, and exports `{frame.jpg, ocr.json, expected}` triples. `test/features/ciro_fuel/data/ocr/eval_test.dart` runs the parsers on the exported set and prints the lock accuracy. This is the measurement before SC-003. |
| Manual | quickstart §3–§6: airplane-mode reading (SC-005), preview smoothness on the reference phones (SC-006), NFC and QR start, resume, RTL. |

### R32. Haptic on lock

- **Decision**: `HapticFeedback.lightImpact()` once per lock, as the spec says (FR-022, P1 scenario 5: "one light haptic"). Decided after /speckit-analyze (I1). The spec is kept, and T084 uses `lightImpact()`.
- **Previously**: the plan brief asked for `mediumImpact()`. It was dropped in favor of the spec. If field tests show a light tap is too easy to miss, the change is one line in `ReadingLockFeedback`, and the spec must change with it.

### R33. Prototype UI: restyle the existing widgets, don't copy the prototype (2026-12-17)

- **Decision**: Fuel takes the prototype's look by restyling its own pages and widgets. Only these are copied from the prototype, as code:
  - its painters: the wallet card's background and icon painters, the scanner corners painter, and the bank card's EMV chip painter;
  - its sizes, colors and Arabic copy.

  Every `ValueKey` and translation key stays.
- **Why**: the prototype's files keep the camera, capture and navigation in widget `State` (constitution I, II). They also:
  - show photos with `Image.network` (VIII-C);
  - push one route per step (which breaks the step host, R16, and resume, FR-056);
  - hold sample data and Arabic-only strings.

  The /speckit-analyze run of 2026-12-17 found 5 critical conflicts if the files were copied in. The 1,121 Ciro Fuel tests find widgets by key, and keeping the keys keeps them useful.
- **Alternatives**:
  - Copy the files and wire them to the Cubits. Rejected: every file would need rewriting anyway.
  - A second "v2" set of pages behind a flag. Rejected: two UIs to test for one design.

### R34. Prototype tokens and type

- **Decision**:
  - `FuelColors` keeps its names and takes the prototype's values (table in [design/screens.md §9.1](design/screens.md)). The 50 presentation files that use it follow with no edits.
  - Radii, heights and the type scale move to `FuelRadius` and `FuelText` constants in `fuel_style.dart`, with the prototype's values.
  - The font stays **Cairo**. The prototype declares Cairo in its pubspec but never applies it (no `fontFamily` or `ThemeData`), so its screens render in the system font. 027 already bundles Cairo 400–800.
  - Error, warning and info colors keep 027's values, because the prototype draws no error states.
- **Alternatives**: rename the tokens to the prototype's literal names. Rejected: 50 files of churn and no visual gain.

### R35. Prototype assets

- **Decision**: copy into `assets/icons/fuel/` (snake_case names, one new pubspec line):
  - 21 SVGs: QR, green fuel, fuel, pin, green pin, road, drop, shield, wallet, plus, exchange, home, info, close, flash on and off, credit, car, indicator, wifi (contactless), and the side-view sedan as `car_side.svg`;
  - the bank marks `bank_icon.svg`, `blue_bank_icon.svg` and `mada.svg`, used only by the receipt's static card (PU-081);
  - two PNGs: `fuel_nozzle.png` (wallet card decoration, 16 KB) and `ciro_fuel_logo.png` (the "ciro FUEL" wordmark, 210×60).

  `flutter_svg` is already a dependency, so no package is added.
- **Excluded**:
  - `car.png`, a photo of a specific real SUV model, and the raster `Toyota Camry.png`. The SVG sedan has no badge and works as the generic car illustration (PU-005).
  - `driver.png`, a photo of a person (1.4 MB; PU-005).
- **Why**: PU-002 and PU-005. Plan line "no image assets are added" (Project Structure) is replaced by this list.

### R36. Camera chrome with automatic reading

- **Decision**: `CaptureScreen` takes the prototype's layout:
  - a dark top gradient;
  - frosted round header buttons (Close, flash);
  - the instruction pill;
  - `ScannerCornersPainter` over the guide box;
  - dark status chips (green with a check when locked);
  - a bottom row with tips (info icon), the existing `_AutoReadRing` in the shutter's place, and the zoom toggle.

  The pump screen's second pill says "Hold steady, reading automatically". The tips sheet becomes the prototype's sheet: a title, three tips per step and **Got it**. `ReadTipsSheet` is restyled and its texts reduced to the prototype's three per step.
- **Frosted glass**: the prototype blurs behind its camera buttons (`BackdropFilter`). Blur over a live preview costs raster time on mid-range Android phones. Keep the blur only if the T110 frame-time check stays within SC-006. Otherwise use the same translucent fill without blur. Both look alike over a dark gradient.

### R37. Zoom (PU-024)

- **Decision**:
  - `ScanCamera` gains `setZoom(double)`, clamped to the controller's minimum and maximum, plus `maxZoom`.
  - The capture Cubits gain `toggleZoom()`; `CaptureScanning.zoomed` drives the 1×/2× label. It's 2×, or the maximum when that is lower.
  - Zoom resets to 1× when the Cubit closes.
  - Zoom applies to both preview and image stream (CameraX use-case group on Android, `videoZoomFactor` on iOS). The guide box maps preview to frame the same way at any zoom (R7), so the OCR pipeline doesn't change.
- **Check**: quickstart §8 confirms the guide box still lines up at 2× on both platforms.

### R38. Ciro code chip (PU-021)

- **Decision**: the Ciro code is not a lock field. It is read once, on the locked frame, by `QrImageReader` (one barcode path, R4).
  - During scanning its chip stays neutral ("Ciro code"). It turns green on lock when the locked frame contains a Ciro QR code.
  - **Match (PU-032)**: API.md steps carry no dashboard QR (A-3), so the server can't check it. The phone compares instead:
    - it compares the code on the locked frame with the id that started the session, the tag UID or the start QR, both normalized as `CarQrPayload` does;
    - that id is kept **in memory only**, on `StartedSession.startId`. It's never written to SQLite and never shown, because it pays for fuel (G-38);
    - the result (`true`, `false` or unknown) is saved with the accepted step 1 reading (R40), so the recap still has it after a restart.
  - A session resumed on another phone, or with no code read, shows "Ciro code read" or nothing, never "matches".
- **Alternatives**:
  - Decode QR codes live from the image stream. Rejected: a second barcode path and more per-frame work against SC-006's budget.
  - Store a hash of the start id to survive restarts. Rejected: it needs a new `crypto` dependency, and saving the result is enough.

### R39. Detection labels on the locked photo (PU-032)

- **Decision**: each detection label is a `ValueMark` (field plus a rectangle as fractions of the evidence photo).
  - The parsers already work on element boxes in the crop's own pixels (`OcrSnapshot`, `IntRect`). The winning candidate keeps its box.
  - When the stabilizer locks, `MeterScanPipeline` maps the box to the full evidence frame using the crop rectangle and rotation it already holds, then divides by the photo size. This runs once per lock, not per frame.
  - The Ciro code label comes from the barcode corners `analyzeImage` returns. `QrImageReader.readQr` becomes `readQr → QrRead { value, box? }`.
  - A value without a box gets no label. Its value still shows in the rows.
- **Alternatives**: place labels on the guide box edge. Rejected by PU-032 ("at the place where they were read"). It stays the fallback when a box can't be mapped.

### R40. Step 4 recap: photos and values of accepted steps

- **Decision**:
  - **Pump values**: from the server session (`liters`, `unitPrice`, `totalAmount`, as `litersMl`, `unitPriceMilli`, `totalHalalas`).
  - **Step 1 values**: the odometer, D.T.E. and Ciro code result. API.md stores none of them (A-3), and `accepted_readings_json` holds the raw server response, so today they are lost once step 1 is sent. When the server accepts step 1, the repository now saves that step's locked `DashboardReading` and the Ciro code result (R38) in a new `fuel_active_session.before_reading_json` column (local schema 5).
    - It is display data for a step the server already accepted, never sent again, so constitution III's "no replay" still holds (same rule as `tank_level_before_ml`, A-1).
    - It goes with the row when the session ends, and logout empties the table (V-A step 8).
    - `FuelSessionRepository` merges it into `session.readings.before`.
  - **Tank level and station**: from `StartedSession`.
  - **Photos of accepted steps**: the existing `EvidenceImage` (authenticated `CachedNetworkImage` on `/payment-verification/:id/images/:type`, R19). API.md allows this route for the session's driver and the car owner.
  - **The after photo**: the local locked frame, not yet sent.
- **Why**: the repository deletes a step's evidence file once the server accepts it, and the server already has every accepted photo.
- **Side effect (fixes an existing gap)**: FR-046's odometer-drop warning reads `session.readings.before`, which is always empty against the API.md server. With the saved reading it works again.
- **Resumed on another phone**: no saved step 1 reading. The odometer-before row shows "—", there's no drop check, and the Ciro code row is hidden.
- **Image access check (T278, 2026-12-17)**: checked in the backend source (`ciro-app-backend-local`), not yet on a live session.
  - `GET /payment-verification/:id/images/:type` loads the session with `findByIdForParticipant`, which matches `driver` or `carOwnerIdSnapshot`, with no status filter.
  - The session's driver can read their own step images in every status. A step not yet uploaded returns 404 ("Image has not been uploaded yet").
  - No fallback is needed: T310 loads the before and pump photos with `EvidenceImage`. The live request stays in quickstart §8 step 2.

### R41. Fuel estimate (PU-041)

- **Decision**: a pure rule, `domain/rules/fuel_estimate.dart`:
  - expected ml = tank capacity − level picked before fueling, when both are known and the difference is above 0;
  - amount = `totalHalalasFor(expectedMl, publishedPriceMilli)`, the backend's own rounding (pump_checks).

  Display: liters rounded to whole liters ("about 50 L"); amount to 2 decimals ("about 116.50 SAR"). `FuelToAskCubit.load` takes the capacity and the level and returns the estimate with the price. The level comes from `StartedSession.tankLevelBeforeMl`, so a session resumed on another phone hides the estimate.

### R42. Start screen's assigned car (PU-013)

- **Decision**: `FuelStartCubit` gains `CarsRepository`. It reads the cached owned and driven cars that can be fueled (`isActive && hasTag`).
  - Exactly one such car becomes `StartReady.assignedCar`.
  - None or several show the neutral prompt.
  - It's cache only, so the screen works offline, as the rest of start does. Once a session starts, the car from `StartedSession.car` replaces it.

### R43. Home top bar and wallet card

- **Decision**:
  - **Top bar**: a white 40 px rounded Back with a soft shadow, `ciro_fuel_logo.png` at 30 px centered (it replaces `FuelLogo`'s composed logo everywhere), and an avatar ring.
  - **Avatar**: the app stores no name or photo for the signed-in user. Auth keeps only the id and phone, and the profile screens use mock data. So the ring holds a neutral person icon (PU-090) until a profile source exists.
  - **Wallet card**: `FuelWalletCard` takes the prototype's gradient, painters, nozzle image, "Top up" pill and stats row. The existing visibility flag in `FuelHomeCubit` now masks the balance and both month figures together. A masked value shows "****" plus its unit (PU-092). It starts hidden.

### R44. Receipt's static bank card (PU-081)

- **Decision**: a new `ReceiptBankCard(amountHalalas)` widget, ported from the prototype's card:
  - the blue card, EMV chip painter, contactless icon, bank mark and name as drawn (Arabic and English), mada and the network label;
  - the cardholder place shows "•••• ••••" and the number "•••• •••• •••• ••••";
  - the only value is "Amount paid": the session's amount.

  It shows for accepted sessions while the payment is pending, processing or completed. A failed payment, a rejection or an expiry shows the pill and message without the card, because nothing was charged. The rows use the prototype's labels ("Owner's card", "Authorization amount", PU-082). There is no "debited from" row.
- **Release gate**: the product team confirms that the bank name and network marks may be shown (spec, Prototype UI assumptions).

### R45. Copy

- **Decision**: the prototype's Arabic strings replace the `ar.json` values of the existing `fuel.*` keys where the meaning is the same. New keys cover new text (about 45). English is written to match. The full list is in [design/screens.md §9.4](design/screens.md). Prototype strings that break a requirement aren't used, for example the gauge "needs about 50 L" and "press the capture button".

### R46. Tests for the prototype UI

- **Decision**: keep every key, and update the text finders that change.
  - New unit tests: `fuel_estimate`, `ValueMark` mapping (crop → photo fractions at 0°/90°/270°), `toggleZoom` and its reset, `assignedCar`.
  - New widget tests: the step 4 review (tabs and carousel stay in step; Retake reaches only the after photo; Confirm calls submit), the receipt card (no digits, no name, hidden on failure), wallet masking (three values together), chips (no gauge chip), and the vehicle card's neutral prompt.
  - All in Arabic and English at 2× text.
  - Before and after screenshots of the 9 prototype screens go to `screenshots/phase-17/` for the SC-015 review.

### R47. Photo check and owner review (FR-090 to FR-095, SC-018, SC-021) *(2026-12-18)*

- **What it must catch**: the phone pointed at a laptop, phone or tablet screen that shows a dashboard or a pump. Printed pictures come later (below).
- **What it must let through**: real digital dashboards and pumps with color screens. A check that looks for "a screen" in the reading area would fail them, so the check looks around the display instead.
- **Decision (v1, no model)**: `PhotoCheck.inspect(RawFrame full, IntRect cropRect, int rotation)` → `PhotoCheckResult { bool suspected, double gridShare, double bandRatio }`. It is pure Dart in `data/ocr/photo_check.dart` and runs in `Isolate.run`, once per lock, on the **raw full frame's luma plane**. It runs before the JPEG is made: quality 85 and scaling remove the fine pattern it looks for.
  1. **Screen grid outside the display.** Take up to 8 patches of 128 × 128 luma pixels outside the guide box: the dashboard plastic, the steering wheel, the pump housing. Skip flat patches (low variance, such as a dark corner). For each usable patch:
     - remove the mean and apply a Hann window;
     - run a 2D FFT (radix-2, pure Dart);
     - find the strongest peak for periods of 2–12 px, away from the two axes.
     
     `peakRatio` = that peak divided by the median power in the same band. A screen's pixel grid, and the moiré it makes with the camera's own grid, give sharp, isolated peaks. Plastic, leather, metal and fabric don't. A patch "has a grid" when `peakRatio ≥ T1`.
  2. **Rolling-shutter bands.** Take the luma row means over the full width and detrend them. `bandRatio` = the strongest 1D FFT peak for periods of 8–200 rows, over the median. A screen dimmed by PWM and filmed at a different rate shows regular bands across the whole frame.
  3. **Verdict**: suspected when at least half of the usable patches have a grid, or when at least one has a grid and `bandRatio ≥ T2`. With fewer than 3 usable patches the verdict is "not suspected", because there is no evidence.
  - **Why outside the box**: on a real digital dashboard, only the display shows a pixel grid; the car around it doesn't. On a photo of a screen, the grid covers everything, the car's interior included. This is how FR-090 lets real screens through.
  - `T1`, `T2` and the patch layout are constants in `photo_check.dart`, set from the lab set below, not guessed.
- **Calibration and gate (SC-018)**:
  - The lab's **Export** (T107) also writes `frame_luma.png`, the raw luma plane, lossless, next to `frame.jpg`.
  - Collect at least 100 photos of screens (laptop, phone and tablet, showing dashboards and pumps, at about 20, 40 and 70 cm, with and without 2× zoom). Collect at least 200 real frames (analog and digital dashboards, LCD and color-screen pumps, day and night), on both reference phones.
  - `photo_check_eval_test.dart` replays them and prints the catch rate and the false-alarm rate.
  - **Gate**: at least 90 % caught and at most 2 % false alarms. If it fails, the check ships switched off (`AppConstants.kFuelPhotoCheck = false`) and the rest of Phase 18 still ships.
- **Flow (FR-091)**:
  - `MeterScanPipeline._onLock` runs the check after the stream stops and before the evidence is written. `PipelineUpdate.photoSuspected` carries the verdict up to `ScanProgress`.
  - The capture Cubits count suspected locks per step, in memory. Locks 1 to 3 emit `CaptureSuspected(attempt)`: the message shows over the camera, the evidence is deleted and reading restarts at once.
  - The 4th lock is a normal `CaptureLocked` with `photoSuspected: true`. Before its step is sent, `FuelSessionRepository.requestOwnerReview(sessionId, step)` calls `POST /payment-verification/:id/manual-review { "reason": "ciro:photo-suspected:<step>" }`, with `<step>` one of `dashboard-before`, `pump`, `dashboard-after`. API.md says repeating the call changes nothing, so a retry after a lost response is safe. The step is sent only after a 200, and always online (FR-006).
  - When `session.manualReview != null`, a suspected lock is accepted at once. When the user owns the car (`CarRelation.owner`), the 4th is accepted with no call.
  - A restart clears the count. That doesn't help a cheater: a suspected photo is never accepted without the review, only after 4 tries.
  - The remaining steps send their readings as usual. In manual mode the backend keeps them as hints (API.md §9.2).
- **Owner side**:
  - The home list comes from `GET /payment-verification/owner/reviews` (paged), the screen from `GET /owner/reviews/:id`, and the photos from `/payment-verification/:id/images/:type`, which the owner may read.
  - Actions: `POST /:id/manual-review/approve { liters }` and `/reject { note? }`.
  - The liters field is filled in with the session's `liters` (kept as a hint). The amount shown is `totalHalalas(litersMl, publishedPriceMilli)`, the backend's formula. A `410` shows "no longer needs an answer".
  - Pushes: `ciroFuel.manualReviewRequested` opens the review; `ciroFuel.manualReviewDecided` makes the driver's result refresh.
- **Reason code**: `ciro:photo-suspected:<step>`, which the app turns into its own words. Any other reason (another client, the backend's own) shows a neutral "Marked for the owner's review", never the raw text (FR-008).
- **Printed pictures (later)**: halftone prints show a dot pattern that signal 1 sometimes catches; photo prints don't. A **TFLite classifier** (MobileNetV3-small, INT8, about 1–2 MB, real vs. recaptured) trained on lab exports would add them, and would also back up signal 1. Not built now.
- **Alternatives**:
  - Parallax across the 3 lock frames: rejected for v1. The hand moves too little for a 5–10 cm depth difference at 50 cm to show.
  - Checking the uploaded JPEG on the server: rejected for v1. The JPEG has lost the pattern, and sending the raw frame costs data.
  - Blocking the step: rejected by the product decision of 2026-12-18.
- **Risks**:
  - Phones whose noise reduction smooths fine detail can hide the grid. The lab set must include the reference Android phone.
  - Like every phone-side check, a modified app can skip it (R29). It raises the cost of cheating and puts the fueling in front of the owner. It isn't proof.

- **As built (2026-12-19)**:
  - The spectrum is averaged over 3 × 3 bins before the peak is scored. A peak's background is the higher of its ring's median and the spectrum 3 bins in and out along its own direction, so an edge, whose spectrum is a line through the centre, doesn't count as a grid.
  - Peaks on the axes count, because a screen held square to the phone puts its grid there. Only pure row patterns (no change across the row) are left out: rolling-shutter bands, which a flickering light also makes in a real car, are the band check's job.
  - Grid periods are 2.5–24 px. Longer periods overlap the bands and the scene's own shapes.
  - First thresholds, from the synthetic set in `photo_check_test.dart`: texture scores up to about 7 and a fine screen grid 100 or more, so `T1` = 12. A coarse moiré is caught when it is about as strong as the texture around it, and missed when the texture is 3 times stronger (a known limit, tested). Rows of noise score up to about 9.5 for bands and clear bands 100 or more, so `T2` = 20. T329 replaces both with the lab set's.
  - `kFuelPhotoCheck` is off by default since 2026-12-19 (`--dart-define=FUEL_PHOTO_CHECK=true` switches it on): on the iPhone test of that day a laptop screen passed with the synthetic thresholds, and a suspected lock has nowhere to go until the owner review (T334–T337) exists. It is switched on once T329 passes the gate and the review ships.
  - The lab always runs the check, shows its numbers at each lock, and its Export writes `frame_luma.png` and `photo_check.json`, with a "Photo of a screen" label in `expected.json`.
  - About 10–40 ms per 1280 × 720 frame on a desktop test run, in an isolate.

### R48. Reading the fuel gauge (FR-048, SC-019) *(2026-12-18)*

- **Decision**: geometry from what ML Kit already reads, plus a small needle finder, with no model. `GaugeReader.read(OcrSnapshot, RawFrame crop)` → `GaugeCandidate? { int eighths, IntRect needleBox }` in `data/ocr/gauge_reader.dart`, pure Dart:
  1. **Marks**: in step 1's snapshot, find elements whose text is exactly `E` and `F`, single glyphs of similar height, on about the same row (or column, for upright gauges), 2 to 12 glyph heights apart. A `½` or `1/2` between them is used as a check. With no pair, there is no reading in this frame.
  2. **Region**: a square around the E–F midpoint, 1.6 × |EF| wide, clipped to the crop and scaled to at most 160 px.
  3. **Needle**:
     - mark needle-colored pixels: strong red or orange (hue −25° to 45°, saturation ≥ 0.45, value ≥ 0.35), or, when there are none, bright pixels (value ≥ 0.8);
     - leave out the E, F and ½ glyph boxes;
     - take the largest connected group that is long and thin (principal-axis ratio ≥ 4, length ≥ 0.35 × |EF|);
     - fit its axis by PCA.
  4. **Pivot**: where the needle's axis crosses the perpendicular bisector of E–F, since the pivot is as far from E as from F. When `½` was read, its angle must fall at 0.5 ± 0.1 of the sweep, or there is no reading.
  5. **Level**: take the angles of E, F and the needle tip (the end farther from the pivot) around the pivot. The level is (θtip − θE) / (θF − θE) along the shorter sweep from E to F, clamped to 0–1, then **rounded down to an eighth**. *(2026-12-19: half an eighth is taken off first, ⌊8 × level − ½⌋, clamped to 0–8. On that day's iPhone frame the letters sat about 7–8° wider than the ticks, and a needle at E read 1/8 even rounded strictly down. A needle on a mark therefore reads the eighth below it, ½ reads ⅜, and 8/8 needs the tip half an eighth past F.)*
  - **Where it runs**: on each processed step 1 frame, right after ML Kit, on the crop that is already in memory (its color planes are needed). It is part of the parse for step 1, so the frame gate still keeps one frame in flight. Its cost target is ≤ 6 ms a frame on the reference Android phone, measured with T110's method.
  - **Stabilizer**: a new optional field `ScanField.fuelGauge`, with the D.T.E. rule (R9). It becomes required once it is seen in any of the last 3 frames. If the odometer is stable for 6 frames while the gauge isn't, the step locks with `gauge: null`.
  - **Guide box**: step 1's box grows from 86 % × 34 % to about 86 % × 46 % so that the cluster (odometer and gauge) fits. Step 3 keeps the old size. The step 1 hint becomes "Point the camera at the odometer, the fuel gauge and the Ciro code together". *(2026-12-19: "Fill the frame with the fuel gauge, the odometer and the Ciro code", because the first text led to framing from too far (R51).)*
  - **Mark**: the needle's box becomes `ValueMark(MarkedValue.fuelGauge)` (R39).
  - **Liters**: `GaugeLevel.levelMl(capacityMl) = (capacityMl * eighths / 8).round()`, sent as `currentTankLevelLiters` like the picked level.
- **Gate (SC-019)**:
  - Label the T109 dashboards and at least 100 more step 1 frames with needle gauges: `expected.json` gets `gaugeEighths`.
  - `gauge_eval_test.dart` prints the read rate and the error.
  - **Gate**: read in at least 70 % of the frames, and at least 90 % within one eighth. Below it, `AppConstants.kFuelGaugeReading = false`: the pick stays (FR-045) and the rest ships.
- **Not covered**: bar or segment gauges *(2026-12-20: those with E and F are read by R54)*, digital percentages, gauges with a pump icon and no letters, and white needles on white faces. They fall back to the pick. R30's YOLO-nano model stays the later path for them, once accepted evidence photos give training data.
- **Alternatives**:
  - R30's model now: rejected, because there is no labeled data yet (3–5k frames).
  - Reading the gauge on step 3 too: rejected, because the backend wants the level before fueling only (A-1).

### R49. Ciro code: the owner's setting and a steadier read (FR-044, SC-020) *(2026-12-18)*

- **Setting**:
  - `Car.requireCiroCode` (bool) comes from the car field `requireDashboardQr` (B-27, G-39). When the field is missing (an older server), it is `false`.
  - The car form and the car detail show a switch to the main owner only. It is saved with create and update, online only.
- **Driver side**: the started session's car carries the flag (from the cache, `/cars/me/driving` or `/cars/:id`). The flag is cached with the car in schema 6 (data-model §8).
- **Reading when required**: today the code is read once, by `analyzeImage` on the locked JPEG (R38). When the code is required:
  - after the values lock, if the frame doesn't hold the car's code, the stream doesn't stop and the stabilizer keeps its streak;
  - each later frame that still reads the same values is tried for the code, at most one `analyzeImage` every 700 ms;
  - the step locks on the first such frame with the car's code, and that frame becomes the evidence. FR-022 still holds: it reads the same values as the 2 frames before it.
  - **Chip states**: `searching` → `missing` (after 3 s without a code: "Move closer to the Ciro code or use 2× zoom", PU-024) → `wrongCar` or `matched`.
  - **Match**: `ciroCodeMatches(code, startId)` (R38). When `startId` is `null` (a resumed session), any code is accepted and the review says "Ciro code read" (FR-044).
- **Not required**: as today (R38).
- **Server**: B-28 (G-40, later) would accept `dashboardQrValue` and `odometerKm` on dashboard-before (A-3 left them out), check the code when it is required, and compare the odometer with the car's last session. Until then the check is phone-only.

### R50. Odometer: split digits and the car's registered km (FR-049, SC-022) *(2026-12-18)*

- **Cause of "5 km"** in the 2026-12-18 test: `DashboardTextParser` rule 2 (the largest whole number with `km`) beat rule 3 (the only number of 4 or more digits). On that LCD the reading split, most likely into `0482` and `5 km` around the green symbol between them. `NumberNormalizer.mergeSpaceGroups` joins only groups of exactly 3 digits (`1 234`), so `0482 5` stayed two numbers. The exact ML Kit text is to be confirmed with that frame's `ocr.json` from the lab Export.
- **Decision**:
  1. **Join split digits**: before classifying, a digit run followed on the same row by a short digit run with a `km` unit is joined into one number when the result has 4 to 7 digits. "Same row" means the same line, or the next element with vertical overlap ≥ 50 % and a gap ≤ 1.5 × the digit width. A non-alphanumeric glyph narrower than a digit between the two runs is skipped.
  2. **Long beats short on one row**: a `km` number with fewer than 3 digits is not an odometer candidate when a number of 4 or more digits sits on the same row. It can still be a D.T.E. candidate, such as `85 km`.
  3. **Registered km** (FR-049): `OdometerCheck.belowRegistered(DashboardReading, int? lifetimeKm)` → a warning on both dashboard reviews. It doesn't feed the parser, because parsers never use the expected answer (R8).
- **Fixtures**: the 2026-12-18 frame once exported, plus hand-made cases: `0482 5 km`, `0482` + a symbol element + `5 km`, `ODO 12345 km` with a `85 km` D.T.E., and `TRIP 345.6` beside an odometer.
- **As built (2026-12-19)**:
  - A display in three parts (`0482 1 5 km`) is joined too, never past 7 digits.
  - Rule 2 became stricter after the 2026-12-19 iPhone test locked on `5 km` again, with no `0482` read at all: a number with fewer than 3 digits as read, leading zeros included, is never an odometer, on any row and with or without `ODO`. `000005 km` still reads 5; `5 km` and `ODO 0 km` give no candidate, so the camera keeps reading. Such a number can still be the D.T.E. A new car under 100 km on an unpadded display goes to the skip request after 3 tries (FR-026).
  - From the debug log of the third iPhone test (R51, 438 texts, no lock): ML Kit read the `048215 km` LCD as `482 5 km` (both the padding zero and the thin `1` missed; no reading, rightly) in about 145 texts, `482 15 km` in 39, `G482 15.` in about 17, `1482 5 km` (14825) in 11, and right (`O482 15.`, `Q482 15.n`) in about 13. `g482 15` gave 9482, the lock of the second test. Two rules followed:
    - a number of **3** or more digits joins a short one before `km` (`482 15 km` → 48215), not only 4 or more;
    - a number with a 1–3 digit number right after it on its line (spaces and at most one other glyph between), not joined, is never an odometer (`g482 15`, `1482 I5 kr`, `ODO 9482 15`). A short number after `km`, or on its own line, doesn't count.
  - Replayed through the parser, the same 438 texts give 48215 in 62 (25 before), 9482 and 1482 in none, and no wrong value twice in a row. The thin `1` that OCR misses stays missed: no rule can bring it back. Not adopted: a leading `G` read as 0 (a real 6 read as G would turn into 0).

### R51. Text too small: the move-closer hint, and the debug log *(2026-12-19)*

- **Cause**: on the second iPhone test of 2026-12-19, step 1's taller box (R48) and its hint led the driver to frame the whole dashboard from far away. Measured on the video, in camera pixels (1280 × 720): the odometer's digits were about 11 px tall, the gauge's E and F about as small, and the Ciro code about 32 px wide. The step failed twice, then locked on 9,482 instead of 48,215; the gauge and the code weren't read. ML Kit wants characters at least 16 px tall.
- **Decision**:
  - `TextSize.tooSmall(OcrSnapshot)` in `data/ocr/text_size.dart`: `true` when even the tallest line holding a digit is under 16 px in the upright crop (camera pixels: the crop is never scaled); `null` when there is no digit.
  - `TextSizeHint`: on or off only after 2 judged frames in a row agree, so it doesn't flicker; a frame with no digit leaves it as it is. It restarts with each scan.
  - `PipelineUpdate.textTooSmall` → `ScanProgress.textTooSmall` → `CaptureScanning.textTooSmall`. The pipeline emits when the field states change or the hint does (contracts/smart-camera.md §3).
  - The pill under the chips says "Too small to read. Move closer or tap 2×" (just "Move closer…" at 2×) instead of "Hold steady, reading automatically", as a live region for screen readers. It is a hint only: it never blocks a lock, and the 10 s read timer runs as before.
  - Step 1's hint with the gauge becomes "Fill the frame with the fuel gauge, the odometer and the Ciro code".
- **Debug log**: debug builds print each new text the recognizer returns, with each line's position and height and what the parser made of it (`[MeterScanPipeline] ocr "0482 15" @120,388 h11 → no reading · text too small`), and the locked value. Identical frames print once. Release and profile builds print nothing. It answers what ML Kit read on a field test without the lab Export (T319).
- **Not done yet**: a higher camera resolution for the dashboard steps (1920 × 1080 makes text 1.5 × taller at the same distance) waits for T351's measurements. *(The `9482 15` case was settled later the same day from the log: see R50.)*

### R52. Focus: continuous autofocus and tap to focus *(2026-12-19)*

- **Cause**: on the third iPhone test of 2026-12-19 (at night, a car with a digital cluster), the picture was often soft, and the driver asked for a tap to focus. The iOS plugin (`camera_avfoundation` 0.9.23) never sets a focus mode when it opens. It applies one only when the app calls `setFocusMode` or `setFocusPoint`. The same run threw "ScanCamera.controller used before open()" while building the scanning screen: the app went to the background (the screen recording started and stopped), the Cubit closed the camera, and the still-scanning state was built again.
- **Decision**:
  - `ScanCamera.open` sets `FocusMode.auto` (continuous) and `ExposureMode.auto`, and aims both at the middle, because the device keeps the last point of interest between sessions. A camera that can't do one of these still opens.
  - `ScanCamera.focusAt(point)` sets the focus and exposure points (preview coordinates 0–1, clamped) where supported. The focus stays continuous around that point. Exposing for the tapped spot also stops a bright display in a dark car from washing out, and the shorter exposure blurs less.
  - `CaptureCubitBase.focusAt` passes the tap on, only while scanning. `TapToFocus` (`presentation/widgets/tap_to_focus.dart`) lies over the picture's shading and under the header, hints and controls. It maps the tap through `BoxFit.cover` (`TapToFocus.coverPoint`) and shows a ring that settles and fades within 1.6 s. With animations off, the ring doesn't grow.
  - The preview follows `ScanCamera.live` (the open controller, or null) instead of the state, so it draws nothing while the camera is closed. The screens still import only `CameraPreview` from the camera package (architecture test).
- **The third test's readings**: the odometer locked three times on 14,711, which is correct. The gauge wasn't read, as FR-048 expects. This cluster's gauge is a bar (a lit blue arc from E, about ¼ full), not a needle. Its E and F are only about 13 camera px tall, so ML Kit never returned them. Bar gauges stay with R30. *(2026-12-20: R53 brings the letters closer and R54 reads the bar.)*
- **Not done**: the iOS `autoFocusRangeRestriction = .near` isn't in the plugin's API.

### R53. Dashboard steps held sideways, with the cluster's outline (PU-026) *(2026-12-20)*

- **Cause**: on the third iPhone test, framing the whole cluster upright left the odometer and the gauge's letters small (R51, R52). A cluster is wide: held upright, its width is the screen's narrow side. The driver asked for the cluster's shape on the screen, and for the camera held sideways, so the whole cluster fits.
- **Decision**: pseudo-landscape. The app stays portrait for the system, so nothing rotates or rebuilds while the driver turns the phone. Only the dashboard steps' drawing turns:
  - `ScanCamera.open` locks the capture orientation to portrait up. Otherwise iOS turns the stream's buffers with the physical orientation (`camera_avfoundation`), and the guide box would no longer match the frames.
  - `SidewaysLayout` (`presentation/widgets/sideways_layout.dart`) draws its child a quarter turn clockwise, for a phone whose top is to the left. The child gets the landscape size and the safe area turned to match: the notch becomes its left and the home indicator its right.
  - `CaptureScreen(sideways: true)` turns the guide box, its outline and the shading in one layer, and the header, chips, hint and controls in another. The picture and the tap-to-focus layer between them stay as the phone sees them, so a tap focuses where it lands. The controls stand in a column on the landscape layout's right (the phone's bottom edge); the chips and one message sit under the cluster. The message is the hint, the move-closer hint (R51) or the suspected-photo banner. The tips open as a turned card (`ReadTipsSheet.show(…, sideways: true)`), and the can't-read sheet starts under the header. While the camera starts, an upright screen says "Turn the phone on its side".
  - `GuideBox.dashboardSideways` is 66 % × 50 % of the landscape layout, centred a little left of the middle, clear of the controls. `GuideBox.onPortraitPreview` gives the same box as fractions of the portrait preview, which is what the pipeline maps to the buffer.
  - `GuideBoxOverlay(cluster: true)` adds `ClusterOutlinePainter`: a faint housing, two 270° dials with nine ticks each, and a display between them.
  - **The text is turned for ML Kit**: `MeterScanPipeline.start(turnDegrees: 270)`. The guide box still maps with the portrait rotation (`GuideBoxMapper`), and the crop, the recognizer's rotation, `UprightCrop` (the gauge's pixels), the evidence photo and the marks all use portrait + 270. On iOS the crop is already turned in Dart, so ML Kit gets 270; on Android it gets 90 + 270 = 0. `rotateBgra` got a 32-bit fast path, since every iOS sideways crop is turned.
  - **Measured**: at 720p held upright, the dashboard box is about 506 camera px wide; held sideways, about 870 px.
  - **Flag**: `AppConstants.kFuelSidewaysDashboard`, on by default; `--dart-define=FUEL_SIDEWAYS_DASHBOARD=false` brings back the upright steps. `DashboardCaptureCubit.sidewaysEnabled` and `DashboardCaptureView.sideways` must match.
- **Alternatives**:
  - Real landscape, letting the app rotate: rejected. Every route would have to support landscape, the camera would restart on each turn, and the driver would see the screen jump.
  - An outline of the driver's own car: rejected. Clusters differ too much; a generic outline is enough to frame them.
- **Not covered**: a phone turned the other way (top to the right) sees the drawing upside down. The turn cue shows which way to hold the phone.

### R54. Bar fuel gauges, and 1080p for the dashboard (FR-048) *(2026-12-20)*

- **Cause**: the third test's car has a bar gauge: a blue band arcing under the speedometer from E to F, lit light blue from E to the level, with ticks at ¼, ½ and ¾ and a pump icon above it. R48 reads only needles. Its bright-pixel needle search could even take the lit part, or the speedometer's red redline, for a needle.
- **Decision 1, the bar reader**: `BarGaugeReader.read(pixels, eBox, fBox, textBoxes)` (`data/ocr/bar_gauge_reader.dart`), pure Dart, tried in `GaugeReader.read` after the E–F pair and before the needle. When it returns nothing, the needle reader runs as before.
  1. **Grid** in the E–F frame: `t` along E→F from −0.2 to 1.2 (56 columns) and `s` across, ±0.45 × |EF| (36 cells), 4 samples a cell. Text boxes up to 3 glyphs tall are left out.
  2. **Band**:
     - cells brighter (largest channel) than the 25th percentile by max(40, 0.35 × (97th − 25th));
     - in each column, the runs of such cells;
     - the best smooth chain of runs: one per column, at most 0.05 × |EF| of a move per column, about the same thickness, up to 6 columns skipped. A skipped column costs ½ and a move grows in cost with its square, so a row of icons next to the band, reached by a jump, loses to the band;
     - a quadratic `s(t)` through the chain, refitted without outliers;
     - the band is then the columns holding a run on the curve with the band's thickness, or covering it (merged with a tick or an icon), walked out from the middle across gaps of at most 2 columns.
     - It must start before t = 0.15 and end after 0.85, end inside the grid, be found in 60 % of its columns, and be 0.05 to 0.25 × |EF| thick.
  3. **Lit part**: the median colour at the band's middle, per column; columns whose middle doesn't stand out (gaps between blocks) are left out. The split that best separates two colours (between-class variance) must be at least 45 apart (RGB distance), with the E side at least 25 brighter (luma), and at least 80 % of the columns on each side nearer their side's colour. An empty or full bar has no such split: nothing is read.
  4. **Level**: the length along the curve from the band's start to the split (interpolated between the two columns), over the whole band's. Eighths = ⌊8 × level + 0.2⌋, clamped to 0–8 (FR-048). The mark is the lit part's box.
  - **Pair distance**: E and F may now be up to 16 glyph heights apart (was 12). On the 2026-12-19 car they were about 12.
  - **Tests** (`bar_gauge_reader_test.dart`):
    - the 2026-12-19 frame from the screen recording (150 × 80 px, `fixtures/gauge/bar_quarter_2026-12-19.png`) reads 2/8 (level 0.28), also with the E box 2 px off, at 2×, and with the dial's numbers read around it;
    - synthetic straight bars, arcs with ticks and a pump icon, an upright bar, and a bar of 8 blocks;
    - no reading for an empty, full, darker-lit, low-contrast, half-length or F-lit bar.
- **Decision 2, 1080p behind a flag**: `AppConstants.kFuelHdDashboard` (`--dart-define=FUEL_HD_DASHBOARD=true`, off by default) opens the dashboard steps' camera at `ResolutionPreset.veryHigh` (`CaptureCubitBase.cameraPreset`). Held sideways, the box is then about 1,305 camera px wide, so 13 px letters become about 33 px, past ML Kit's 16 px. It stays off until the frame time (T110 method; the box crop and ML Kit grow about 2.25×) and the heat are measured on both reference phones.
- **The pick stays** (FR-045) for bars this doesn't read, and as the fallback.
- **Not covered**: bars with no letters (a pump icon only), bars whose unlit part is invisible (the band isn't seen from E to F), bars lit from F, and segment counts read as digits.

---

## Part C: Backend problems: backend task or app workaround

Severity labels follow the spec: **Blocking** means the named story can't ship; **Before release** means needed before production; **Later** can wait.

| Problem (spec gap) | Decision | Why | Task / severity |
|---|---|---|---|
| Fuel endpoints have no auth; ids come from the body or URL (G-01) | **Backend task.** Meanwhile the **app sends the signed-in user's id** where the routes need one (from `AuthLocalDataSource.getUserId()`). The task keeps the URL shapes but adds `JwtAuthGuard`, rejects `:ownerId != jwt.userId` with 403, puts stations and prices writes and `PUT /cars/admin/:id` behind `AdminKeyGuard`, and requires a JWT on reads. | This can't be fixed in the app. Because the app already sends the Bearer token and the matching id, it needs **no change** when the guard lands. | B-03 · Before release |
| `GET /cars/:qrCode` hides `GET /cars/:id` (G-21) | **Backend task**: rename the tag lookup to `GET /cars/by-tag/:nfcId` (admin or internal) so `GET /cars/:id` works. **App**: never calls either. Car details come from the owner's list (cached) or from "My cars" (B-05). | A fix in the app is impossible (the server routes it), and the app doesn't need the route to work around it. | B-04 · Before release |
| Image route probably wrapped as JSON (F6) | **Verify, then a backend task**: let `GlobalResponseInterceptor` pass `StreamableFile` through. | A server bug. | B-04 · Blocking (P1 result photo, P4) once confirmed |
| No "cars I drive" (G-28) | **Backend task**: `GET /cars/driving` (JWT), populated with the owner's name and avatar. | No safe app path: the app can't enumerate other owners' cars. | B-05 · Blocking P3 |
| No "my invitations"; `GET /driver-invitations` returns all (G-27) | **Backend task**: `GET /driver-invitations/received` and `/sent` (JWT, populated). **The app never calls `GET /driver-invitations`.** | Filtering the global list on the phone would ship every user's invitations to every phone. That is a privacy leak, not a workaround. | B-06 · Blocking P3 |
| Removing a driver doesn't take them off the car (G-29) | **Backend task**: `DELETE /cars/:carId/drivers/:driverId` (owner), removing from `car.drivers`. Also removes them from `owner-drivers` when they drive none of the owner's cars. | Driver removal is a security promise (FR-074). | B-07 · Blocking P3 |
| Invitation rules (G-30) | **Backend task**: sender must own the car; driver ≠ owner; no invite while one is pending or already a driver; re-invite after a rejection (replace the unique index with a partial one on `status: sent`). **App** also hides invalid picks (R26). | The server must enforce it. The app check is only UX. | B-08 · Before release |
| Same error kind for different problems (G-09) | **App workaround now**: status plus exact message matching in one tested file (R23). **Backend task**: stable `error` codes on every fuel exception, as 026 did with `IDEMPOTENCY_KEY_REQUIRED`. | Codes don't exist yet. The workaround is isolated, so the switch is cheap. | B-09 · Before release |
| Duplicate plate → 500 (F12) | **Backend task**: map Mongo 11000 on `licensePlate` to 409 `FUEL_PLATE_TAKEN`. Also normalize Arabic and Latin forms to one key (G-23), and require `tankCapacity > 0` (G-24). **App**: shows the generic save error until then, and P2 scenario 4 fails until it lands. | The app can't tell a duplicate from any other 500. | B-18 · Before release |
| Station match: 10 m, first match, inactive stations block (G-06) | **Backend task**: nearest **active** station within a configurable radius (default 75 m, `$nearSphere` + `isActive: true`). Distinct codes for "none nearby" and "inactive". Trim and upper-case `nfcId`. **App**: asks iOS for precise location (R15). | 10 m is below the phone's GPS error, so sessions would fail at real stations. | B-10 · Before release |
| No session → transaction link (G-11) | **Backend task**: the session response gains `fuelTransaction: { id, status, failureReason, amountPaid }` when one exists; or `GET /payment-verification/:id/transaction`. **Rejected workaround**: the driver reading `GET /ciro-fuel-transactions/owner/<carOwnerIdSnapshot>`. It only works because of the G-01 hole, exposes the owner's whole history to drivers, and would break the day B-03 lands. | There is no honest app-side path. | B-02 · Blocking P1 |
| No failure reason (G-13) | **Backend task**: `failureReason: 'insufficient_balance' \| 'transfer_error'` on the transaction. **App**: generic "Payment failed" plus "pay the station another way" until then. | FR-055 wording needs it. | B-12 · Before release |
| No socket events; status must be polled (G-12) | **App**: poll with backoff (R21). **No backend task now.** | Polling meets SC-009 with the existing endpoints. | — · Later |
| No push to owners (G-14) | **Backend task**: `fuel.*` pushes (paid, failed for insufficient balance, rejected), only for drivers' sessions. | A push can't be produced on the phone. | B-11 · Before release |
| Can't find my open session (G-03) | **App now**: local `fuel_active_session` (R16). **Backend task**: `GET /payment-verification/active`. | Same-phone resume works today. Another phone needs the server. | B-13 · Before release |
| Can't cancel a session (G-04) | **Backend task**: `POST /payment-verification/:id/cancel` → status `canceled`. **App**: the close confirmation explains the 30-minute lock until then. | It blocks the car for others. | B-14 · Before release |
| Wallet may not cover a full tank (G-36) | **Backend task**: `ownerWalletCoversFullTank: boolean` on the start response. **App**: for the owner's own car, the app computes it from `GET /wallet/me` × tank × price (FR-016 MAY). For drivers, no hint until B-15. | Drivers must not see the balance. | B-15 · Before release |
| Transaction lacks names, price and photos; owner can't see drivers' photos (G-16, G-17) | **Backend task**: populated `GET /ciro-fuel-transactions/:id` (car summary, driver, station, unit price, readings, skipped or owner-entered flags). Image access for the car owner (`carOwnerIdSnapshot`). **App**: list rows join names from cached cars, stations and contacts meanwhile. | Photos have no app-side path. | B-16 · Blocking P4 |
| Ownership category is free text, repeatable and separate from the car (G-26) | **App workaround now** (R24). **Backend task**: `ownershipCategory` enum on the car. | The existing calls work if the app limits the values. | B-17 · Before release |
| Delete car with an open session; transactions lose the car (G-25) | **Backend task**: refuse delete during an open session; soft-delete (`isActive: false` plus `deletedAt`) so history keeps the name and plate. | Server-side integrity. | B-18 · Before release |
| No paging, sorting or filters on history; no monthly totals (G-18, G-19) | **App workaround**: sort newest first, filter by car, driver, month and status, and add up this month's completed payments on the phone. | Correct while one owner's history fits in one response. | B-20 · Later |
| Station list includes inactive ones; no "near me" (G-32) | **App workaround**: filter `isActive`, sort by distance on the phone. | The list is small and public anyway. | B-20 · Later |
| Prices not set → 500 (G-33) | **Backend task**: 404 `FUEL_PRICES_UNAVAILABLE`. **App**: until then the price screen shows the generic error state. | Trivial server fix. | B-19 · Later |
| Readings have nowhere to go (G-02) | **Backend task**: optional `odometerKm`, `distanceToEmptyKm`, `dashboardQrValue` (before only) and `ocrRaw` on dashboard steps; `ocrRaw` on `pump-reading`. Stored and returned. **App**: sends them once present. Until then, photo only (FR-036). | The brief and spec require it. | B-01 · Blocking (readings) |
| Skip and pump entry (G-34, G-37) | **Backend team** (in progress). **App** per R28 once the contract exists. | Already owned by the backend team. | B-23 · Before release |
| Placeholder card references for the station transfer (G-15) | **Backend only.** | Not an app concern. | B-25 · Before release |
| Server-side re-check of numbers (R29) | **Backend task, optional.** | Product and security decision. | B-22 · Later |

---

## Part D: Brief, spec and code reconciled

| Topic | Brief says | Code or spec says | Plan follows |
|---|---|---|---|
| Backend path | `../chat-app-backend/src/modules/ciro-fuel` | No such module. It is `../ciro-app-backend-local/...` (F1) | `ciro-app-backend-local` |
| Insufficient balance | "comes back as InsufficientFuelWalletBalanceException (409)" | Caught in the background job; the transaction becomes `failed` with no reason (F9) | Poll the status; B-12 adds the reason |
| Session start errors | "404 car/station not found" | Car 404. Station not nearby or inactive: **409**, told apart only by message (F4) | R23 mapping; B-09/B-10 codes |
| Image type | `:type` | `dashboard-before`, `pump`, `dashboard-after` (F6) | contracts use `pump` |
| Barcode | `google_mlkit_barcode_scanning` for the QR | `mobile_scanner` already bundles the same Android artifact and uses Apple Vision on iOS (F21) | One path: `mobile_scanner` (R4) |
| Location | "reuse geolocator / LocationService" | `LocationService` is tied to a `BuildContext`, English and geocoding (F24) | Reuse `geolocator` and `permission_handler` through a new reader (R15) |
| Top-up | EdfaPay checkout | Spec said "the existing wallet top-up", which is a mock (F17). FR-060 now says card checkout into the same wallet | EdfaPay checkout in Fuel (R22) |
| Haptic | `mediumImpact()` | Spec: "light haptic" | `lightImpact()`, as the spec says (R32) |
| ML Kit versions | "pin current versions" | The newest (1.0.3) needs Flutter 3.44 (F18) | 0.16.0, pinned exactly |
| Manual entry | "No manual-entry state" | Spec: owner pump entry (FR-039) | No manual state in the capture Cubits. The owner's entry is a separate Cubit (R28) |
