# Implementation Plan: Ciro Fuel

**Branch**: `027-ciro-fuel` (this repo **and** `../ciro-app-backend-local`) | **Date**: 2026-12-06 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `specs/027-ciro-fuel/spec.md`, plus the planning brief (structure, stack, OCR pipeline, backend fit, risks)
**Design docs**: [research.md](research.md) · [data-model.md](data-model.md) · [contracts/](contracts/) · [quickstart.md](quickstart.md) · [design/screens.md](design/screens.md)

## Summary

Ciro Fuel lets an owner register cars and invite drivers, and lets a driver pay for fuel at a partner station from the owner's shared Ciro wallet. The driver starts a session by tapping the car's NFC tag (or scanning its QR code). The phone's **smart camera** then reads the dashboard before fueling, the pump display, and the dashboard after fueling. The backend checks the numbers and charges the wallet in the background.

**Technical approach:**

- **Flutter feature** `lib/features/ciro_fuel/`, built like `family_allowance`:
  - Clean Architecture; Cubits with `Equatable` states; `get_it` + `injectable`; `go_router` routes under `/wallet/fuel`; `DioClient` for every call; `easy_localization` `fuel.*` keys in ar and en.
  - A separate SQLite cache, `ciro_fuel.db`, for cars, stations, prices, transactions and the remembered open session. Every session step, finish, car or driver write and top-up is **online-only**.
- **Smart camera**:
  - `camera` image stream (NV21 / BGRA8888) → a frame gate (one in flight, about 5 fps, drop while busy) → a crop to the guide box → **ML Kit text recognition (Latin, on-device, 0.16.0)**.
  - Pure-Dart parsers for odometer, D.T.E., liters, unit price and total. They handle Arabic-Indic digits, separators and OCR confusions, and use a consistency check for the pump.
  - A stabilizer that locks after 3 equal frames, then a haptic and the locked frame kept as the JPEG evidence, with values shown read-only and **Rescan**.
  - It sits behind domain interfaces (`DashboardReader`, `PumpReader`) with data-layer `DashboardReaderService` / `PumpReaderService`.
  - QR codes go through **one barcode path for the whole app**: `mobile_scanner`, live for the QR start, and `analyzeImage` on the evidence photo for the dashboard QR.
- **NFC**: `nfc_manager` 4.4.0 reads the tag UID, ported from the sibling Ciro Fuel driver app.
- **Location**: `geolocator`, with iOS precise location.
- **Top-up**: the EdfaPay checkout in a webview, then polling the payment status. The existing wallet top-up is a mock.
- **Backend** (`../ciro-app-backend-local`): **25 tasks (B-01…B-25)**:
  - store OCR readings and raw text on the session (B-01);
  - link the session to its transaction (B-02);
  - JWT and ownership on every fuel route (B-03);
  - fix the shadowed `GET /cars/:id` and the image stream (B-04);
  - "cars I drive", "my invitations" and per-car driver removal (B-05…B-08);
  - stable error codes (B-09);
  - a realistic station radius (B-10);
  - owner pushes (B-11), plus the remaining before-release gaps.

  Research Part C says, for each known backend problem, whether it is a backend task or an app workaround, and why.

Delivery is **8 phases**, each testable alone. The riskiest part, ML Kit reading LCD pump displays, comes first (Phase 1), before any UI depends on it.

## Technical Context

| | Backend (`../ciro-app-backend-local`) | Flutter app (this repo) |
|---|---|---|
| **Language/Version** | TypeScript 5.7, Node 22, NestJS 11 | Dart 3.11.5, Flutter 3.41.9 (unchanged; ML Kit pins depend on it, research F18) |
| **Primary Dependencies** | Existing: Mongoose, BullMQ, `PushService` (026), `ChatGateway.emitToUser`. **No new npm packages** (B-22's server OCR is later). | Existing: flutter_bloc 9, get_it/injectable, dio 5, fpdart, sqflite 2.4, go_router 17, easy_localization 3, camera 0.11.4 (CameraX 0.6.30), mobile_scanner 7.3, geolocator 14, permission_handler 12, image 4.8, image_picker, cached_network_image / flutter_cache_manager, url_launcher. **New (exact pins)**: `google_mlkit_text_recognition 0.16.0` (+ commons 0.12.0), `nfc_manager 4.4.0`, `webview_flutter 4.14.1` |
| **Storage** | MongoDB: new optional fields on `paymentverifications`, `cirofueltransactions`, `cars` (data-model §1) | SQLite **`ciro_fuel.db` v1**, separate file (data-model §2); evidence JPEGs in the temp dir; `FuelEvidenceCacheManager` for fetched evidence; tokens unchanged in FlutterSecureStorage |
| **Testing** | jest unit + supertest e2e (existing setup) | flutter_test, bloc_test, mocktail, fake_async, sqflite_common_ffi; ≥ 150 OCR parser fixtures; on-device OCR evaluation from the Smart camera lab (research R31) |
| **Target Platform** | Linux container | **iOS 15.5+** (raised from 14.0; ML Kit minimum, research R5), Android minSdk 24. NFC optional (QR fallback) |
| **Project Type** | Web service | Mobile app |
| **Performance Goals** | Session reads stay indexed single-document lookups; the transaction lookup (B-02) uses the unique `paymentVerification` index | Preview without pipeline jank (SC-006): ≤ 8 ms UI-isolate work per processed frame (p90), about 5 fps OCR; lock ≤ 5 s in 90 % (SC-002); status visible ≤ 10 s after a server change (SC-009); < 3 min in-app per session (SC-001) |
| **Constraints** | Actor from the JWT once B-03 lands; integer halalas in new money fields; evidence + raw OCR kept for audit | Reading fully offline and free (FR-021); no driver typing anywhere (FR-024); online-only writes (constitution III); RTL ar/en; SAR 2 dp; integer units in the domain (R20); evidence only from the locked frame (FR-028) |
| **Scale/Scope** | 25 tasks across 8 modules; about 10 new or changed routes | ~19 screens and views, 16 Cubits (+2 in Phase 7), 6 repositories, about 280 `fuel.*` keys per language |

No `NEEDS CLARIFICATION` remains. Research R1–R32 resolves every open point. The items needing **sign-off** (not blocking the plan) are listed under Risks: the iOS 15.5 floor, the haptic strength, webview vs system browser for checkout, the QR payload format, the station radius, and the server re-check.

## Constitution Check

*GATE: must pass before Phase 0 research; re-checked after Phase 1 design (end of this file).*

Constitution: `.specify/memory/constitution.md` **v1.5.0** and `speckit-constitution.md`. They govern the Flutter app. The backend follows the brief's rules (ownership checks in services, actor from the JWT once B-03 lands).

| Gate | Status | How this plan meets it |
|---|---|---|
| **I. Clean Architecture** | ✅ | `lib/features/ciro_fuel/{data,domain,presentation}`. Domain entities import only `equatable` (repositories use `fpdart` `Either`, as 026 does). Device capabilities are **domain interfaces** (`domain/services/`) with data implementations. Business rules are pure Dart in `domain/rules/`. ML Kit, `camera`, `nfc_manager`, `geolocator` and `mobile_scanner` are imported **only** in `data/` and `core/services/scan_camera.dart`. Widgets hold no logic: parsing, checks, warnings and tank math live in rules or the data layer (research R2). |
| **II. Cubit + Equatable + constructor DI** | ✅ | 16 Cubits, one per screen or unit (list below). Every state is `Equatable` (sealed families for capture). Dependencies come through the constructor; no `getIt<>()` inside Cubits. `ScanCamera` is a core `@lazySingleton` injected into the capture Cubits and readers (R12). **State promotion**: payment status is forward-only by weight (data-model §5.3). Session status comes from the server and only moves forward there. |
| **III. Offline-first (sqflite, no Hive)** | ✅ | Reads flow network → `ciro_fuel.db` → stream → Cubit, with a "last updated" label offline (FR-007). **Online-only writes**: start, every step (dashboard scan and pump photo included, as v1.5.0 names them), finish, car, ownership, invitation and driver writes, and top-up. No queue, no optimistic write, results only from the server (R17). Locked-but-unsent values are never persisted, so they can't be replayed (R16). The wallet balance comes from the existing allowance cache. No Hive. |
| **IV. Socket.IO** | N/A | No fuel socket events. Status is polled (R21). If a later task adds `fuelTransactionUpdated`, it must use the IV-A `is! Map` / `Map.from` pattern. |
| **V. Teardown / V-A** | ✅ **(amendment 1.6.0, merged in Phase 0)** | Capture Cubits stop the image stream, close the ML Kit recognizer and `ScanCamera`, cancel timers and delete unsent evidence in `close()`. NFC sessions stop on dispose. Pollers stop in `close()` and pause in the background. Webview and text controllers are disposed. **V-A gains step 8**, `FuelLocalDataSource.clearAll()`, after `AllowanceLocalDataSource.clearAll()` and before `deleteTokens()`. It empties tables, the evidence cache and temp evidence files, and keeps streams open. The amendment text is in research R18. It ships with `speckit-constitution.md` §1 step 4 and the Sync Impact Report, before any cache code. |
| **VI. Lints and naming** | ✅ | `flutter analyze` warnings are errors. snake_case files. No *what* comments. |
| **VII. Error handling** | ✅ | `FuelApi` + `FuelErrorMapper` map `DioException` and the backend envelope to `FuelFailure(FuelErrorCode)` (a `Failure` subclass), plus `CacheFailure` and `NetworkFailure`. Repositories return `Either<Failure, T>`. The UI shows `fuel.errors.<code>`, never raw messages (FR-008). Fire-and-forget cache refreshes log with `debugPrint` (R23). |
| **VIII. Media and URLs** | ✅ | Car photos: `UrlUtils.resolveMediaUrl` + `CachedNetworkImage`. Evidence: `CachedNetworkImage` with `FuelEvidenceCacheManager`, whose `DioFileService` carries the JWT and refresh (R19). Base URL only from `AppConstants`. Checkout return prefixes come from `.env` through `AppConstants` (R22). No `Image.network`. |
| **IX. Message status flow** | N/A | |
| speckit §6 Notifications | ✅ | `fuel.*` types in `PushNotificationService` (Phase 7). `dispose()` is unchanged and still unregisters. Nothing runs in the background isolate. |
| speckit §8 Online-only money writes | ✅ | As III. The FR-006 list is the exact set. |
| speckit §9 DI | ✅ | Services and data sources `@lazySingleton`; Cubits and readers `@injectable`; `build_runner` regenerates `injection.config.dart`. |

**Gate result: PASS**, on the condition that amendment 1.6.0 (V-A step 8) is merged in Phase 0 before `FuelLocalDataSource` exists. Complexity Tracking lists the added structure.

## Project Structure

### Documentation (this feature)

```text
specs/027-ciro-fuel/
├── spec.md                       # feature spec (+ clarifications 2026-12-06)
├── plan.md                       # this file
├── research.md                   # findings F1–F24, decisions R1–R32, backend problems (Part C)
├── data-model.md                 # Mongo changes, SQLite ciro_fuel.db v1, entities, rules, state machines
├── quickstart.md                 # setup, seeding, per-phase checks
├── contracts/
│   ├── rest-api.md               # real DTOs and errors + [B-nn] changes + PROVISIONAL skip/pump entry
│   ├── smart-camera.md           # ScanCamera, readers, pipeline, lock rule, capture states, budgets
│   ├── nfc-qr.md                 # tag id, QR payload, platform config
│   └── push-notifications.md     # fuel.* push types and routing
├── design/screens.md             # Figma screen inventory and asset mapping
├── checklists/requirements.md
└── tasks.md                      # Phase 2 output (/speckit-tasks; not created here)
```

### Source code: Flutter (this repo)

```text
lib/
├── core/
│   ├── services/scan_camera.dart                    # NEW: @lazySingleton camera owner (R12)
│   ├── services/system_settings_service.dart        # NEW: openNfcSettings via MethodChannel (R13)
│   ├── services/push_notification_service.dart      # CHANGED (Phase 7): fuel.* types and routing
│   ├── utils/backoff_poller.dart                     # NEW: 2→10 s backoff, pause in background (R21)
│   ├── routing/app_router.dart                       # CHANGED: /wallet/fuel/* routes + AppRouterName
│   └── theme/app_constants.dart                      # CHANGED: fuelCheckoutReturnUrlPrefixes (.env)
├── features/
│   ├── auth/presentation/bloc/auth_cubit.dart        # CHANGED: V-A step 8 FuelLocalDataSource.clearAll()
│   ├── payment/presentation/pages/wallet_home_screen.dart  # CHANGED: "Ciro Fuel" entry tile (FR-001)
│   └── ciro_fuel/                                    # NEW
│       ├── data/
│       │   ├── datasources/
│       │   │   fuel_api.dart                         # envelope unwrap, Dio → FuelFailure (mirrors AllowanceApi)
│       │   │   fuel_error_mapper.dart · fuel_error_messages.dart   # R23, exact backend messages
│       │   │   fuel_local_data_source.dart           # ciro_fuel.db v1, change stream, clearAll()
│       │   │   fuel_evidence_cache_manager.dart · dio_file_service.dart   # R19
│       │   │   session_remote_data_source.dart       # /payment-verification
│       │   │   cars_remote_data_source.dart          # /cars, /car-ownerships, /chat/upload, B-05, B-07
│       │   │   drivers_remote_data_source.dart       # /driver-invitations, /owner-drivers, B-06
│       │   │   stations_remote_data_source.dart      # /stations, /fuel-prices
│       │   │   transactions_remote_data_source.dart  # /ciro-fuel-transactions
│       │   │   top_up_remote_data_source.dart        # /ciro-fuel-payment, /wallet/me via ParentWalletCubit
│       │   ├── devices/
│       │   │   nfc_car_tag_reader.dart               # the only nfc_manager import
│       │   │   geolocator_position_reader.dart       # precise-location request on iOS
│       │   │   mobile_scanner_qr_image_reader.dart   # analyzeImage on the evidence JPEG
│       │   ├── ocr/                                  # contracts/smart-camera.md §1
│       │   │   meter_scan_pipeline.dart · dashboard_reader_service.dart · pump_reader_service.dart
│       │   │   frame_gate.dart · guide_box_mapper.dart · frame_cropper.dart · input_image_factory.dart
│       │   │   ocr_snapshot.dart · number_normalizer.dart · dashboard_text_parser.dart
│       │   │   pump_text_parser.dart · reading_stabilizer.dart · evidence_encoder.dart · ocr_engine.dart
│       │   ├── models/                               # *_model.dart, fromJson with Map.from on nested maps
│       │   ├── realtime/fuel_event_bus.dart          # Phase 7: push → refresh
│       │   └── repositories/                         # *_repository_impl.dart + fuel_guard.dart
│       ├── domain/
│       │   ├── entities/  car · car_draft · person · station · fuel_prices · fuel_session · readings ·
│       │   │              fuel_transaction · transaction_filter · driver_invitation · top_up ·
│       │   │              scan_progress · fuel_enums · fuel_failure
│       │   ├── repositories/  cars · stations · fuel_session · fuel_transactions · drivers · top_up
│       │   ├── services/  dashboard_reader · pump_reader · car_tag_reader · current_position_reader · qr_image_reader
│       │   └── rules/     plate_rules · pump_checks · tank_level · odometer_check · payment_status_order · wallet_cover
│       └── presentation/
│           ├── bloc/   fuel_home · fuel_start · fuel_session · dashboard_capture · pump_capture · fuel_result ·
│           │           car_form · car_detail · invite_driver · invitations · fuel_transactions ·
│           │           fuel_transaction_detail · fuel_prices · stations · fuel_top_up · smart_camera_lab (dev)
│           │           (Phase 7: owner_requests · pump_entry)
│           ├── pages/
│           │   fuel_home_page.dart
│           │   start/    fuel_start_page · fuel_qr_scan_page
│           │   session/  fuel_session_page (step host) · dashboard_capture_view · fuel_to_ask_view ·
│           │             pump_capture_view · fuel_result_view · session_expired_view
│           │   cars/     car_form_page · car_detail_page · invite_driver_page
│           │   driver/   invitations_page
│           │   history/  fuel_transactions_page · fuel_transaction_detail_page · evidence_viewer_page · rejection_detail_page
│           │   info/     fuel_prices_page · stations_page
│           │   top_up/   fuel_top_up_page · fuel_checkout_webview_page
│           │   dev/      smart_camera_lab_page              # only when kDevTools
│           └── widgets/  fuel_entry_tile · flow_header · step_progress · camera_header · guide_box_overlay ·
│                         scan_field_chips · locked_values_panel · read_tips_sheet · pump_warning_list ·
│                         gauge_picker · rejection_reason_text · payment_status_chip · car_tile · car_photo ·
│                         driver_tile · info_row · evidence_image · close_session_dialog · low_balance_hint ·
│                         fuel_error_text
assets/translations/{en,ar}.json                      # CHANGED: "fuel" block
.env                                                  # CHANGED: EDFAPAY_RETURN_URL_PREFIXES
android/app/src/main/AndroidManifest.xml              # CHANGED: NFC permission + feature (required=false)
android/app/src/main/kotlin/.../MainActivity.kt       # CHANGED: ciro/system_settings channel
ios/Podfile                                           # CHANGED: 15.5 + ML Kit simulator helper
ios/Runner.xcodeproj/project.pbxproj                  # CHANGED: Runner deployment target 15.5
ios/Runner/{Runner.entitlements, Info.plist, ar.lproj/InfoPlist.strings}   # CHANGED: NFC, precise location, strings
pubspec.yaml                                          # CHANGED: 3 new exact pins
test/features/ciro_fuel/{data/ocr/fixtures, data, domain, presentation}/…  # NEW
test/core/{services/scan_camera_test.dart, utils/backoff_poller_test.dart} # NEW
```

Reused across features, presentation only:
- `Money`, `MoneyText`, `LastUpdatedLabel`, `ParentWalletCubit` and `ParentBalanceCard` from `family_allowance`;
- `WalletNumpad` and `WalletPaymentStatusIcon` from `payment`;
- `ContactsService.syncContacts()` for the driver picker.

Visual mapping follows [design/screens.md §8](design/screens.md) (real UI, 2026-12-07): Fuel-only color tokens (`FuelColors`) and the Cairo font bundled under `assets/fonts/cairo/`. They apply to Fuel screens only; the rest of the app keeps `AppColors` and Montserrat. (Until 2026-12-07 this said "no new tokens, fonts or image assets", per §5.) *Since 2026-12-17 the token values, icons and two images come from the design team's prototype ([design/screens.md §9](design/screens.md), [Prototype UI](#prototype-ui-2026-12-17) below).*

### Route map (all under the wallet section; FR-001)

| Route (`AppRouterName`) | Screen | Phase |
|---|---|---|
| `/wallet/fuel` (`fuelHome`) | Owner and driver home, Start fueling, resume banner | 3 (minimal), 4–7 |
| `/wallet/fuel/start` (`fuelStart`) | Four steps + tap tag / QR fallback (FR-010–016) | 3 |
| `/wallet/fuel/start/qr` (`fuelStartQr`) | `mobile_scanner` QR start | 3 |
| `/wallet/fuel/session/:sessionId` (`fuelSession`) | Step host: dashboard-before → fuel to ask → pump → dashboard-after + gauge → result / expired | 3 |
| `/wallet/fuel/cars/new` · `/wallet/fuel/cars/:carId` · `…/edit` · `…/invite` | Car form, detail, invite driver | 4, 5 |
| `/wallet/fuel/invitations` | Received invitations (driver) | 5 |
| `/wallet/fuel/transactions` (`?carId=`) · `/wallet/fuel/transactions/:transactionId` | History with filters · detail + evidence | 6 |
| `/wallet/fuel/rejections/:sessionId` | Rejection detail (from push) | 7 |
| `/wallet/fuel/prices` · `/wallet/fuel/stations` | Published prices · partner stations | 6 |
| `/wallet/fuel/top-up` | Amount → checkout webview → result | 4 |
| `/wallet/fuel/requests/:requestId` | Owner: skip approval / pump entry | 7 |
| `/wallet/fuel/dev/smart-camera-lab` | OCR lab (only with `kDevTools`) | 1 |

There is one route for the whole session (step host), not one per step. This keeps one `FuelSessionCubit` across steps, makes FR-057's close confirmation one `PopScope`, and resume always lands on the server's step (R16). No deep link opens a middle step.

### Source code: backend (`../ciro-app-backend-local`, branch `027-ciro-fuel`)

```text
src/common/interceptors/global-response.interceptor.ts   # B-04: pass StreamableFile/Buffer through
src/modules/ciro-fuel/
├── payment-verifications/   # B-01 DTO fields + schema + response `readings`; B-02 `fuelTransaction`;
│                            # B-09 codes; B-13 GET active; B-14 cancel + `canceled`; B-15 cover flag;
│                            # B-16 owner read + image access
├── stations/                # B-10 nearest active within radius; B-20 active filter (later)
├── cars/                    # B-04 /cars/by-tag/:nfcId; B-05 GET /cars/driving; B-07 DELETE driver;
│                            # B-17 ownershipCategory; B-18 plate key, 409 duplicate, tank ≥ 1, soft delete, nfcId normalize
├── driver-invitations/      # B-06 received/sent; B-08 rules + partial unique index
├── ciro-fuel-transactions/  # B-02 lookup; B-11 push on completed/failed; B-12 failureReason; B-16 populated detail
├── (all controllers)        # B-03 JwtAuthGuard + ownership checks; AdminKeyGuard on admin writes
└── fuel-notifications.templates.ts   # B-11 (with 026 PushService, locale-aware)
test/ciro-fuel.e2e-spec.ts   # session happy and edge paths, auth checks, image stream
```

**Structure decision**: one new Flutter feature folder following constitution I, with domain `services/` and `rules/` sub-folders (Complexity Tracking #2). Backend changes stay inside the existing `ciro-fuel` module and the shared response interceptor.

## Delivery Phases

Each phase has its own exit check (quickstart section in brackets). The app phases work against **today's backend** and get richer when their backend tasks land.

### Phase 0: Setup and gates (app) [quickstart §1]

| Step | Scope |
|---|---|
| 0.1 | **Constitution amendment 1.6.0**: V-A step 8 (research R18 text), `speckit-constitution.md` §1 step 4, Sync Impact Report. Merged **first**. |
| 0.2 | Packages (3 exact pins); iOS 15.5 (Podfile, post_install, Runner) + ML Kit simulator helper; NFC entitlement, `Info.plist` keys, Android manifest; `MainActivity` settings channel + `SystemSettingsService`; `.env` key + `AppConstants`. |
| 0.3 | Feature skeleton: folders, `FuelApi`, `FuelErrorMapper` + message constants + tests, `FuelLocalDataSource` v1 + `clearAll()` + logout step 8, placeholder routes, `fuel` translation scaffold, `FuelEntryTile` on the wallet home. |

**Exit**:
- `flutter analyze` and `flutter test` are clean;
- Android and iOS builds pass;
- the size delta is recorded;
- 026 QR linking still works;
- logout runs step 8.

**Sign-offs collected here**: iOS 15.5 floor (Risk #2), haptic (R32).

### Phase 1: Smart camera, alone (app, no backend) [quickstart §3]

The highest risk goes first. Nothing downstream depends on the OCR until it has passed.

| Step | Scope |
|---|---|
| 1.1 | `ScanCamera` + measure buffer size and rotation on both platforms (R7); `GuideBoxMapper` + tests. |
| 1.2 | Pure pipeline with tests: `FrameGate`, `FrameCropper` (NV21 / BGRA), `NumberNormalizer`, `DashboardTextParser`, `PumpTextParser` (consistency solver, decimal re-insertion), `ReadingStabilizer` (D.T.E. rule). ≥ 150 fixtures. |
| 1.3 | `DashboardReaderService` / `PumpReaderService` (`MeterScanPipeline`, `OcrEngine` seam), `EvidenceEncoder` (isolate), `MobileScannerQrImageReader`. |
| 1.4 | `DashboardCaptureCubit`, `PumpCaptureCubit` (states and timers from contracts/smart-camera.md §5) + capture views: guide box, field chips, locked panel, tips sheet, permission and error states, torch. `submit()` is stubbed until Phase 3. |
| 1.5 | Smart camera lab (dev), export, `eval_test.dart`; field pilot at 3 or more stations. |

**Exit**:
- quickstart §3 passes;
- **go / no-go on ML Kit for LCD pump displays** (Risk #1): ≥ 90 % locks within 5 s and ≥ 98 % accuracy on the pilot set. If it fails, apply Risk #1's fallback before Phase 3.

### Phase 2: Backend for P1 (backend only) [quickstart §2.3, §2.4]

| Task | Scope | Severity |
|---|---|---|
| B-01 | Readings: `odometerKm`, `distanceToEmptyKm`, `dashboardQrValue`, `ocrRaw` (dashboard steps), `ocrRaw` (pump); store; `readings` in the response; `dashboardQrMatchesCar` | Blocking (readings) |
| B-02 | `fuelTransaction { id, status, failureReason, amountPaid }` on the session response | **Blocking P1** |
| B-04 | `GlobalResponseInterceptor` passes `StreamableFile` through; rename `GET /cars/:qrCode` → `/cars/by-tag/:nfcId` (admin) | Blocking once F6 is confirmed |
| B-09 | Stable `FUEL_*` `error` codes on every fuel exception (contracts/rest-api.md §11) | Before release |
| B-10 | Nearest **active** station within `CIRO_FUEL_STATION_RADIUS_M` (75); `nfcId` trim + upper-case | Before release |
| B-12 | `failureReason` on failed transactions | Before release |
| B-13 | `GET /payment-verification/active` | Before release |

**Exit**: jest and e2e pass (`test/ciro-fuel.e2e-spec.ts`: happy path, each rejection reason, 410, out of order, image stream); curl script §2.3 passes.

### Phase 3: Fueling flow, P1 (app) [quickstart §4]

| Step | Scope |
|---|---|
| 3.1 | Domain entities and rules (pump checks, tank level, odometer check, payment order); session, stations and prices repositories + models + cache (prices and station fuel types feed FR-042); `NfcCarTagReader`, `GeolocatorPositionReader`. |
| 3.2 | `FuelStartCubit` + start page and QR page: availability, NFC / QR, location results, every FR-013 message, the own-car low-balance hint (FR-016 MAY). |
| 3.3 | `FuelSessionCubit` + `fuel_active_session` + step host + resume (FR-056) + advisory expiry + close confirmation (FR-057). |
| 3.4 | Capture `submit()` wired to the step calls (online-only, 409 → reload, 410 → expired); fuel-to-ask view (FR-037); pump warnings (FR-042/043); gauge picker; dashboard-after + finish in one action with a **Finish** retry (FR-045, FR-047); odometer-drop warning (FR-046). |
| 3.5 | `FuelResultCubit` + `BackoffPoller`: accepted with live status (FR-050/051, needs B-02), rejected reasons (FR-053), Start again (FR-052), payment failed (FR-055 wording, with B-12), expired (FR-054). |
| 3.6 | Minimal Fuel home: Start fueling + "continue your session" banner. |

**Exit**:
- quickstart §4 steps 1–12 pass in ar and en;
- Cubit tests (start errors, resume, offline submit keeps `locked`, poller forward-only) pass;
- SC-001, SC-008, SC-009 and SC-011 are measured.

**Dependencies**: Phase 1; Phase 2's B-02 for the payment status (without it the result shows the decision only).

### Phase 4: Owner home, cars, top-up, P2 (app) [quickstart §5]

| Step | Scope |
|---|---|
| 4.1 | Cars repository, models, cache; owner home: wallet card (`ParentWalletCubit` / `ParentBalanceCard`), cars, empty, offline and error states (FR-060, FR-005). |
| 4.2 | `CarFormCubit` (FR-061–064 with `PlateRules`), photo via `/chat/upload` (R25), category via car-ownerships (R24); `CarDetailCubit` (FR-066–068), delete (FR-065). |
| 4.3 | `FuelTopUpCubit`: amount → checkout (`Idempotency-Key`) → webview → poll → refresh balance (R22). |
| Backend (parallel) | **B-17** `ownershipCategory` on the car; **B-18** duplicate plate 409, plate key, tank ≥ 1, delete guard + soft delete; **B-03** auth on all fuel routes (the app already sends matching ids and the Bearer token, so no app change is needed). |

**Exit**: quickstart §5. The duplicate-plate message (P2 #4) depends on B-18.

### Phase 5: Drivers and invitations, P3 (backend first, then app) [quickstart §6]

| Step | Scope |
|---|---|
| Backend | **B-05** `GET /cars/driving`; **B-06** `GET /driver-invitations/received` and `/sent`; **B-07** `DELETE /cars/:carId/drivers/:driverId`; **B-08** invitation rules |
| App | `InviteDriverCubit` (contact picker, R26), `InvitationsCubit` (accept / reject), owner car detail: drivers + invitations with status (FR-071), remove driver (FR-074), "My cars" on Fuel home (FR-075), invitations cache. |

**Exit**: the two-phone script in quickstart §6.

### Phase 6: History, prices, stations, P4 [quickstart §6]

| Step | Scope |
|---|---|
| Backend | **B-16** populated transaction detail + owner read of sessions and evidence images |
| App | `FuelTransactionsCubit` (client-side sort and filters, R-Part C), `FuelTransactionDetailCubit` + evidence viewer (R19), monthly totals (FR-083), `FuelPricesCubit` page (FR-084), `StationsCubit` page (FR-085, distance sort). |

### Phase 7: Notifications and owner requests (release completeness for P1)

| Step | Scope |
|---|---|
| Backend | **B-11** owner pushes; **B-14** cancel session; **B-15** `ownerWalletCoversFullTank`; **B-23** skip and pump entry (backend team's design, G-34/G-37) |
| App | `fuel.*` push handling and routes (contracts/push-notifications.md); rejection detail page; insufficient-balance banner + Top up (FR-055); driver low-balance hint (FR-016); cancel in the close dialog; ask-owner buttons, waiting screen, owner inbox, skip sheet, pump entry screen (R28, FR-031–039). |

### Phase 8: Later, optional (described only; not built in this feature)

- **Gauge reading with YOLO-nano** (research R30): a TFLite INT8 model of about 2–3 MB that reads the fuel and temperature bars on the locked dashboard frame. It pre-selects the gauge position, and so fills `currentTankLevelLiters` from the driver's confirmed pick. Starts only when field data justifies it. *2026-12-18: needle fuel gauges are now read without a model (R48, Phase 18); this model stays the later path for bar and digital gauges.*
- **Recapture classifier** (research R47): a TFLite model that tells printed pictures and screens from real dashboards and pumps, trained on lab exports. Adds printed pictures to the photo check.
- **B-22** asynchronous server-side re-check of pump numbers (research R29).
- **B-20** history paging, filters and totals on the server; **B-19** clear "prices unavailable"; **B-24** dedicated car-photo upload.

**Release gate**:
- Phases 0–7 are complete;
- every "Before release" backend task is done (B-03, B-08, B-09, B-10, B-12, B-13, B-14, B-15, B-17, B-18, B-23, **B-25** placeholder card references for the station transfer, which is backend only);
- quickstart §7 (logout) passes.

**Dependency order**:
- Phase 0 → Phase 1 → Phase 3.
- Phase 2 can run in parallel with Phase 1.
- Phase 4 needs Phase 3.1's cache.
- Phase 5 needs B-05 to B-08.
- Phase 6 needs B-16 and B-04.
- Phase 7 needs B-11, B-14, B-15 and B-23.

### Backend task index

| # | Task | Gap | Phase | Severity |
|---|---|---|---|---|
| B-01 | Readings + raw OCR on the steps | G-02 | 2 | Blocking (readings) |
| B-02 | Session → transaction link | G-11 | 2 | Blocking P1 |
| B-03 | JWT + ownership on all fuel routes; admin key on admin writes | G-01 | 4 | Before release |
| B-04 | Image stream pass-through; `/cars/by-tag/:nfcId` | F6, G-21 | 2 | Blocking once confirmed / Before release |
| B-05 | `GET /cars/driving` | G-28 | 5 | Blocking P3 |
| B-06 | Invitations received / sent | G-27 | 5 | Blocking P3 |
| B-07 | Remove a driver from one car | G-29 | 5 | Blocking P3 |
| B-08 | Invitation rules, re-invite | G-30 | 5 | Before release |
| B-09 | Stable error codes | G-09 | 2 | Before release |
| B-10 | Station radius, active filter, `nfcId` normalization | G-06 | 2 | Before release |
| B-11 | Owner pushes | G-14 | 7 | Before release |
| B-12 | `failureReason` | G-13 | 2 | Before release |
| B-13 | `GET /payment-verification/active` | G-03 | 2 | Before release |
| B-14 | Cancel session | G-04 | 7 | Before release |
| B-15 | `ownerWalletCoversFullTank` | G-36 | 7 | Before release |
| B-16 | Transaction detail + owner evidence access | G-16, G-17 | 6 | Blocking P4 |
| B-17 | `ownershipCategory` on the car | G-26 | 4 | Before release |
| B-18 | Plate key + 409, tank ≥ 1, delete guard + soft delete | F12, G-23, G-24, G-25 | 4 | Before release |
| B-19 | Prices unavailable → 404 | G-33 | 8 | Later |
| B-20 | History paging, filters, totals; stations active / near | G-18, G-19, G-32 | 8 | Later |
| B-21 | Accept `qrCode` on start (only if stickers don't carry the tag id) | G-35 | — | Conditional |
| B-22 | Server-side re-check of pump numbers | R29 | 8 | Later (sign-off) |
| B-23 | Skip + pump entry (backend team) | G-34, G-37 | 7 | Before release |
| B-24 | Dedicated car-photo upload | G-20 | 8 | Later |
| B-25 | Real card references for the station transfer | G-15 | — | Before release (backend only) |
| B-27 | `requireDashboardQr` on the car (owner sets; returned to owners and drivers) | G-39 | 18 | Blocking (FR-044) |
| B-28 | Dashboard-before takes `dashboardQrValue` and `odometerKm`; checks the code when required; odometer against the car's last session | G-40 | 8 | Later |

## Risks and Open Items

| # | Risk / item | Mitigation |
|---|---|---|
| 1 | **ML Kit on LCD seven-segment pump displays** may drop decimal points or misread segments, which puts SC-002 and SC-003 at risk. | Phase 1 goes first with a measured go / no-go. The pump parser re-inserts decimals and solves `liters × price = total` (R8). Try the `veryHigh` preset. **Fallback**: a small seven-segment digit recognizer (TFLite) on the pump crop only, with the rest of the pipeline unchanged. That is +2–3 weeks, decided at the Phase 1 exit. |
| 2 | **iOS floor 14.0 → 15.5** (ML Kit). Users on iOS 14.0–15.4 stop getting updates. | **Product sign-off in Phase 0.** The alternative (Apple Vision on iOS, R3) costs a second engine and a second calibration. |
| 3 | **Phone-side checks are bypassable**: anyone with a JWT can post typed pump numbers and any photo to the API. | All warnings are UX only. The amount is computed on the server (published price × liters, liters ≤ tank). Evidence + readings + `ocrRaw` are stored (B-01) for audit. B-22 async re-check (needs sign-off). App attestation later (R29). |
| 4 | **10 m station radius** (G-06) fails at real forecourts. | B-10 before release. Ask iOS for precise location (R15). quickstart seeds the station at the tester's own GPS reading. |
| 5 | Tag id format drift between admin pairing and the phone (UID hex, case). | contracts/nfc-qr.md fixes the format. B-10 normalizes on the server. The lab page shows the tag UID for pairing. |
| 6 | Unauthenticated fuel endpoints in production (G-01): anyone can read histories, edit cars, set `nfcId` or prices. | **B-03 is a release blocker.** The app is forward-compatible (sends the Bearer token and matching ids). |
| 7 | Evidence route probably returns JSON (F6). | Verify first (quickstart §2.4); B-04 in Phase 2. |
| 8 | Checkout in a webview: EdfaPay or security review may require a system browser. Bank app links. | Non-http links go to `url_launcher` external. The result always comes from polling, so switching to `url_launcher`'s in-app browser changes one step only (R22). Fuel is a real-world purchase, so App Store in-app purchase rules don't apply. |
| 9 | A photographed car QR can be reused (G-35). | Location + owner-or-driver checks still apply. The dashboard QR is audited (B-01). |
| 10 | Skip and pump entry (G-34/G-37) timing is outside this team. | R28 keeps the app shape ready. Phase 7 is gated on the backend's published contract. Until then the "Can't read" screen offers tips, Rescan and "pay the station another way". |
| 11 | A car is locked for 30 minutes after an abandoned session (G-04). | The close confirmation explains it (FR-057). B-14 adds cancel. |
| 12 | Brief and spec differ on the haptic (`mediumImpact` vs "light"). | Resolved: `lightImpact()`, as the spec says (R32, T084). |
| 13 | App size growth from the bundled ML Kit model. | Measured in Phase 0 (quickstart §1.5); APK split per ABI. |
| 14 | A later Flutter 3.44 upgrade forces ML Kit 1.x (API changes) and `camera` 0.12. | ML Kit is used in two files (`ocr_snapshot.dart`, `input_image_factory.dart`) plus `OcrEngine`, so the upgrade touches only those. |
| 15 | The wallet home's "Add amount" stays a mock (F17). | Out of scope. Recommended follow-up: point it at the Phase 4.3 top-up flow. |
| 16 | `ServerFailure.fromResponse` treats Nest's generic `error` name (`"Conflict"`) as a code (F2). | `FuelErrorMapper` ignores generic names and matches messages until B-09 (R23). |
| 17 | *(2026-12-18)* A photo of a screen passed as a live photo, and the odometer read 5 km. | Phase 18: photo check with owner review (R47), parser fix and registered-km warning (R50). Risks PC-1 to PC-7 in the 2026-12-18 section. |

## Constitution Check: post-design re-evaluation

Re-checked against data-model.md and the contracts:

- **I**: no domain file imports `camera`, ML Kit, `nfc_manager`, `geolocator` or `mobile_scanner`. `ScanProgress`, `GuideBox` and the reader interfaces are plain Dart. ML Kit types stop at `ocr_snapshot.dart` and `input_image_factory.dart`.
- **II**: 16 Cubits, one responsibility each. The capture state families are `Equatable`. The forward-only rule is defined for payment status.
- **III**: the cache schema has no outgoing table. `fuel_active_session` stores only what the server accepted. No write path reads from SQLite. The FR-006 list matches the online-only rule word for word.
- **V / V-A**: every native resource has an owner and a `close()` path (smart-camera contract §5; NFC contract §4). Step 8 is specified with order, scope and stream behaviour, and lands by amendment in Phase 0.
- **VII and VIII**: the error mapping is centralized. Evidence images go through `CachedNetworkImage` with an authenticated file service. No URL is hard-coded.
- No gate changed status. **PASS**, with the Complexity Tracking items below.

## Complexity Tracking

| Added complexity | Why needed | Simpler alternative rejected because |
|---|---|---|
| 1. **Constitution V-A gains step 8** (amendment 1.5.0 → 1.6.0, merged in Phase 0) | The Fuel cache holds another user's cars, transactions and evidence. It must be wiped at logout. | No cache means no offline reads (FR-007, constitution III). A cache without a V-A step leaks data between users. |
| 2. **Domain sub-folders `services/` and `rules/`** beyond the tree in constitution I | Device capabilities need interfaces the domain owns. Business rules (FR-042/043/045/046/062) need a pure, tested home. | In `repositories/` they would be mislabeled. In Cubits they would break "no business logic in presentation" and be harder to test. |
| 3. **`ScanCamera` `@lazySingleton` holding a native resource** that capture Cubits open and close | One controller must feed both `CameraPreview` and the data-layer reader without the domain importing `camera` (R12). | Controller in the page's `State` (reels pattern): puts frame processing in the widget tree. Passing `CameraImage` through domain: breaks constitution I. |
| 4. **Presentation imports from `family_allowance` and `payment`** (`Money`, `MoneyText`, `LastUpdatedLabel`, `ParentWalletCubit`, `ParentBalanceCard`, `WalletNumpad`) | Same wallet, same formatting, same offline label. The design inventory requires the reuse. | Copying them would mean two balance caches and two money formatters that drift apart. Moving them to core would touch 026 code for no functional gain; a later refactor can move them. |
| 5. **Error mapping by backend message text** until B-09 | Several different failures share HTTP 409 (F4). The spec needs a distinct message for each (FR-013). | Generic messages would fail FR-013 and SC-007. Waiting for B-09 would block P1. |
| 6. **App sends user ids** in body or URL to unguarded routes until B-03 | Those routes need them today (F3). | Not sending them breaks P2 to P4. The ids match the JWT user, so the app is unchanged once B-03 enforces it. |
| 7. **New dependency `webview_flutter`** | The checkout return must be detected so the app reaches a definite result screen (R22). | `url_launcher`'s in-app browser can't report the return on Android. It remains the documented fallback. |

## Prototype UI (2026-12-17)

**Spec**: [Prototype UI](spec.md#prototype-ui-2026-12-17) (PU-001 to PU-101, SC-015 to SC-017) · **Research**: R33–R46 · **Data model**: [§7](data-model.md) · **Design**: [design/screens.md §9](design/screens.md) · **Check**: [quickstart.md §8](quickstart.md)

### Summary

Fuel takes the design team's prototype look (8 screens: home wallet card and the fueling flow) by **restyling its own pages and widgets**, not by copying the prototype's files (R33). Most of it is presentation:
- new `FuelColors` values, which reach all 50 Fuel UI files;
- the prototype's camera chrome around the existing automatic reading;
- a step 4 review that recaps the three photos;
- the fueling screen's estimate;
- the prototype's wallet card and a static bank card on the receipt.

Four small non-UI changes support it:
- detection boxes kept through the OCR pipeline (R39);
- zoom on `ScanCamera` (R37);
- the step 1 reading saved with the open session (local schema 5, R40), which also brings back FR-046 against the API.md server;
- `QrImageReader` returning the code's box (R39).

No server change and no new package.

### Technical context (changes only)

| | |
|---|---|
| Dependencies | None new. `flutter_svg` (already in `pubspec.yaml`) renders the prototype's SVG icons. |
| Assets | `assets/icons/fuel/` (24 SVG) and two PNGs, about 125 KB in all (R35). One new `pubspec.yaml` asset line. |
| Storage | `ciro_fuel.db` schema 4 → 5: `fuel_active_session.before_reading_json` (data-model §7.3). |
| Performance | SC-006 unchanged. Box mapping runs once per lock. The frosted camera buttons stay only if the T110-style frame check passes (R36). |
| Testing | Existing keys kept; new unit and widget tests (R46); en + ar at 2× text; screenshots of the 9 prototype screens for SC-015. |

### Constitution check

| Gate | Status | How |
|---|---|---|
| **I. Clean Architecture** | ✅ | `ValueMark`, `QrRead`, `FuelEstimate`, `MarkedValue` and the two rules are plain Dart in `domain/`. Box mapping stays in `data/ocr/`, zoom in `core/services/scan_camera.dart`. Widgets hold no logic: the estimate and the Ciro code match are rules, and the recap only reads Cubit state. The prototype's widget-state camera and navigation are not copied (R33). |
| **II. Cubit + Equatable + DI** | ✅ | New fields go on existing `Equatable` states (data-model §7.2). `FuelStartCubit` gets `CarsRepository` through its constructor. No new Cubit. The step 4 tab index is view state in a `StatefulWidget`. |
| **III. Offline-first, online-only writes** | ✅ | No new write. Next on the pump review and Confirm data use the existing online-only `submit` (FR-006). `before_reading_json` stores a step the server already accepted, display only and never re-sent (as `tank_level_before_ml`). The start id stays in memory (G-38). |
| **V / V-A Teardown** | ✅ | Zoom resets in the capture Cubits' `close()`. The step 4 `PageController` is disposed. `clearAll()` already empties `fuel_active_session` at step 8, so the new column needs no V-A change. |
| **VI. Lints** | ✅ | snake_case asset and file names; `flutter analyze` clean. |
| **VII. Errors** | ✅ | Unchanged: send failures keep their `fuel.errors.*` texts on the pump review and step 4 review. |
| **VIII. Media** | ✅ | Accepted step photos use `EvidenceImage` (`CachedNetworkImage`, authenticated). Local frames use `Image.file` on the evidence path, as today. SVG and PNG are bundled assets. No `Image.network` (the prototype's two uses are not ported). |

**Gate result: PASS.** No new complexity item. The bank marks on the receipt card are a release sign-off (product), not a constitution item.

### Changed and new files

```text
pubspec.yaml                                   # + assets/icons/fuel/
assets/icons/fuel/*.svg, fuel_nozzle.png, ciro_fuel_logo.png      # NEW (R35)
assets/translations/{en,ar}.json               # prototype copy (design §9.4)
lib/core/services/scan_camera.dart             # setZoom, maxZoom (R37)
lib/features/ciro_fuel/
├── domain/
│   ├── entities/  value_mark.dart · fuel_estimate.dart (NEW) · fuel_enums.dart (MarkedValue) ·
│   │              readings.dart (marks, ciroCodeMatches) · scan_progress.dart (marks) · fuel_session.dart (startId)
│   ├── rules/     fuel_estimate.dart (NEW) · car_qr_payload.dart (ciroCodeMatches)
│   └── services/  qr_image_reader.dart (QrRead)
├── data/
│   ├── ocr/       dashboard_text_parser.dart · pump_text_parser.dart (winning box) · meter_scan_pipeline.dart (box → photo fractions)
│   ├── devices/   mobile_scanner_qr_image_reader.dart (corners → box)
│   ├── datasources/fuel_local_data_source.dart (schema 5)
│   ├── models/    fuel_session_model.dart (before_reading_json)
│   └── repositories/fuel_session_repository_impl.dart (save step 1 reading; startId)
└── presentation/
    ├── bloc/      capture_cubit_base · dashboard_capture_cubit · pump_capture_cubit (zoom, marks, match) ·
    │              fuel_to_ask_cubit (estimate) · fuel_start_cubit (assignedCar) · capture_state
    ├── pages/     fuel_home_page · start/fuel_start_page · session/{capture_screen, dashboard_capture_view,
    │              fuel_to_ask_view, fuel_result_view, fuel_session_page}
    └── widgets/   fuel_style · fuel_page_text · fuel_logo · flow_header · camera_header · scan_field_chips ·
                   guide_box_overlay (+ scanner corners) · read_tips_sheet · locked_values_panel · gauge_picker ·
                   check_row · vehicle_hero_card · fuel_wallet_card · payment_status_chip ·
                   value_marks_overlay (NEW) · step_four_review (NEW) · receipt_bank_card (NEW) · masked_value (NEW)
test/features/ciro_fuel/…                      # R46
```

### Steps

| Step | Scope | Exit |
|---|---|---|
| UI.1 Tokens, assets, copy | `FuelColors` values, `FuelRadius` / `FuelText` (design §9.1); assets and pubspec line; `FuelLogo` → logo image; en + ar copy (§9.4) | analyze clean; every Fuel screen renders with the new tokens |
| UI.2 Shared widgets | `FlowHeader`, `CameraHeader`, `ScanFieldChips` (+ Ciro code, range; no gauge), corners painter, `ReadTipsSheet`, `CheckRow`, `VehicleHeroCard` (+ `car_side.svg` placeholder), `PaymentStatusChip`, `MaskedValue` | widget tests en + ar 2× |
| UI.3 Start and home (P1, P2) | `assignedCar` (R42); start layout and four steps; home top bar, avatar ring, wallet card painters and masking (R43) | start and home tests; owner, driver and both sides still pass |
| UI.4 Cameras (P3, P6, P7) | prototype chrome; zoom (R37); "Hold steady" pill; tips sheet; frosted-glass frame check (R36) | capture tests; zoom resets on close; guide box aligned at 2× (quickstart §8) |
| UI.5 Reviews (P4, pump, P8) | `ValueMark` through the pipeline and QR reader (R39); step 1 review with labels, rows and gauge pick; pump review restyle; Ciro code match and the saved step 1 reading, schema 5 (R38, R40); `StepFourReview` with tabs, carousel, data cards, Confirm and Retake | mapping unit tests; schema upgrade test; step 4 widget tests; FR-046 fires against API.md responses |
| UI.6 Fueling and receipt (P5, P9) | `fuelEstimate` (R41) and the summary card; receipt layout, `ReceiptBankCard`, rows and pill (R44, data-model §7.4) | estimate tests; receipt tests (no digits or name; hidden on failure) |
| UI.7 Other screens and review | every other Fuel screen and state checked against §9.1 (PU-100); screenshots of the 9 prototype screens in ar and en into `screenshots/phase-17/` | SC-015 side-by-side review; SC-016; full Ciro Fuel test run |

**Dependencies**: UI.1 → UI.2 → UI.3–UI.6 (independent of each other) → UI.7. Builds on the finished Phases 0–7 and the Real UI, API.md, home sides and tag pairing work. tasks.md takes this as **Phase 17**.

### Risks

| # | Risk | Mitigation |
|---|---|---|
| P-1 | Bank name and card-network marks on the receipt need the brand owner's permission. | Release sign-off (spec assumption). The card is one widget, so swapping in the Ciro wallet design changes one file. |
| P-2 | Frosted blur over the live preview may cost frame time on mid-range Android phones (SC-006). | Measure in UI.4. Fall back to the same translucent fill without blur (R36). |
| P-3 | Box mapping from crop to photo could be off by the rotation on some phones. | Unit tests at 0°/90°/270° plus a device check (quickstart §8). A label without a reliable box is left out; the rows still show the value (R39). |
| P-4 | Prototype copy changes texts that existing tests look for. | Tests find widgets by key (kept); text finders are updated in the same step. |
| P-5 | The odometer-drop warning (FR-046) starts firing again against the API.md server (R40). | Intended. Call it out in release notes for testers. |

## Photo check, gauge reading and Ciro code (2026-12-18)

**Spec**: [Session 2026-12-18](spec.md#session-2026-12-18), FR-044, FR-048, FR-049, FR-090 to FR-095, SC-018 to SC-022 · **Research**: R47–R50 · **Data model**: [§8](data-model.md) · **Backend**: B-27, B-28 (G-39, G-40)

### Summary

A test with a dashboard photo on a laptop screen showed four problems:
- the odometer was read as 5 km;
- the fuel gauge wasn't read;
- the Ciro code wasn't read;
- a photo of a screen passed as "Data verified · Live camera photo".

The product answers (spec Session 2026-12-18) turn them into four pieces of work, each behind its own gate:
- **Odometer fix** (R50): the parser joins split digits, and a short `km` number no longer beats a long one on the same row. A warning shows when the odometer is below the car's registered km. No gate; it ships as a bug fix.
- **Photo check** (R47): a pure-Dart check on the raw lock frame, looking for a screen's pixel grid outside the display and for rolling-shutter bands. Suspected locks 1–3 are thrown away. The 4th is accepted and the session goes to the backend's existing manual review. The owner gets review screens. **Gate**: SC-018 on the lab set; if it fails, `kFuelPhotoCheck = false`.
- **Gauge reading** (R48): E/F marks from ML Kit's text, plus a needle finder on the crop, give a level in eighths. It is an optional stabilizer field like the D.T.E., and the gauge pick remains the fallback. **Gate**: SC-019; if it fails, `kFuelGaugeReading = false`.
- **Ciro code required** (R49): an owner switch per car (B-27). When it is on, step 1 locks only with the car's own code, which is tried on later frames until found.

No new package. The FFT, connected groups and PCA are small pure-Dart helpers.

### Technical context (changes only)

| | |
|---|---|
| Dependencies | None new. |
| Backend | **B-27** (Blocking for FR-044): `requireDashboardQr` on the car, set by the owner on create and update, returned with the car to owners and drivers. **B-28** (Later): dashboard-before takes `dashboardQrValue` and `odometerKm`, checks the code when it is required, and compares the odometer with the car's last session. Manual review (API.md §9.3) is used as it is. |
| Storage | `ciro_fuel.db` schema 5 → 6: `fuel_cars.require_ciro_code`. `before_reading_json` gains `gaugeEighths` and `photoSuspected` (JSON, no column change). |
| Performance | The photo check runs once per lock in an isolate (target < 100 ms on the reference Android phone). The gauge finder runs per step 1 frame (target ≤ 6 ms). Both are measured as in T110. SC-006 is unchanged. |
| Flags | `AppConstants.kFuelPhotoCheck`, `AppConstants.kFuelGaugeReading` (compile-time). Each is `false` until its gate passes (T329 for the photo check, T344 for the gauge); the photo check also waits for the owner review (T334–T337). The lab always runs both. *(2026-12-20)* `kFuelSidewaysDashboard` (on; the dashboard steps held sideways, R53) and `kFuelHdDashboard` (off; 1080p for the dashboard steps until T360 measures it, R54). |
| Testing | Unit tests for the parser fix, `PhotoCheck`, `GaugeReader`, the stabilizer's gauge field, the suspected-lock count and the review flow. Lab eval tests `photo_check_eval_test.dart` and `gauge_eval_test.dart` on exported frames. Widget tests for the review screens, chips and switch in en and ar at 2× text. |

### Constitution check

| Gate | Status | How |
|---|---|---|
| **I. Clean Architecture** | ✅ | `PhotoCheck`, `GaugeReader` and the FFT helpers are pure Dart in `data/ocr/`. `GaugeLevel`, `OwnerReview` and the new rules are plain Dart in `domain/`. The review calls go through `FuelSessionRepository` (`Either<FuelFailure, T>`). Widgets hold no logic. |
| **II. Cubit + Equatable + DI** | ✅ | The new `CaptureSuspected` state and `OwnerReviewCubit` / `OwnerReviewsCubit` are `Equatable`, injected through constructors. The suspected count lives in the capture Cubit. |
| **III. Offline-first, online-only writes** | ✅ | Marking a session for review, approving and rejecting are online-only writes (FR-006): never queued, never optimistic. The photo check and gauge reading work offline (FR-021). The suspected count isn't persisted (R47). |
| **V / V-A Teardown** | ✅ | No new stream outlives its Cubit. The new column is emptied by `clearAll()` like the rest of `fuel_cars`. |
| **VII. Errors** | ✅ | New `FuelErrorCode`s for `410` (review past its time) and `409` (already decided). The review reason is never shown raw (FR-008, R47). |
| **VIII. Media** | ✅ | Review photos use `EvidenceImage` (authenticated, cached), as the transaction detail does. |

**Gate result: PASS.** No new complexity item.

### Changed and new files

```text
lib/core/theme/app_constants.dart              # kFuelPhotoCheck, kFuelGaugeReading, kFuelSidewaysDashboard, kFuelHdDashboard
lib/features/ciro_fuel/
├── domain/
│   ├── entities/  readings.dart (gauge, photoSuspected) · fuel_enums.dart (ScanField.fuelGauge, MarkedValue.fuelGauge,
│   │              CiroCodeState) · car.dart (requireCiroCode) · fuel_session.dart (OwnerReview) · owner_review.dart (NEW)
│   ├── rules/     odometer_check.dart (belowRegistered) · tank_level.dart (GaugeLevel.levelMl) · review_reason.dart (NEW)
│   └── repositories/fuel_session_repository.dart (requestOwnerReview, ownerReviews, ownerReview, approveReview, rejectReview)
├── data/
│   ├── ocr/       dashboard_text_parser.dart (R50) · number_normalizer.dart · photo_check.dart (NEW) · fft.dart (NEW) ·
│   │              gauge_reader.dart (NEW) · reading_stabilizer.dart (gauge field) · meter_scan_pipeline.dart (check on lock,
│   │              keep streaming while the code is missing) · dashboard_reader_service.dart (gauge, code retries)
│   ├── datasources/fuel_api.dart (review routes) · session_remote_data_source.dart · cars_remote_data_source.dart ·
│   │              fuel_local_data_source.dart (schema 6)
│   ├── models/    car_model.dart (requireDashboardQr) · fuel_session_model.dart (manualReview)
│   └── repositories/fuel_session_repository_impl.dart · cars_repository_impl.dart
└── presentation/
    ├── bloc/      capture_cubit_base · dashboard_capture_cubit · pump_capture_cubit (suspected count, review mark) ·
    │              capture_state (CaptureSuspected) · car_form_cubit · car_detail_cubit (switch) · fuel_result_cubit (review wait) ·
    │              owner_reviews_cubit (NEW) · owner_review_cubit (NEW) · fuel_home_cubit (waiting reviews)
    ├── pages/     session/{dashboard_capture_view, pump_capture_view, fuel_result_view} · cars/{car_form_page, car_detail_page} ·
    │              reviews/owner_review_page.dart (NEW) · fuel_home_page (reviews banner) · dev/smart_camera_lab_page (luma export, labels)
    └── widgets/   scan_field_chips (gauge, code states) · gauge_picker (read state) · locked_values_panel (header rule) ·
                   suspected_photo_banner (NEW)
test/features/ciro_fuel/…
../ciro-app-backend-local/src/modules/ciro-fuel/cars/…      # B-27
```

### Steps

| Step | Scope | Exit |
|---|---|---|
| PC.1 Odometer fix (R50) | Parser joins split digits; short `km` loses to a long number on the row; `belowRegistered` warning on both dashboard reviews; fixtures | parser tests and SC-022 fixtures pass; the exported 2026-12-18 frame reads its full value |
| PC.2 Lab | Export adds `frame_luma.png`; `expected.json` gets `gaugeEighths` and `recaptured`; collect the R47 and R48 sets on both reference phones | sets in `fixtures/eval/` |
| PC.3 Photo check (R47) | `fft.dart`, `photo_check.dart`, pipeline hook, `CaptureSuspected`, count per step, `requestOwnerReview` before the send, header rule (FR-092) | unit tests; `photo_check_eval_test.dart` meets SC-018, or the flag goes off |
| PC.4 Owner review (FR-093 to FR-095) | review routes; owner list on home; review page with photos, approve with liters and reject; driver result waits with time left; pushes | cubit and widget tests; two-phone script (quickstart §9) |
| PC.5 Gauge (R48) | `gauge_reader.dart`, `ScanField.fuelGauge`, taller step 1 box, chip and read-only row, `GaugeLevel` liters | unit tests; `gauge_eval_test.dart` meets SC-019, or the flag goes off |
| PC.6 Ciro code required (R49) | B-27; car model, cache schema 6, switch on the form and detail; keep streaming until the code; chip states | backend and app tests; SC-020 on a device |
| PC.7 Exit | analyze clean; Ciro Fuel tests pass; quickstart §9 on a device; the laptop-screen test from 2026-12-18 repeated | the laptop test ends in owner review on the 4th try |

**Dependencies**: PC.1 has none. PC.2 comes before PC.3 and PC.5. PC.4 needs PC.3's review mark. PC.6 needs B-27. tasks.md takes this as **Phase 18**.

### Risks

| # | Risk | Mitigation |
|---|---|---|
| PC-1 | Real digital dashboards or color pump screens get flagged (false alarms), which sends honest drivers to owner review. | The check looks outside the display (R47); gate at ≤ 2 % on 200 real frames with digital clusters; the flag switches it off. |
| PC-2 | Some phones' noise reduction hides the screen grid, so photos of screens pass. | The lab set includes the reference Android phone; the band signal backs up the grid. The later classifier (R47) is the next step. |
| PC-3 | Printed pictures aren't caught. | Stated in the spec (SC-018, assumptions). The classifier is the later path; the owner review and the odometer check (B-28) still deter. |
| PC-4 | The owner has only 10 minutes (backend) to review; a driver waits at the pump. | The push and the home banner show the time left. If it runs out, the driver pays another way (FR-095). Ask the backend team whether the time can be longer for this reason. |
| PC-5 | The gauge finder misreads unusual gauges. | Eighths rounded down; fallback to the pick; gate at SC-019; the flag switches it off. |
| PC-6 | Required Ciro code makes step 1 slower when the code is small in the frame. | Hint to move closer or use 2× zoom after 3 s; failed attempts still lead to the owner's skip. |
| PC-7 | B-27 isn't ready. | The switch stays hidden while the car response has no `requireDashboardQr`; the rest of Phase 18 ships. |
