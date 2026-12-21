---

description: "Task list for 027 Ciro Fuel"
---

# Tasks: Ciro Fuel

**Input**: Design documents from `specs/027-ciro-fuel/`
**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [quickstart.md](quickstart.md), [design/screens.md](design/screens.md)

**Tests**: requested for this feature. In each section the tests come before the code they cover and should fail first. The list includes:
- model tests that parse every JSON response in [contracts/](contracts/);
- repository tests for how 403, 404, 409 and 410 become a `FuelFailure`;
- Cubit tests with `bloc_test`;
- a widget test for each step of the fueling flow;
- OCR parser tests with real dashboard and pump text, and a stabilizer test;
- a performance check on a mid-range Android phone;
- a final manual check on a real phone with NFC.

**Repos**:
- **App**: this repo, branch `027-ciro-fuel`. Feature code goes in `lib/features/ciro_fuel/` and tests in `test/features/ciro_fuel/`. Setup and integration tasks also touch a few shared files (`pubspec.yaml`, `ios/`, `android/`, `lib/core/`, `assets/translations/`), named in full.
- **Backend**: `../ciro-app-backend-local`, branch `027-ciro-fuel`. The request named `../chat-app-backend`. That folder doesn't exist next to this repo, and the `chat-app-backend` under `work/Node js/` has no Ciro Fuel module (research F1, R1). Every backend task therefore uses `../ciro-app-backend-local`.

**Organization**: phases follow story priority. Each story's backend changes have their own phase, placed just before the app phase that needs them. User Story 1 starts with the smart camera, built as a reusable capture component.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel with the other [P] tasks of the same section (different files, no unfinished dependency).
- **[Story]**: US1–US4 from [spec.md](spec.md). Backend tasks carry the story they unblock.
- `FuelFailure` codes are the `FuelErrorCode` values in data-model §3.6.

---

## Phase 1: Setup (shared infrastructure)

**Purpose**: the constitution amendment, packages, platform permissions, translations, routes and DI that every story uses.

- [x] T001 Amend the constitution to **1.6.0** in `.specify/memory/constitution.md`:
  - add V-A step 8, `FuelLocalDataSource.clearAll()`, after `AllowanceLocalDataSource.clearAll()` and before `AuthLocalDataSource.deleteTokens()`, using the wording in research R18, including "Step 8 MUST NOT close the data source's streams";
  - bump the version and add a Sync Impact Report;
  - add §1 Lifecycle step 4 to `speckit-constitution.md`;
  - check `.specify/templates/plan-template.md` (Constitution Check V) and update it in the same PR if it lists the logout steps (Governance rule 3), and record the result in the Sync Impact Report.

  This must be merged before T038.
- [x] T002 Create branch `027-ciro-fuel` from `main` in `../ciro-app-backend-local`. Start it with `docker compose -f docker-compose.local.yml up -d` (quickstart §2.1) and check that the API answers on :3000.
- [x] T003 In `pubspec.yaml`, add the exact pins `google_mlkit_text_recognition: 0.16.0`, `nfc_manager: 4.4.0` and `webview_flutter: 4.14.1`, then run `flutter pub get`. Check `pubspec.lock`:
  - it resolves `google_mlkit_commons 0.12.0` and `camera 0.11.4`;
  - `mobile_scanner`, `geolocator`, `permission_handler`, `image` and `url_launcher` are unchanged.
- [x] T004 [P] Raise iOS to 15.5:
  - in `ios/Podfile`, set `platform :ios, '15.5'` and the `post_install` `IPHONEOS_DEPLOYMENT_TARGET = '15.5'`, then `require` the `google_mlkit_commons` Apple Silicon simulator helper and call `mlkit_apple_silicon_simulator_patch(installer)`;
  - in `ios/Runner.xcodeproj/project.pbxproj`, set the Runner targets to `IPHONEOS_DEPLOYMENT_TARGET = 15.5` (the watch targets stay at 16.6);
  - run `pod install` in `ios/`.
- [x] T005 [P] Add the iOS permissions (contracts/nfc-qr.md §4):
  - `ios/Runner/Runner.entitlements`: add `com.apple.developer.nfc.readersession.formats = [TAG]` and keep the existing keys;
  - `ios/Runner/Info.plist`: add `NFCReaderUsageDescription`, `com.apple.developer.nfc.readersession.iso7816.select-identifiers` (`D2760000850101`, `D2760000850100`, `A0000006472F0001`) and `NSLocationTemporaryUsageDescriptionDictionary` → `CiroFuelStation`;
  - in the same file, update `NSCameraUsageDescription` and `NSLocationWhenInUseUsageDescription` to mention Ciro Fuel;
  - by hand: enable **NFC Tag Reading** on the App ID in the developer portal and refresh the provisioning profiles.
- [x] T006 Create `ios/Runner/ar.lproj/InfoPlist.strings` with Arabic text for `NFCReaderUsageDescription`, `NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription` and `CiroFuelStation`. Register the `ar` variant in `ios/Runner.xcodeproj/project.pbxproj`, after T004 because both edit that file.
- [x] T007 [P] In `android/app/src/main/AndroidManifest.xml`, add `<uses-permission android:name="android.permission.NFC"/>` and `<uses-feature android:name="android.hardware.nfc" android:required="false"/>`. Check that `CAMERA`, `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION` are declared and add any that are missing.
- [x] T008 [P] In `android/app/src/main/kotlin/com/example/ciro_chat_app/MainActivity.kt`, add the `MethodChannel` `ciro/system_settings` with method `openNfcSettings`. It calls `startActivity(Intent(Settings.ACTION_NFC_SETTINGS))` and falls back to `ACTION_WIRELESS_SETTINGS`.
- [x] T009 [P] Add `SystemSettingsService` (`@lazySingleton`) in `lib/core/services/system_settings_service.dart`:
  - `openNfcSettings()` calls the T008 channel on Android and does nothing on iOS;
  - `openAppSettings()` goes through `permission_handler`.
- [x] T010 [P] Add `EDFAPAY_RETURN_URL_PREFIXES` (comma-separated) to `.env`, and `AppConstants.fuelCheckoutReturnUrlPrefixes` (a `List<String>`, empty when unset) to `lib/core/theme/app_constants.dart`.
- [x] T011 Create the feature folders from plan.md "Source code: Flutter":
  - `lib/features/ciro_fuel/data/{datasources,devices,ocr,models,realtime,repositories}`;
  - `lib/features/ciro_fuel/domain/{entities,repositories,services,rules}`;
  - `lib/features/ciro_fuel/presentation/{bloc,widgets,pages/{start,session,cars,driver,history,info,top_up,dev}}`;
  - `test/features/ciro_fuel/data/{ocr/fixtures/{dashboard,pump,eval},models/fixtures,datasources,repositories,devices}`;
  - `test/features/ciro_fuel/domain/rules` and `test/features/ciro_fuel/presentation/{bloc,pages,widgets}`.
- [x] T012 [P] Add a top-level `fuel` object to `assets/translations/en.json` and `assets/translations/ar.json`, with the groups `common, home, start, session, capture, tips, result, reasons, payment_status, errors, cars, drivers, invitations, history, prices, stations, top_up, requests, push, dev`.
  - Fill `fuel.common.*` now: entry tile title, retry, continue, rescan, close, needs_connection, last_updated.
  - Fill `fuel.start.nfc_alert` now.
  - Each story adds its own keys later.
- [x] T013 [P] Add a translation parity test in `test/features/ciro_fuel/fuel_translations_test.dart`. It loads both JSON files and fails when a `fuel.*` key exists in one language only or has an empty value.
- [x] T014 In `lib/core/routing/app_router.dart`, add an `AppRouterName` constant for every route in plan.md "Route map":
  - `fuelHome`, `fuelStart`, `fuelStartQr`, `fuelSession`;
  - `fuelCarNew`, `fuelCarDetail`, `fuelCarEdit`, `fuelCarInvite`, `fuelInvitations`;
  - `fuelTransactions`, `fuelTransactionDetail`, `fuelRejection`, `fuelPrices`, `fuelStations`;
  - `fuelTopUp`, `fuelRequest`, `fuelSmartCameraLab`.

  Register `/wallet/fuel` with a placeholder page for now. `fuelSmartCameraLab` is registered only inside `if (AppConstants.kDevTools)`.
- [x] T015 [P] Create `FuelEntryTile` in `lib/features/ciro_fuel/presentation/widgets/fuel_entry_tile.dart` and add it to `lib/features/payment/presentation/pages/wallet_home_screen.dart` (FR-001). It pushes `AppRouterName.fuelHome`, Back returns to the wallet home, and colors come from `AppColors` (design/screens.md §5).
- [x] T016 Check that `lib/core/di/injection.dart` picks up `lib/features/ciro_fuel` (no manual registrations). Run `dart run build_runner build --delete-conflicting-outputs` to regenerate `lib/core/di/injection.config.dart`. Run it again after every phase that adds `@injectable` or `@lazySingleton` classes.
- [ ] T017 Setup exit:
  - `flutter analyze` is clean and `flutter test` passes;
  - `flutter build apk --split-per-abi` and `flutter build ios` succeed;
  - record the size change of `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` and of the iOS `.ipa` against `main`, for the PR;
  - the app runs on an Apple Silicon simulator;
  - `lib/features/family_allowance/presentation/pages/child/link_to_parent_scan_page.dart` still scans a QR code;
  - collect the sign-offs the plan lists, and record each decision in `specs/027-ciro-fuel/research.md` under its decision:
    - the iOS 15.5 floor (plan Risk #2), before T004 ships;
    - the car QR payload `ciro-fuel:car:<TAGID>` (contracts/nfc-qr.md §2), before T119 and T130;
    - the station radius `CIRO_FUEL_STATION_RADIUS_M = 75` (plan Risk #4), before T059;
    - webview or system browser for the EdfaPay checkout (plan Risk #8, R22), before T180.

  The haptic is already decided: `lightImpact()`, as the spec says (T084).

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: what every story needs: entities, units, error mapping, `FuelApi`, the `ciro_fuel.db` cache with its logout step, the poller and shared widgets.

**⚠️ CRITICAL**: no story can start until this phase is done.

### Tests

- [x] T018 [P] `FuelErrorMapper` test in `test/features/ciro_fuel/data/datasources/fuel_error_mapper_test.dart`:
  - every row of contracts/rest-api.md §11 maps to its code;
  - 403 → `notDriverOfCar` on start, `forbidden` elsewhere;
  - 404 on start: `Car not found` or `FUEL_CAR_NOT_FOUND` → `tagNotLinked`, but `FUEL_NO_STATION_NEARBY` → `notAtStation` (B-10 moves "no station nearby" from 409 to 404);
  - 404 on any other call → `notFound`, including `Car not found` on complete;
  - 409 → `notAtStation`, `stationInactive`, `carIncomplete` (both messages), `carBusy`, `stepOutOfOrder` (all four messages);
  - 410 → `sessionExpired`;
  - a B-09 `error: "FUEL_*"` code wins over the message;
  - generic names (`"Conflict"`, `"Not Found"`) are ignored;
  - `message` can be a `string[]`;
  - Dio `connectionError`, `connectionTimeout` and `SocketException` → `offline`;
  - anything else → `unknown`.
- [x] T019 [P] Message drift test in `test/features/ciro_fuel/data/datasources/fuel_error_messages_test.dart`. Each constant in `fuel_error_messages.dart` must appear exactly in a `.ts` file under `../ciro-app-backend-local/src/modules/ciro-fuel/`. The test is skipped when that folder isn't there.
- [x] T020 [P] `FuelApi` test in `test/features/ciro_fuel/data/datasources/fuel_api_test.dart`, using a mock Dio `HttpClientAdapter`:
  - unwraps `{success, message, data}`, and `data: null` gives `null`;
  - nested `Map<dynamic, dynamic>` values are copied with `Map.from`;
  - the error envelope becomes a `FuelFailure`;
  - multipart sends `file` as `image/jpeg` with the given filename, plus string fields;
  - the Bearer header from `DioClient` is present.
- [x] T021 [P] Local cache test in `test/features/ciro_fuel/data/datasources/fuel_local_data_source_test.dart` (`sqflite_common_ffi`):
  - v1 creates every table and index in data-model §2;
  - each table can be written and read;
  - the change stream emits the table that was written;
  - `fuel_sync_meta` gives `lastSyncedAt`;
  - `fuel_active_session` holds at most one row;
  - `clearAll()` empties every table, deletes `<tmp>/fuel_evidence/`, empties `FuelEvidenceCacheManager` and emits each table once;
  - the stream still delivers events after `clearAll()`.
- [x] T022 [P] Units test in `test/features/ciro_fuel/data/models/fuel_units_test.dart`:
  - conversions: 2.33 → 2330 milli-SAR, 104.2 → 10420 halalas, 44.72 → 44720 ml, 60 → 60000 ml;
  - send format: 44720 ml → `"44.72"`, 45000 ml → `"45"`, 10420 halalas → `"104.20"`;
  - `isWholeHalalas(2330)` is true and `isWholeHalalas(2335)` is false;
  - every wire value in data-model §3.1 round-trips, and an unknown value → `null` without throwing.
- [x] T023 [P] `CarModel` test in `test/features/ciro_fuel/data/models/car_model_test.dart`, with fixture `test/features/ciro_fuel/data/models/fixtures/car_response.json` (a `CarResponseDto` from contracts §2.1 inside the envelope):
  - every field is read;
  - `nfcId` null or `""` → `hasTag` false;
  - `tankCapacity` becomes ml, and a missing `fuelType` → `null`;
  - `ownershipCategory` works both absent (before B-17) and present;
  - `canBeFueled` is false for each missing piece;
  - the `DELETE /cars/:id` response parses the same way.
- [x] T024 [P] Station and price model test in `test/features/ciro_fuel/data/models/station_and_prices_model_test.dart`, with fixtures `stations_response.json` (§6.1, including an inactive station), `station_response.json` (§6.2, including `data: null`) and `fuel_prices_response.json` (§6.3):
  - `coordinates` are read as `[lng, lat]`;
  - `fuelTypes` becomes a set;
  - all five prices become milli-SAR, and `updatedAt` is parsed;
  - a missing price key → that fuel type is absent.
- [x] T025 [P] Logout order test in `test/features/auth/presentation/bloc/auth_cubit_fuel_logout_test.dart`. The test builds `AuthCubit` with a mock `FuelLocalDataSource` **passed to its constructor** (not registered in `getIt`). `logOut` calls `AllowanceLocalDataSource.clearAll()`, then `FuelLocalDataSource.clearAll()`, then `AuthLocalDataSource.deleteTokens()`, checked with `verifyInOrder`.
- [x] T026 [P] `BackoffPoller` test in `test/core/utils/backoff_poller_test.dart` (`fake_async`):
  - delays are 2, 2, 3, 5, 8, 8 s, capped at **8 s** (this leaves up to 2 s for the request, so SC-009's 10 s holds);
  - while not paused, no gap between two polls is longer than 8 s, however long it runs (there is no slow fallback);
  - it stops on a terminal result;
  - `pause()` stops ticks and `resume()` polls at once;
  - `dispose()` cancels it.

### Implementation

- [x] T027 [P] Domain enums in `lib/features/ciro_fuel/domain/entities/fuel_enums.dart` (data-model §3.1), with no wire strings: `FuelType`, `VehicleCategory`, `OwnershipCategory`, `CarRelation`, `SessionStatus`, `RejectionReason`, `PaymentStatus` (weight 0/1/2), `PaymentFailureReason`, `InvitationStatus`, `InvitationDirection`, `TopUpStatus`, `GaugePosition` (num/4), `ScanField`, `ScanFieldState`, `PumpWarning`, `CaptureStep`, `TagAvailability`.
- [x] T028 [P] `FuelFailure` (extends `Failure` from `lib/core/error/failures.dart`) and `FuelErrorCode` (every code in data-model §3.6) in `lib/features/ciro_fuel/domain/entities/fuel_failure.dart`.
- [x] T029 [P] `Person` and `Car` (with `canBeFueled`, data-model §3.2) in `lib/features/ciro_fuel/domain/entities/person.dart` and `lib/features/ciro_fuel/domain/entities/car.dart`. They import only `equatable`.
- [x] T030 [P] `Station` and `FuelPrices` in `lib/features/ciro_fuel/domain/entities/station.dart` and `lib/features/ciro_fuel/domain/entities/fuel_prices.dart`. `halalasFor` returns `null` unless the price is a whole number of halalas.
- [x] T031 [P] Unit conversions in `lib/features/ciro_fuel/data/models/fuel_units.dart` and the enum codec in `lib/features/ciro_fuel/data/models/fuel_enum_codec.dart` (R20, data-model §6; an unknown value → `null` plus `debugPrint`). Makes T022 pass.
- [x] T032 [P] `CarModel` in `lib/features/ciro_fuel/data/models/car_model.dart`: `fromJson`, `toEntity`, and `toRow` / `fromRow` for `fuel_cars`. Makes T023 pass.
- [x] T033 [P] `StationModel` and `FuelPricesModel` in `lib/features/ciro_fuel/data/models/station_model.dart` and `lib/features/ciro_fuel/data/models/fuel_prices_model.dart`, with cache rows. Makes T024 pass.
- [x] T034 [P] Backend message constants in `lib/features/ciro_fuel/data/datasources/fuel_error_messages.dart`, copied exactly from contracts/rest-api.md §1 and §11.
- [x] T035 `FuelErrorMapper` in `lib/features/ciro_fuel/data/datasources/fuel_error_mapper.dart` (R23):
  - it reads the B-09 code first, then the status plus the exact message;
  - a `FuelOperation` hint (`start`, `step`, `complete`, `car`, `invitation`, `checkout`, `read`) decides what 404 `Car not found` means;
  - a 404 is never mapped by status alone on start: `FUEL_NO_STATION_NEARBY` → `notAtStation`, and only `Car not found` / `FUEL_CAR_NOT_FOUND` → `tagNotLinked`.

  Makes T018 pass.
- [x] T036 `FuelApi` (`@lazySingleton`) in `lib/features/ciro_fuel/data/datasources/fuel_api.dart`, built on `DioClient` (`lib/core/network/dio_client.dart`):
  - `get`, `post`, `put`, `patch`, `delete` and `multipart`;
  - unwraps the envelope and copies nested maps with `Map.from`;
  - turns every `DioException` into a `FuelFailure` through `FuelErrorMapper`.

  Makes T020 pass.
- [x] T037 [P] Evidence image cache (R19):
  - `lib/features/ciro_fuel/data/datasources/dio_file_service.dart`: a `flutter_cache_manager` `FileService` on `DioClient`, so the JWT and the 401 refresh apply;
  - `lib/features/ciro_fuel/data/datasources/fuel_evidence_cache_manager.dart` (`@lazySingleton`): `Config('ciroFuelEvidence', stalePeriod: 1 day, maxNrOfCacheObjects: 120)`.
- [x] T038 `FuelLocalDataSource` (`@lazySingleton`) in `lib/features/ciro_fuel/data/datasources/fuel_local_data_source.dart`:
  - `ciro_fuel.db` v1 with the schema in data-model §2;
  - a broadcast `Stream<FuelTable>`, the sync meta table and the single-row active session;
  - `clearAll()` as described in T021.

  Needs T001 and T037. Makes T021 pass.
- [x] T039 Add logout step 8 to `lib/features/auth/presentation/bloc/auth_cubit.dart` with **constructor injection** (constitution II):
  - add a `FuelLocalDataSource` constructor parameter, stored in a private final field; `injectable` supplies it, so regenerate `lib/core/di/injection.config.dart`;
  - in `logOut`, call `await _fuelLocalDataSource.clearAll()` right after `AllowanceLocalDataSource.clearAll()` and before `deleteTokens()`, with `debugPrint('[AuthCubit] fuel cache cleared')`;
  - don't use `getIt<FuelLocalDataSource>()`. The existing `getIt` calls in `AuthCubit` are outside this feature and stay as they are;
  - update every place that constructs `AuthCubit` by hand, including the test helpers under `test/features/auth/` (`mocks.dart`).

  Makes T025 pass.
- [x] T040 [P] `BackoffPoller` in `lib/core/utils/backoff_poller.dart` (R21): delays 2, 2, 3, 5, 8 s, then 8 s, with no slow fallback. Its owner calls `pause()` when the app goes to the background and `resume()` when it comes back. Makes T026 pass.
- [x] T041 [P] Shared widgets in `lib/features/ciro_fuel/presentation/widgets/`:
  - `fuel_error_text.dart`: `FuelErrorCode` → `'fuel.errors.<code>'.tr()`, never raw text;
  - `flow_header.dart`: title, step label, Close and Back (design/screens.md §3);
  - `info_row.dart`;
  - `car_photo.dart`: `UrlUtils.resolveMediaUrl` + `CachedNetworkImage`, falling back to `Icons.directions_car_outlined`.
- [x] T042 [P] Add a `fuel.errors.*` key for every `FuelErrorCode` to `assets/translations/en.json` and `assets/translations/ar.json`.
- [x] T043 Regenerate `lib/core/di/injection.config.dart`, then run `flutter analyze` and `flutter test test/features/ciro_fuel test/core test/features/auth`.

**Checkpoint**: the foundation is ready. The backend phase for US1 and the smart camera part of US1 can start in parallel.

---

## Phase 3: Backend for User Story 1 (P1)

**Purpose**: B-01 (readings and raw OCR text), B-02 (session → transaction), B-04 (image stream and `/cars/:id`), B-09 (error codes), B-10 (station radius), B-12 (failure reason) and B-13 (my open session). All in `../ciro-app-backend-local`, branch `027-ciro-fuel`.

**Runs in parallel with** Phase 4 §4.1 (the smart camera needs no backend). §4.2 onward needs it.

### Tests

- [x] T044 [P] [US1] Check F6 first. Run the quickstart §2.4 curl against `GET /payment-verification/:id/images/pump` and record whether it returns JSON or JPEG under F6 in `specs/027-ciro-fuel/research.md`.
- [x] T045 [P] [US1] Add B-01, B-02 and B-13 cases to `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/payment-verifications.service.spec.ts`:
  - dashboard-before stores `odometerBeforeKm`, `distanceToEmptyBeforeKm`, `dashboardQrValue` and `ocrRawBefore`;
  - it sets `dashboardQrMatchesCar` (prefix `ciro-fuel:car:` removed, compared case-insensitively) and never rejects on a mismatch;
  - dashboard-after stores the after fields, and pump-reading stores `ocrRawPump`;
  - the response's `readings` never contains `ocrRaw`;
  - `fuelTransaction` is present after complete and on `GET :id`, and absent before;
  - `findActiveForDriver` returns the caller's open session, or `null` once the TTL has passed.
- [x] T046 [P] [US1] Add validation cases to `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/payment-verifications.controller.spec.ts`:
  - `odometerKm`: integer, 0–1,999,999;
  - `distanceToEmptyKm`: 0–1,500;
  - `dashboardQrValue`: at most 256 characters; `ocrRaw`: at most 4,000;
  - anything out of range → 400;
  - `GET /payment-verification/active` is routed before `/:id`.
- [x] T047 [P] [US1] Create `../ciro-app-backend-local/src/common/interceptors/global-response.interceptor.spec.ts`. `StreamableFile` and `Buffer` pass through untouched, and plain objects are still wrapped in `{success, message, data}`.
- [x] T048 [US1] B-09 code tests. Not parallel: run after T045 and T049, which edit the same spec files.
  - in `../ciro-app-backend-local/src/common/filters/global-exception.filter.spec.ts`, an `HttpException` with `{error: 'FUEL_*', message}` keeps its `error`;
  - in `payment-verifications.service.spec.ts`, `stations/stations.service.spec.ts` and `cars/cars.service.spec.ts` (all under `../ciro-app-backend-local/src/modules/ciro-fuel/`), each exception in contracts §11 carries its `FUEL_*` code.
- [x] T049 [P] [US1] B-10 tests in `../ciro-app-backend-local/src/modules/ciro-fuel/stations/stations.service.spec.ts`:
  - the nearest **active** station within `CIRO_FUEL_STATION_RADIUS_M` (default 75) wins over a nearer inactive one;
  - none within the radius → 404 `FUEL_NO_STATION_NEARBY`;
  - only inactive stations within the radius → 409 `FUEL_STATION_INACTIVE`.

  Also, in `cars/cars.service.spec.ts`, the `nfcId` lookup trims and upper-cases.
- [x] T050 [P] [US1] B-12 tests in `../ciro-app-backend-local/src/modules/ciro-fuel/ciro-fuel-transactions/ciro-fuel-payments.service.spec.ts`:
  - `InsufficientFuelWalletBalanceException` → `failed` with `failureReason: insufficient_balance`;
  - any other transfer error → `transfer_error`;
  - the mapper returns `failureReason`.
- [x] T051 [US1] Create the e2e suite `../ciro-app-backend-local/test/ciro-fuel.e2e-spec.ts`, using `test/helpers/replset.ts` and `test/helpers/users.ts`. It covers:
  - start → three steps → complete → `accepted` with `fuelTransaction`;
  - each of the five rejection reasons;
  - 410 after the TTL;
  - a step out of order → 409 `FUEL_STEP_OUT_OF_ORDER`;
  - the image route returns JPEG bytes with `Content-Type: image/jpeg`;
  - readings round-trip;
  - `GET /payment-verification/active`.

### Implementation

- [x] T052 [P] [US1] B-01 DTOs in `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/dto/`:
  - create `create-dashboard-before.dto.ts` with optional `odometerKm`, `distanceToEmptyKm`, `dashboardQrValue` and `ocrRaw` (`@Type(() => Number)` on the numbers);
  - add `odometerKm`, `distanceToEmptyKm` and `ocrRaw` to `create-dashboard-after.dto.ts`;
  - add `ocrRaw` to `create-pump-reading.dto.ts`.
- [x] T053 [P] [US1] B-01 schema: add `odometerBeforeKm`, `distanceToEmptyBeforeKm`, `dashboardQrValue`, `dashboardQrMatchesCar`, `ocrRawBefore`, `odometerAfterKm`, `distanceToEmptyAfterKm`, `ocrRawAfter` and `ocrRawPump` to `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/schemas/payment-verification.schema.ts` (data-model §1.1).
- [x] T054 [US1] B-01 handling:
  - bind `CreateDashboardBeforeDto` on `POST :id/dashboard-before` in `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/payment-verifications.controller.ts`;
  - in `payment-verifications.service.ts`, store each step's fields and compute `dashboardQrMatchesCar`.
- [x] T055 [US1] B-01 and B-02 response:
  - add `readings {before, after}` (never `ocrRaw`) and `fuelTransaction {id, status, failureReason, amountPaid}` to `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/interface/payment-verification-response.dto.ts` and `mapper/payment-verification.mapper.ts`;
  - add `findByPaymentVerification` to `../ciro-app-backend-local/src/modules/ciro-fuel/ciro-fuel-transactions/ciro-fuel-transactions.repository.ts`;
  - use it from `payment-verifications.service.ts` on `GET :id` and on complete, and wire it in `payment-verifications.module.ts`.
- [x] T056 [P] [US1] B-04: pass `StreamableFile` and `Buffer` through untouched in `../ciro-app-backend-local/src/common/interceptors/global-response.interceptor.ts`.
- [x] T057 [P] [US1] B-04: in `../ciro-app-backend-local/src/modules/ciro-fuel/cars/cars.controller.ts`, rename `GET /cars/:qrCode` to `GET /cars/by-tag/:nfcId` behind `AdminKeyGuard` (`src/common/guards/admin-key.guard.ts`), so `GET /cars/:id` can be reached. Update `cars.controller.spec.ts`.
- [x] T058 [US1] B-09:
  - create `../ciro-app-backend-local/src/modules/ciro-fuel/fuel-error-codes.ts` with the `FUEL_*` constants from contracts §11;
  - throw them as `error` in `payment-verifications/payment-verifications.service.ts`, `payment-verifications/guards/payment-verification-stage.guard.ts`, `stations/stations.service.ts` and `cars/cars.service.ts` (`findActiveByNfcId`).
- [x] T059 [US1] B-10:
  - find the nearest active station within `CIRO_FUEL_STATION_RADIUS_M` (`$nearSphere` + `isActive: true`) in `../ciro-app-backend-local/src/modules/ciro-fuel/stations/stations.repository.ts` and `stations.service.ts`;
  - add `CIRO_FUEL_STATION_RADIUS_M=75` to `../ciro-app-backend-local/.env.example`;
  - trim and upper-case `nfcId` on lookup in `cars/cars.service.ts` and on admin write in `cars/dto/admin-update-car.dto.ts`.
- [x] T060 [P] [US1] B-12:
  - create `../ciro-app-backend-local/src/modules/ciro-fuel/ciro-fuel-transactions/enum/payment-failure-reason.enum.ts`;
  - add `failureReason` to `schemas/ciro-fuel-transaction.schema.ts`, `interface/ciro-fuel-transaction-response.dto.ts` and `mapper/ciro-fuel-transaction.mapper.ts`;
  - set it in `ciro-fuel-payments.service.ts` wherever a transaction is marked `failed`.
- [x] T061 [US1] B-13: add `GET /payment-verification/active` (declared before `:id`) to `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/payment-verifications.controller.ts`, and `findActiveForDriver` to `payment-verifications.service.ts` and `payment-verifications.repository.ts`.
- [x] T062 [US1] Backend US1 exit:
  - `npm test` and `npm run test:e2e` pass in `../ciro-app-backend-local`, including `test/ciro-fuel.e2e-spec.ts`;
  - the quickstart §2.3 curl script returns `accepted` with `fuelTransaction`;
  - `unitPrice=2.18` gives `unit-price-mismatch`;
  - a low wallet gives `failed` with `insufficient_balance`;
  - §2.4 returns JPEG.

**Checkpoint**: the session API returns readings, the transaction and stable codes. The app works without these changes too, with fewer details shown.

---

## Phase 4: User Story 1 — Driver fuels a car and the owner's wallet pays (Priority: P1) 🎯 MVP

**Goal**:
- the driver taps the car tag, or scans the car QR code;
- the smart camera reads the dashboard, the pump display and the dashboard again;
- the driver picks the gauge position, and the backend accepts or rejects the session;
- the driver sees the payment status update by itself.

**Independent test** (spec US1): seed one owner with wallet money, one active car with a paired tag, and one active station at the tester's position (quickstart §2.2). The owner fuels their own car from tag tap to a completed payment. Repeat with a pump price that differs from the published one to see a rejection. On a phone without NFC, start from the car QR code.

### 4.1 Smart camera capture component (reusable; no backend)

Built first and checked on its own (plan Phase 1). Capture Cubits, readers and widgets take a `GuideBox`, a `ScanCamera` and a reader interface, so any later camera step can reuse them.

#### A. Packages and permissions at runtime

(The packages and platform permission keys were added in T003–T008.)

- [x] T063 [P] [US1] `ScanCamera` test in `test/core/services/scan_camera_test.dart`, with a fake `CameraPlatform`:
  - `open()` uses the back camera, `ResolutionPreset.high` and `enableAudio: false`, with `nv21` on Android and `bgra8888` on iOS;
  - opening twice does nothing the second time;
  - `frames()` allows one subscription, and cancelling it calls `stopImageStream`;
  - `close()` can be called more than once;
  - a denied permission throws `CameraAccessDenied`;
  - `requestPermission()` maps `permission_handler`'s denied and permanently denied.
- [x] T064 [US1] `ScanCamera` (`@lazySingleton`) in `lib/core/services/scan_camera.dart`, as contracts/smart-camera.md §2 describes:
  - add `requestPermission()` → `granted | denied | permanentlyDenied`;
  - on the first frame, `debugPrint` the `CameraImage` width, height and format, and `sensorOrientation`.
- [x] T065 [P] [US1] OCR types in `lib/features/ciro_fuel/data/ocr/ocr_snapshot.dart`:
  - `OcrSnapshot`, `OcrLine`, `OcrElement` and `IntRect`;
  - `OcrSnapshot.fromRecognizedText`, the only place ML Kit types are mapped;
  - `toJson` / `fromJson`, and `text` joined with `\n`.
- [x] T066 [US1] `OcrEngine` in `lib/features/ciro_fuel/data/ocr/ocr_engine.dart`:
  - an abstract `recognize(InputImage)` → `OcrSnapshot`, plus `close()`;
  - `MlKitOcrEngine` uses `TextRecognizer(script: TextRecognitionScript.latin)`;
  - a factory creates one engine per `start()`.
- [ ] T067 [US1] Measure buffers and rotation on real phones (R7). Open `ScanCamera` in a debug build on a mid-range Android phone and on an iPhone. Record the `CameraImage` size, format, `bytesPerRow`, `sensorOrientation` and the rotation each platform needs under R7 in `specs/027-ciro-fuel/research.md`.

#### B. Frame conversion and throttling

- [x] T068 [P] [US1] Frame gate test in `test/features/ciro_fuel/data/ocr/frame_gate_test.dart` (`fake_async`):
  - one frame in flight at most;
  - at least 200 ms between frame starts;
  - frames that arrive while busy or too soon are **dropped, never queued**;
  - the gate is released after an error.
- [x] T069 [P] [US1] Guide box mapper test in `test/features/ciro_fuel/data/ocr/guide_box_mapper_test.dart`:
  - preview rectangle → buffer `IntRect` for rotations 0, 90, 180 and 270;
  - 16:9 and 4:3 previews with `BoxFit.cover`;
  - the result is clamped to the buffer and even-aligned for NV21.
- [x] T070 [P] [US1] Frame cropper test in `test/features/ciro_fuel/data/ocr/frame_cropper_test.dart`, with synthetic buffers:
  - an NV21 crop copies the Y rows, then the interleaved VU rows at half resolution;
  - a BGRA crop respects `bytesPerRow` padding;
  - the output size and row bytes match the crop;
  - the full-frame copy for the ring equals the input.
- [x] T071 [P] [US1] `GuideBox` (fractions 0–1, with presets `dashboard` 86 % × 34 % and `pump` 80 % × 46 %, R7) in `lib/features/ciro_fuel/domain/services/guide_box.dart`, and `GuideBoxMapper.toBuffer` in `lib/features/ciro_fuel/data/ocr/guide_box_mapper.dart`. Makes T069 pass.
- [x] T072 [P] [US1] `FrameGate` in `lib/features/ciro_fuel/data/ocr/frame_gate.dart`. Makes T068 pass.
- [x] T073 [P] [US1] `FrameCropper` in `lib/features/ciro_fuel/data/ocr/frame_cropper.dart`: pure and ready for an isolate. It takes plane bytes and strides and returns a new `Uint8List`, and it also provides the full-frame copy helper. Makes T070 pass.
- [x] T074 [US1] `InputImageFactory` in `lib/features/ciro_fuel/data/ocr/input_image_factory.dart`: crop bytes → `InputImage.fromBytes`, with metadata for size, rotation (from T067), format (`nv21` / `bgra8888`) and `bytesPerRow`.

#### C. Parsers

- [x] T075 [P] [US1] Write the first real-sample fixtures:
  - at least 40 dashboard fixtures in `test/features/ciro_fuel/data/ocr/fixtures/dashboard/` and at least 40 pump fixtures in `test/features/ciro_fuel/data/ocr/fixtures/pump/`;
  - each file is `{ "source", "lines": [{ "text", "box" }], "expected": {...} | null }`, transcribed line by line from real dashboard and pump photos.

  Include at least:
  - `ODO 152340 km` with `DTE 80 km`; and `152,340 km` with `Range 610 km`;
  - trip and clock noise: `TRIP A 345.6 km`, `12:45`, `23°C`, `km/h`;
  - Arabic-Indic digits (`١٥٢٣٤٠ كم`);
  - miles only (`ODO 94,512 mi` → `null`), and a dashboard without D.T.E.;
  - pump `SALE SAR 104.20 / LITRES 44.72 / PRICE 2.33`;
  - seven-segment with the dots lost (`10420 / 4472 / 233`);
  - Arabic labels (`المبلغ / الكمية / سعر اللتر`) and three-decimal liters (`30.000`);
  - a price of `2.335` (→ `null`);
  - a real price mismatch (`2.18` for gasoline 95), which must still parse.

  The lab export in T109 adds real ML Kit output to reach at least 150 in total.
- [x] T076 [P] [US1] `NumberNormalizer` test in `test/features/ciro_fuel/data/ocr/number_normalizer_test.dart`:
  - Arabic-Indic and Eastern Arabic-Indic digits become 0–9;
  - `٫` → `.` and `٬` is removed;
  - confusions (`O o D Q`→0, `I l | i !`→1, `Z z`→2, `S s $`→5, `B`→8, `g q`→9) are fixed only in tokens that are at least 60 % digits, so `ODO`, `TRIP` and `DTE` stay as they are;
  - grouping and decimal separators follow R8;
  - integer-only mode strips separators.
- [x] T077 [P] [US1] Dashboard parser test in `test/features/ciro_fuel/data/ocr/dashboard_text_parser_test.dart`. It runs every `fixtures/dashboard/*.json` against its `expected` value (or `null`). Named cases:
  - odometer: the `ODO` label first, then the largest km value, then a single number of 4 or more digits;
  - D.T.E. labels: `DTE`, `D.T.E`, `RANGE`, `Rng`, `to empty`;
  - the rule for two km values with no label;
  - ignored tokens (`:`, `°`, `%`, `km/h`, `rpm`, `L/100`, `AVG`, `TRIP`, A/B markers, times);
  - the plausibility ranges;
  - miles → `null`.
- [x] T078 [P] [US1] Pump parser test in `test/features/ciro_fuel/data/ocr/pump_text_parser_test.dart`. It runs every `fixtures/pump/*.json`. Named cases:
  - assignment from labels;
  - the stacked layout (total, then liters, then price);
  - permutations of the three tallest numbers;
  - putting the decimal point back (total 2 dp; liters 2 or 3 dp; price 2 dp, or 3 dp ending in 0);
  - `litersDecimals` records the precision read (FR-004): `44.72` → 2, `30.000` → 3, and a re-inserted point gives the decimals of the assignment chosen;
  - the consistency check `floor((ml × milli + 5000) / 10000) == halalas`;
  - inconsistent and unlabeled → `null`;
  - FR-043: `2.335` is never a candidate, and liters with more than 3 decimals are rejected;
  - the plausibility ranges;
  - the parser takes no published price and no tank capacity.
- [x] T079 [US1] `NumberNormalizer` in `lib/features/ciro_fuel/data/ocr/number_normalizer.dart`. Makes T076 pass.
- [x] T080 [P] [US1] `DashboardTextParser` → `DashboardCandidate {odometerKm, dteKm?}` in `lib/features/ciro_fuel/data/ocr/dashboard_text_parser.dart`. Makes T077 pass.
- [x] T081 [P] [US1] `PumpTextParser` → `PumpCandidate {litersMl, litersDecimals, unitPriceMilli, totalHalalas}` in `lib/features/ciro_fuel/data/ocr/pump_text_parser.dart`. The stabilizer compares `litersMl` only; `litersDecimals` comes from the locked frame. Makes T078 pass.

#### D. Stabilizer and haptic

- [x] T082 [P] [US1] Stabilizer test in `test/features/ciro_fuel/data/ocr/reading_stabilizer_test.dart`, with scripted candidate sequences:
  - **3 equal reads lock**, and the third frame's index is reported;
  - **a different read on the 2nd or 3rd frame resets the streak**, and a lock then needs 3 new equal reads;
  - a `null` for a required field also resets;
  - field states go `notFound` → `reading` → `locked`, and an update is sent only when they change;
  - D.T.E. becomes required once it was read in any of the last 3 frames;
  - an odometer stable for 6 frames with a flickering D.T.E. locks with `dteKm: null`;
  - a dashboard with no D.T.E. locks on the odometer alone;
  - the pump locks only when liters, price and total are each equal for 3 frames;
  - `reset()` clears everything.
- [x] T083 [US1] `ReadingStabilizer<C>` in `lib/features/ciro_fuel/data/ocr/reading_stabilizer.dart` (R9, contracts/smart-camera.md §4). Makes T082 pass.
- [x] T084 [P] [US1] `ReadingLockFeedback` (`@injectable`) in `lib/features/ciro_fuel/presentation/bloc/reading_lock_feedback.dart`. `lock()` calls `HapticFeedback.lightImpact()`, the "one light haptic" in FR-022 (decision recorded in R32).

#### E. Readers and the evidence photo

- [x] T085 [P] [US1] Capture domain types (data-model §3.4, §3.8):
  - `DashboardReading`, `PumpReading` (with `litersDecimals`, data-model §3.4), `EvidencePhoto` and `SessionReadings` in `lib/features/ciro_fuel/domain/entities/readings.dart`;
  - the liters display rule from data-model §3.4 in `lib/features/ciro_fuel/domain/rules/liters_display.dart`, tested in `test/features/ciro_fuel/domain/rules/liters_display_test.dart` (read value: its own decimals; server value: 3 decimals if `ml % 10 != 0`, else 2);
  - `ScanProgress<R>` in `lib/features/ciro_fuel/domain/entities/scan_progress.dart`;
  - the interfaces `lib/features/ciro_fuel/domain/services/dashboard_reader.dart`, `pump_reader.dart` and `qr_image_reader.dart`.
- [x] T086 [P] [US1] Evidence encoder test in `test/features/ciro_fuel/data/ocr/evidence_encoder_test.dart`, from synthetic NV21 and BGRA frames:
  - the file starts with the JPEG magic bytes and has no EXIF;
  - the long side is at most 1,600 px;
  - width and height swap for a 90° or 270° rotation;
  - the path is `<tmp>/fuel_evidence/<sessionId>_<step>_<ms>.jpg`.
- [x] T087 [P] [US1] `EvidenceEncoder` in `lib/features/ciro_fuel/data/ocr/evidence_encoder.dart` (R10). Inside `Isolate.run`, it converts NV21 or BGRA to RGB with `image`, rotates, scales and writes a JPEG at quality 85. Makes T086 pass.
- [x] T088 [P] [US1] Reader tests in `test/features/ciro_fuel/data/ocr/dashboard_reader_service_test.dart` and `test/features/ciro_fuel/data/ocr/pump_reader_service_test.dart`, with a fake `ScanCamera` frame stream and a fake `OcrEngine` that replays fixture snapshots:
  - frames are dropped while busy;
  - only changed field states are emitted;
  - lines outside the crop are dropped;
  - on lock the frame stream is cancelled, and the **third** equal frame, not the latest one, is encoded;
  - `ocrRaw` is that frame's text, at most 4,000 characters;
  - `readQr` adds `qrValue`;
  - one ML Kit error skips that frame, and three in a row end the stream with an error;
  - `stop()` closes the engine and deletes no files.
- [x] T089 [US1] `MeterScanPipeline<C>` in `lib/features/ciro_fuel/data/ocr/meter_scan_pipeline.dart`:
  - flow: `ScanCamera.frames()` → `FrameGate` → crop, plus a copy of the full frame into a ring of 3 (both synchronously, inside the callback) → `InputImageFactory` → `OcrEngine` → `OcrSnapshot` (box filter) → parser → `ReadingStabilizer` → `ScanProgress`;
  - the lock sequence follows contracts/smart-camera.md §3 step 6;
  - a `Stopwatch` measures the UI-isolate work per frame, exposed as a stats stream for the lab.
- [x] T090 [P] [US1] `DashboardReaderService` (`@Injectable(as: DashboardReader)`) in `lib/features/ciro_fuel/data/ocr/dashboard_reader_service.dart` and `PumpReaderService` (`@Injectable(as: PumpReader)`) in `lib/features/ciro_fuel/data/ocr/pump_reader_service.dart`, both on `MeterScanPipeline`. Makes T088 pass.
- [x] T091 [P] [US1] `MobileScannerQrImageReader` (`@Injectable(as: QrImageReader)`) in `lib/features/ciro_fuel/data/devices/mobile_scanner_qr_image_reader.dart` (R4). It calls `MobileScannerController().analyzeImage(path, formats: [BarcodeFormat.qrCode])`, disposes the controller right after, and returns `null` when there is no QR code.

#### F. Overlay UI

- [x] T092 [P] [US1] Capture states in `lib/features/ciro_fuel/presentation/bloc/capture_state.dart` (contracts/smart-camera.md §5). All are `Equatable`:
  - sealed `CaptureState`: `CaptureInitializing`, `CaptureScanning{fields, torchOn}`, `CaptureLocked<R>{reading, evidence, warnings, gauge, submit}`, `CaptureReadFailed{attempts, canAskOwner}`, `CapturePermissionDenied{permanently}`, `CaptureError{code}`;
  - `SubmitState`: `idle | sending | failed(code)`.
- [x] T093 [P] [US1] `DashboardCaptureCubit` test in `test/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit_test.dart` (`bloc_test` + `fake_async`; a fake `DashboardReader`, mocks for `ScanCamera` and `ReadingLockFeedback`):
  - `Initializing` → `Scanning`; permission denied, and permanently denied;
  - `ScanProgress` updates the field chips;
  - a lock → `Locked`, and `feedback.lock()` is called **exactly once**;
  - 10 s without a lock → `ReadFailed(attempts: 1)` and `reader.stop()`;
  - after 3 attempts → `ReadFailed(3)` with `canAskOwner: false` while the capability is off;
  - Rescan from `Locked` deletes the evidence file and goes back to `Scanning`;
  - `toggleTorch()` works;
  - the app going inactive closes the camera, and resuming reopens it;
  - `close()` runs the six steps of §5 in order;
  - mode `before` passes `readQr: true`, mode `after` passes `false`.
- [x] T094 [P] [US1] `PumpCaptureCubit` test in `test/features/ciro_fuel/presentation/bloc/pump_capture_cubit_test.dart`. Same lifecycle as T093, with `PumpReader`. `Locked` carries the car's fuel type for read-only display.
- [x] T095 [US1] `DashboardCaptureCubit` (`@injectable`, mode `before | after`) in `lib/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart`, with `ScanCamera`, `DashboardReader` and `ReadingLockFeedback` in the constructor. `submit()` stays a stub until T139, and no action sets a value. Makes T093 pass.
- [x] T096 [P] [US1] `PumpCaptureCubit` (`@injectable`) in `lib/features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart`, built the same way. Makes T094 pass.
- [x] T097 [P] [US1] Overlay widgets in `lib/features/ciro_fuel/presentation/widgets/`:
  - `camera_header.dart`: title, step label, torch and Close, in white on the dark camera view;
  - `guide_box_overlay.dart`: dims outside the box; corner brackets white while reading and `AppColors.primary` once locked;
  - `scan_field_chips.dart`: one chip per required field, showing not found, a reading spinner or a locked check (FR-023);
  - `step_progress.dart`: four segments.
- [x] T098 [P] [US1] Overlay widget test in `test/features/ciro_fuel/presentation/widgets/capture_overlay_widgets_test.dart`:
  - chips show each `ScanFieldState`;
  - the guide box changes color on lock;
  - the torch icon toggles;
  - everything lays out in RTL.
- [x] T099 [US1] Capture views `lib/features/ciro_fuel/presentation/pages/session/dashboard_capture_view.dart` and `lib/features/ciro_fuel/presentation/pages/session/pump_capture_view.dart`:
  - `CameraPreview(scanCamera.controller)` with the overlay, chips and torch, locked to portrait while open;
  - the permission-denied view explains why and links to Settings (`SystemSettingsService.openAppSettings`);
  - the error view has Retry;
  - there is no gallery button.

#### G. Read-only result and Rescan

- [x] T100 [P] [US1] `LockedValuesPanel` in `lib/features/ciro_fuel/presentation/widgets/locked_values_panel.dart`:
  - the evidence thumbnail (`Image.file`);
  - values as plain `Text`: the odometer and any D.T.E.; or the liters at the precision read, with the price and total through `MoneyText`;
  - the car's fuel type, read-only, on the pump step;
  - **Rescan** (secondary) and **Continue** (primary);
  - slots for warnings, the gauge and the send error.
- [x] T101 [P] [US1] Panel widget test in `test/features/ciro_fuel/presentation/widgets/locked_values_panel_test.dart`:
  - there is no `TextField` or `EditableText`;
  - Rescan calls its callback;
  - liters show `PumpReading.litersDecimals` decimals: `44.72` stays `44.72`, `30.000` stays `30.000`;
  - SAR shows 2 decimals in en and ar.

#### H. Read-failed tips

- [x] T102 [P] [US1] `ReadTipsSheet` in `lib/features/ciro_fuel/presentation/widgets/read_tips_sheet.dart`:
  - tips (move closer, avoid glare, turn on the torch) and Rescan;
  - a "Can't read" variant from 3 attempts;
  - on dashboard steps, the ask-owner slot shows only when `canAskOwner`;
  - the pump step never offers a skip and says the driver can pay the station another way;
  - there is never a manual-entry control.
- [x] T103 [P] [US1] Tips widget test in `test/features/ciro_fuel/presentation/widgets/read_tips_sheet_test.dart`:
  - tips and Rescan after one attempt, and "Can't read" after three;
  - the pump variant has no skip;
  - no variant contains a `TextField`;
  - `canAskOwner: false` hides the ask buttons.
- [x] T104 [P] [US1] Add `fuel.capture.*` (titles, hints, field names, step labels, permission, error) and `fuel.tips.*` to `assets/translations/en.json` and `assets/translations/ar.json`.

#### I. Readings fields for the backend (app side of B-01)

- [x] T105 [P] [US1] Step request builder test in `test/features/ciro_fuel/data/models/step_request_builder_test.dart`:
  - dashboard-before form data has `file` (`image/jpeg`, `dashboard-before.jpg`) and `ocrRaw` (at most 4,000 characters), plus `odometerKm`, `distanceToEmptyKm` only when read and `dashboardQrValue` only when found;
  - dashboard-after has `currentTankLevelLiters` (3-decimal string), `odometerKm`, `distanceToEmptyKm` and `ocrRaw`, and never `dashboardQrValue`;
  - the pump step has `fuelType` (always the car's), `liters`, `unitPrice`, `totalAmount` and `ocrRaw`;
  - a price or total that isn't a whole number of halalas throws before anything is built (FR-043).
- [x] T106 [US1] `StepRequestBuilder` in `lib/features/ciro_fuel/data/models/step_request_builder.dart` (contracts/rest-api.md §1.3–§1.5; send formats in R20). Makes T105 pass.

#### J. Lab, real samples, performance check and go / no-go

- [x] T107 [US1] `SmartCameraLabCubit` in `lib/features/ciro_fuel/presentation/bloc/smart_camera_lab_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/dev/smart_camera_lab_page.dart` (only with `kDevTools`, route `fuelSmartCameraLab`). The page has:
  - a dashboard / pump mode switch and live field values;
  - processed fps, ML Kit latency and UI-isolate ms, with a p90 overlay;
  - a toggle between the `high` and `veryHigh` presets;
  - **Export**, which writes `{frame.jpg, ocr.json, expected.json}` to the documents folder for sharing.
- [x] T108 [US1] OCR evaluation in `test/features/ciro_fuel/data/ocr/eval_test.dart`. It reads the exported set in `test/features/ciro_fuel/data/ocr/fixtures/eval/` (skipped when the folder is empty), replays the snapshots through the parsers and the stabilizer, and prints the lock rate and accuracy against `expected`.
- [ ] T109 [US1] Collect real ML Kit samples. In a release build with `ENABLE_DEV_TOOLS`:
  - export at least 20 dashboards and 20 pump displays from 3 or more stations, including LCD seven-segment pumps, into `test/features/ciro_fuel/data/ocr/fixtures/eval/`;
  - convert at least 70 of these snapshots into parser fixtures under `fixtures/dashboard/` and `fixtures/pump/`, so the total reaches at least 150;
  - T077 and T078 must still pass.
- [ ] T110 [US1] **Performance check on a mid-range Android phone** (SC-006, FR-029):
  - first, name the SC-006 reference phones under R6 in `specs/027-ciro-fuel/research.md`: the mid-range Android phone, which is the oldest Android the team supports, and the oldest supported iPhone (iOS 15.5 or later);
  - build with `flutter run --release --dart-define=ENABLE_DEV_TOOLS=true`;
  - on each reference phone, scan in the lab for 60 s with the DevTools performance overlay, in airplane mode (SC-005);
  - pass: no frame above 16 ms caused by the pipeline, UI-isolate work p90 ≤ 8 ms, about 5 processed fps, and the preview visibly smooth;
  - record the numbers for both phones under R6.
- [ ] T111 [US1] Only if either phone in T110 is above 8 ms p90: move cropping into one long-lived isolate (`Isolate.spawn` + `TransferableTypedData`) in `lib/features/ciro_fuel/data/ocr/frame_cropper.dart` and `lib/features/ciro_fuel/data/ocr/meter_scan_pipeline.dart`, then run T110 again.
- [ ] T112 [US1] ML Kit go / no-go (plan Risk #1). On the T109 set, it passes with a lock within 5 s in at least 90 % of attempts and at least 98 % accuracy (`eval_test.dart`). Record the decision in `specs/027-ciro-fuel/research.md`. If it fails, stop and plan the seven-segment fallback before §4.5.

**Checkpoint**: the capture component reads, locks, makes the evidence photo and builds the step request, offline and without a server.

### 4.2 Session data, rules and devices

- [x] T113 [P] [US1] Session model test in `test/features/ciro_fuel/data/models/fuel_session_model_test.dart`, with fixtures in `test/features/ciro_fuel/data/models/fixtures/` covering every session response in contracts §1:
  - start (`nfc-scanned`, with and without `ownerWalletCoversFullTank`), and each step status;
  - accepted, with `authoritativeUnitPrice`, `calculatedTotalAmount`, and `fuelTransaction` in each status with and without `failureReason`;
  - rejected with all five reasons; expired; canceled;
  - `readings` present and absent;
  - the image fields → `evidenceUploaded`;
  - `GET /payment-verification/active` with data and with `data: null`;
  - an unknown status or reason → `null` without throwing.
- [x] T114 [P] [US1] Rule tests in `test/features/ciro_fuel/domain/rules/`:
  - `pump_checks_test.dart`: each `PumpWarning` alone and together; totals use `(ml × milli + 5000) ~/ 10000`; a missing station or price list skips that check; 44.72 L × 2.33 = 104.20 gives no warning;
  - `tank_level_test.dart`: for 60 L, empty 0, ¼ 15,000, ½ 30,000, ¾ 45,000 and full 60,000 ml; rounding for 55.5 L;
  - `odometer_check_test.dart`: a drop warns; equal or higher doesn't; skipped when either reading is `null`;
  - `payment_status_order_test.dart`: forward only; completed, failed and canceled are terminal; an equal status is a no-op;
  - `wallet_cover_test.dart`: the balance at, above and below a full tank;
  - `car_qr_payload_test.dart`: `ciro-fuel:car:04a2…` is accepted and upper-cased; a bare 8–32 hex id is accepted; URLs, short ids and other text → `null`.
- [x] T115 [P] [US1] Tag id test in `test/features/ciro_fuel/data/devices/nfc_tag_id_test.dart`: bytes → uppercase hex with no separators, for 4- and 7-byte UIDs; empty → `null`.
- [x] T116 [P] [US1] Session repository test in `test/features/ciro_fuel/data/repositories/fuel_session_repository_impl_test.dart`, with a mocked `FuelApi` and a real `FuelLocalDataSource` on `sqflite_common_ffi`:
  - a successful start saves `fuel_active_session` with the car, the station and `startedByOwner`;
  - **403** → `notDriverOfCar`;
  - **404** on start → `tagNotLinked` for `Car not found` / `FUEL_CAR_NOT_FOUND`, and `notAtStation` for `FUEL_NO_STATION_NEARBY`; on a step or a read → `notFound`, and the active session is cleared;
  - **409** → `notAtStation`, `stationInactive`, `carIncomplete`, `carBusy` or `stepOutOfOrder`, by message and by `FUEL_*` code;
  - **410** → `sessionExpired`, and the active session is cleared;
  - offline → `offline`, with nothing cached (SC-011);
  - a successful step stores only readings the server accepted;
  - reads go through the cache (constitution III): `refreshSession(id)` writes the `GET :id` result to `fuel_active_session`; when the response has `fuelTransaction`, it also writes a `fuel_transactions` row keyed by `verification_id`; `watchSession(id)` then emits both. Offline, `watchSession` still emits the last cached values and `refreshSession` returns `offline`;
  - `expired`, `canceled`, 404 and 410 clear the active session at once;
  - `accepted` and `rejected` keep the row for the result screen until `releaseSession(id)` is called (T150).
- [x] T117 [P] [US1] Stations repository test in `test/features/ciro_fuel/data/repositories/stations_repository_impl_test.dart`:
  - prices and stations flow network → cache → stream;
  - offline serves the cache with `lastSyncedAt`;
  - 500 or 404 on `/fuel-prices` → `pricesUnavailable`;
  - **404** on a station → `notFound`.
- [x] T118 [P] [US1] Session entities `FuelSession` (with `nextStep`), `SessionPaymentRef` and `StartedSession` in `lib/features/ciro_fuel/domain/entities/fuel_session.dart` (data-model §3.4).
- [x] T119 [P] [US1] Rules in `lib/features/ciro_fuel/domain/rules/`: `pump_checks.dart`, `tank_level.dart`, `odometer_check.dart`, `payment_status_order.dart`, `wallet_cover.dart` and `car_qr_payload.dart` (data-model §4, contracts/nfc-qr.md §2). Makes T114 pass.
- [x] T120 [P] [US1] `FuelSessionModel` in `lib/features/ciro_fuel/data/models/fuel_session_model.dart`. It parses `readings` and `fuelTransaction`, and maps to and from the active-session row. Makes T113 pass.
- [x] T121 [P] [US1] Device interfaces `lib/features/ciro_fuel/domain/services/car_tag_reader.dart` and `lib/features/ciro_fuel/domain/services/current_position_reader.dart`. `PositionResult` is `granted(lat, lng, accuracyM) | denied | deniedForever | serviceOff | timeout`.
- [x] T122 [P] [US1] `NfcCarTagReader` (`@Injectable(as: CarTagReader)`) in `lib/features/ciro_fuel/data/devices/nfc_car_tag_reader.dart`, with the hex helper in `lib/features/ciro_fuel/data/devices/nfc_tag_id.dart`. It ports the sibling app's reader (F23; contracts/nfc-qr.md §1, §4):
  - it is the only file that imports `nfc_manager`;
  - `availability()` → enabled, disabled or unsupported;
  - `readTagId()` stops any open session first and polls `iso14443` and `iso15693`;
  - it reads `NfcTagAndroid.id`, or the `MiFareIos` / `Iso7816Ios` / `Iso15693Ios` identifier, as uppercase hex;
  - the iOS alert uses `'fuel.start.nfc_alert'.tr()` and shows success before `stopSession`;
  - a cancel or timeout → `null`;
  - `stop()`.

  Makes T115 pass.
- [x] T123 [P] [US1] `GeolocatorPositionReader` (`@Injectable(as: CurrentPositionReader)`) in `lib/features/ciro_fuel/data/devices/geolocator_position_reader.dart` (R15):
  - permission through `permission_handler`, then a location-service check;
  - `LocationAccuracy.best` with a 10 s limit;
  - on iOS, `requestTemporaryFullAccuracy(purposeKey: 'CiroFuelStation')` when only approximate location was allowed;
  - no `BuildContext` and no geocoding.
- [x] T124 [US1] Remote data sources:
  - `lib/features/ciro_fuel/data/datasources/session_remote_data_source.dart`: start, get, active (B-13), `dashboardBefore`, `pumpReading`, `dashboardAfter` and `complete` (multipart through `StepRequestBuilder`), plus the URL builder for `/payment-verification/:id/images/:type`;
  - `lib/features/ciro_fuel/data/datasources/stations_remote_data_source.dart`: `GET /stations`, `/stations/:id` and `/fuel-prices`;
  - `lib/features/ciro_fuel/data/datasources/cars_remote_data_source.dart`: only `getCar(id)` (`GET /cars/:id`, which works after B-04) for now.
- [x] T125 [US1] Repositories:
  - `lib/features/ciro_fuel/domain/repositories/fuel_session_repository.dart` and `lib/features/ciro_fuel/data/repositories/fuel_session_repository_impl.dart`:
    - online-only writes, the active-session row and its clearing rules (R16);
    - reads follow network → `ciro_fuel.db` → stream: `refreshSession(id)` writes the session to `fuel_active_session` and its `fuelTransaction` to `fuel_transactions` (filled from the session's car, driver, station, fuel type, liters, `carOwnerIdSnapshot` and `completedAt`); `watchSession(id)` is the stream that Cubits follow; `releaseSession(id)` deletes the row;
    - the header car comes from the `fuel_cars` cache, then `getCar`, else id only;
  - `lib/features/ciro_fuel/domain/repositories/stations_repository.dart` and `lib/features/ciro_fuel/data/repositories/stations_repository_impl.dart`.

  Makes T116 and T117 pass.

### 4.3 Start: tag tap or car QR code

- [x] T126 [P] [US1] `FuelStartCubit` test in `test/features/ciro_fuel/presentation/bloc/fuel_start_cubit_test.dart`:
  - availability enabled, disabled or unsupported decides which actions show;
  - location denied, denied forever, service off or timeout → an explanation state, and no API call;
  - a tap → started;
  - each FR-013 code → its own error state;
  - an NFC cancel → back to ready, with no error;
  - an invalid QR payload → `qrNotCiro`, and nothing is sent;
  - a valid QR payload → the same start call with the upper-cased id;
  - the owner's own car with a balance (given through `setOwnerBalance`) below a full tank → the hint, with the balance; no balance given → no hint;
  - a driver who doesn't own the car → no hint until B-15;
  - offline → `offline`.
- [x] T127 [US1] `FuelStartCubit` (`@injectable`) in `lib/features/ciro_fuel/presentation/bloc/fuel_start_cubit.dart`:
  - constructor: `CarTagReader`, `CurrentPositionReader`, `FuelSessionRepository` and `StationsRepository` (prices), and nothing from family_allowance's data or domain layers (plan Complexity Tracking #4: reuse is presentation-only);
  - `setOwnerBalance(int? halalas)` takes the balance. The start page (T129) provides family_allowance's `ParentWalletCubit` and passes `state.wallet?.balance.halalas` whenever it changes;
  - the own-car hint is computed with `wallet_cover.dart`;
  - it stops NFC in `close()` and when the app pauses.

  Makes T126 pass.
- [x] T128 [P] [US1] Widgets:
  - `lib/features/ciro_fuel/presentation/widgets/low_balance_hint.dart`: no balance for drivers; the balance for the owner's own car;
  - `lib/features/ciro_fuel/presentation/widgets/session_summary_card.dart`: car photo, brand, model, plate and fuel type, and station name and address (FR-012).
- [x] T129 [US1] Start page `lib/features/ciro_fuel/presentation/pages/start/fuel_start_page.dart`:
  - the four steps and the partner-station reminder (FR-010);
  - "Tap the car tag" when NFC is enabled;
  - **Scan car QR code**, plus **Open NFC settings** on Android when NFC is off (FR-015);
  - the location explanation with a Settings link;
  - every error through `FuelErrorText`;
  - provides `ParentWalletCubit` (family_allowance, presentation) and forwards its balance to `FuelStartCubit.setOwnerBalance` with a `BlocListener`; no other logic;
  - on success, the summary card, then on to `fuelSession`.
- [x] T130 [US1] QR page `lib/features/ciro_fuel/presentation/pages/start/fuel_qr_scan_page.dart`:
  - `MobileScanner(formats: [BarcodeFormat.qrCode], detectionSpeed: noDuplicates)`, behind an injectable scanner-widget builder so tests can replace it;
  - it stops on the first valid payload (`car_qr_payload.dart`);
  - an invalid payload shows `fuel.start.qr_not_ciro` and scanning continues;
  - there is no text input.
- [x] T131 [P] [US1] Widget test for **step 1 (start)** in `test/features/ciro_fuel/presentation/pages/fuel_start_page_test.dart`, with a mocked `FuelStartCubit`:
  - the four steps show;
  - the tap prompt shows when NFC is enabled;
  - QR plus Open NFC settings when disabled, and QR only when unsupported;
  - each error code shows its `fuel.errors` text;
  - location denied shows the Settings link;
  - the summary card shows on success;
  - the page lays out in Arabic RTL.
- [x] T132 [P] [US1] Widget test for **step 1 (QR start)** in `test/features/ciro_fuel/presentation/pages/fuel_qr_scan_page_test.dart`, with a fake scanner:
  - an invalid payload shows "not a Ciro Fuel car code";
  - a valid payload pops with the id;
  - there is no `TextField`.

### 4.4 Session host, resume, expiry and close

- [x] T133 [P] [US1] `FuelSessionCubit` test in `test/features/ciro_fuel/presentation/bloc/fuel_session_cubit_test.dart`:
  - it follows `FuelSessionRepository.watchSession(id)` and calls `refreshSession(id)` on open; it never takes state straight from an API result (constitution III);
  - it resumes from the cached `fuel_active_session`, then the refresh;
  - each status maps to its step: `nfc-scanned` → dashboard before; `dashboard-before-fueling` → fuel to ask, then pump; `pump-reading-captured` → dashboard after; `dashboard-after-fueling` → finishing; `accepted` / `rejected` → result; `expired` / `canceled` / 410 → expired;
  - 404 clears the session and goes home;
  - offline on resume shows the cached step, marked offline;
  - `stepOutOfOrder` from a step → reload;
  - the advisory countdown is `updatedAt + 30 min − now`;
  - the finished steps are listed.
- [x] T134 [US1] `FuelSessionCubit` (`@injectable`) in `lib/features/ciro_fuel/presentation/bloc/fuel_session_cubit.dart`. Makes T133 pass.
- [x] T135 [P] [US1] Close and expiry:
  - `lib/features/ciro_fuel/presentation/widgets/close_session_dialog.dart` (FR-057): the session stays open for up to 30 minutes after the last step, and until then nobody else can start this car;
  - `lib/features/ciro_fuel/presentation/pages/session/session_expired_view.dart` (FR-054): tap the tag, or scan the QR code, to start again.
- [x] T136 [US1] Step host `lib/features/ciro_fuel/presentation/pages/session/fuel_session_page.dart`:
  - one route for the whole session, with `FlowHeader` and `StepProgress` (done steps);
  - `PopScope` opens `CloseSessionDialog`;
  - it switches between the dashboard capture view, fuel to ask, the pump capture view, dashboard after, the result and expired;
  - it creates a capture Cubit per step and closes it when the step changes.
- [x] T137 [P] [US1] Widget tests for **expiry and close** in `test/features/ciro_fuel/presentation/pages/session_expired_view_test.dart` and `test/features/ciro_fuel/presentation/widgets/close_session_dialog_test.dart`:
  - the FR-054 and FR-057 wording in en and ar;
  - confirming Close returns to Fuel home; cancelling stays in the session.

### 4.5 Steps sent to the server

- [x] T138 [P] [US1] Add submit cases to `test/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit_test.dart` and `test/features/ciro_fuel/presentation/bloc/pump_capture_cubit_test.dart`:
  - Continue → sending; on success the evidence is deleted and `FuelSessionCubit` is told;
  - **offline** → `Locked` with `submit: failed(offline)`, the values and photo kept, and Continue works again. Nothing is retried or queued (FR-006, SC-011);
  - **409** → the session reloads; **410** → expired;
  - `imageRejected` → error text with Rescan;
  - pump warnings come from `PumpChecks` (car fuel type, tank, station, prices) and are put in `Locked.warnings`;
  - a price or total that isn't whole halalas counts as a misread, and Rescan is needed;
  - dashboard after: Continue stays disabled until a gauge is picked;
  - dashboard after: the odometer-drop warning shows when after < before (FR-046);
  - dashboard after: Continue sends the step, then `complete`;
  - if `complete` fails → **Finish** shows, and it calls `complete` only.
- [x] T139 [US1] Implement `submit()` and `pickGauge(p)` in `lib/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart`:
  - before: `StepRequestBuilder` with the readings and QR value;
  - after: `GaugePosition.levelMl(car tank)`, then `complete`;
  - the Finish retry.

  Makes the dashboard part of T138 pass.
- [x] T140 [US1] Implement `submit()` and the warnings in `lib/features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart`. The car's fuel type is always sent (FR-041, FR-042, FR-043). Makes the pump part of T138 pass.
- [x] T141 [P] [US1] Step widgets in `lib/features/ciro_fuel/presentation/widgets/`:
  - `pump_warning_list.dart`: each warning says the payment will probably be rejected and suggests Rescan; none blocks;
  - `gauge_picker.dart`: empty, ¼, ½, ¾ and full, none preselected, with the liters next to the choice.
- [x] T142 [P] [US1] Fuel-to-ask view `lib/features/ciro_fuel/presentation/pages/session/fuel_to_ask_view.dart` (FR-037): the car's fuel type, its published price per liter from `StationsRepository`, and a reminder to keep the pump display readable. Continue opens the pump camera.
- [x] T143 [P] [US1] Widget test for **step 2 (dashboard before)** in `test/features/ciro_fuel/presentation/pages/dashboard_capture_view_test.dart`:
  - the scanning chips;
  - `Locked` shows the odometer and D.T.E. read-only, with Rescan and Continue;
  - an offline send shows "needs a connection" and keeps the values;
  - the permission-denied view;
  - tips after one failed attempt.
- [x] T144 [P] [US1] Widget test for **step 3a (fuel to ask)** in `test/features/ciro_fuel/presentation/pages/fuel_to_ask_view_test.dart`:
  - the fuel type and the price in SAR with 2 decimals, in en and ar;
  - prices unavailable → an error with Retry.
- [x] T145 [P] [US1] Widget test for **step 3b (pump display)** in `test/features/ciro_fuel/presentation/pages/pump_capture_view_test.dart`:
  - the three values and the fuel type are read-only;
  - each warning's text shows;
  - Continue stays enabled when there are warnings;
  - there is no `TextField`.
- [x] T146 [P] [US1] Widget test for **step 4 (dashboard after)** in `test/features/ciro_fuel/presentation/pages/dashboard_after_view_test.dart` (the dashboard capture view in `after` mode):
  - the gauge starts with nothing selected, and Continue stays disabled until a pick;
  - ¾ of a 60 L tank shows 45.000 L;
  - the odometer-drop warning shows;
  - **Finish** shows after a failed `complete`.

### 4.6 Result and payment status

- [x] T147 [P] [US1] `FuelResultCubit` test in `test/features/ciro_fuel/presentation/bloc/fuel_result_cubit_test.dart` (`fake_async`):
  - the status shown comes from `watchSession(id)`; each poll calls `refreshSession(id)`, which writes to the cache, and the Cubit never emits a poll result directly (constitution III);
  - offline, it keeps showing the last cached status;
  - accepted shows the transaction and polls until completed, failed or canceled, then stops;
  - no two polls are more than 8 s apart while the screen is in the foreground (SC-009);
  - a status with a lower weight is ignored;
  - polling pauses in the background and polls once at once on resume;
  - no `fuelTransaction` yet (before B-02) → the decision only, with no polling;
  - rejected → the reasons, with no polling;
  - failed with `insufficient_balance` → the wallet-empty flag;
  - `close()` stops the poller.
- [x] T148 [US1] `FuelResultCubit` (`@injectable`) in `lib/features/ciro_fuel/presentation/bloc/fuel_result_cubit.dart`, with `FuelSessionRepository` and `BackoffPoller`. It renders from `watchSession(id)`, and the poller only triggers `refreshSession(id)`. Makes T147 pass.
- [x] T149 [P] [US1] Result widgets in `lib/features/ciro_fuel/presentation/widgets/`:
  - `payment_status_chip.dart`: the FR-051 labels (Waiting to pay, Paying, Paid, Payment failed, Canceled);
  - `rejection_reason_text.dart`: the FR-053 messages, filled with the fuel type, liters, tank, price, published price and calculated total.
- [x] T150 [US1] Result view `lib/features/ciro_fuel/presentation/pages/session/fuel_result_view.dart`:
  - **accepted**: car, station, fuel type, liters, price per liter, total charged, date and time, "Paid from the owner's Ciro wallet" and the live status chip. It says "Paid" only once the status is completed;
  - **rejected**: every reason; no payment was made; pay the station another way; **Start again**, with its note about the pump display (FR-052);
  - **payment failed**: as rejected, plus "the owner's wallet didn't have enough money" when the reason is `insufficient_balance` (FR-055);
  - liters use the data-model §3.4 display rule (`liters_display.dart`);
  - Start again opens `fuelStart`; there is also Back to home;
  - the active-session row is released (`releaseSession`) when the driver leaves the result screen, or when the payment reaches a terminal status. The resume banner hides as soon as the session status is final (T152).
- [x] T151 [P] [US1] Widget test for the **result step** in `test/features/ciro_fuel/presentation/pages/fuel_result_view_test.dart`:
  - each payment status label, and never "Paid" before completed;
  - all five rejection reasons, with their values;
  - payment failed, with and without `insufficient_balance`;
  - Start again shows for rejected and for failed;
  - en and ar.

### 4.7 Fuel home (minimal), routes and translations

- [x] T152 [P] [US1] `FuelHomeCubit` test (US1 part) in `test/features/ciro_fuel/presentation/bloc/fuel_home_cubit_test.dart`:
  - Start fueling is always available;
  - an open `fuel_active_session` shows the "continue your session" banner;
  - a final or expired session hides it.
- [x] T153 [US1] `FuelHomeCubit` (`@injectable`, US1 part) in `lib/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart`, and `lib/features/ciro_fuel/presentation/pages/fuel_home_page.dart` with Start fueling and the resume banner. It replaces the T014 placeholder. Makes T152 pass.
- [x] T154 [P] [US1] Widget test (US1 part) in `test/features/ciro_fuel/presentation/pages/fuel_home_page_test.dart`: the Start fueling button, and the banner opens `fuelSession` with the stored id.
- [x] T155 [US1] In `lib/core/routing/app_router.dart`, register `fuelStart`, `fuelStartQr`, `fuelSession` (`/wallet/fuel/session/:sessionId`) and `fuelSmartCameraLab` (only with `kDevTools`), each page with its Cubit from `getIt`.
- [x] T156 [P] [US1] Add `fuel.home.*` (Start fueling, resume banner), `fuel.start.*`, `fuel.session.*`, `fuel.result.*`, `fuel.reasons.*` and `fuel.payment_status.*` to `assets/translations/en.json` and `assets/translations/ar.json`. T013 must still pass.
- [x] T157 [US1] Add a **Read tag** button to `lib/features/ciro_fuel/presentation/pages/dev/smart_camera_lab_page.dart`. It shows the `NfcCarTagReader` UID so admins can pair tags (quickstart §2.2).
- [ ] T158 [US1] US1 exit:
  - regenerate `lib/core/di/injection.config.dart`;
  - `flutter analyze` and `flutter test test/features/ciro_fuel test/core` pass;
  - steps 1–12 of `specs/027-ciro-fuel/quickstart.md` §4 pass on a device against the Phase 3 backend, in en and ar;
  - measure SC-001, SC-008, SC-009 and SC-011.

**Checkpoint**: US1 works end to end and is the MVP. It can be demoed with a seeded car and station.

---

## Phase 5: Backend for User Story 2 (P2)

**Purpose**: B-03 (auth and ownership on every fuel route), B-17 (ownership category on the car) and B-18 (plate key, duplicate 409, tank ≥ 1, delete guard and soft delete). The app already sends the Bearer token and matching ids, so B-03 needs no app change.

- [x] T159 [P] [US2] B-03 tests in `../ciro-app-backend-local/src/modules/ciro-fuel/{cars/cars,car-ownerships/car-ownerships,owner-drivers/owner-drivers,driver-invitations/driver-invitations,ciro-fuel-transactions/ciro-fuel-transactions,stations/stations,fuel-prices/fuel-prices}.controller.spec.ts`:
  - no JWT → 401;
  - an `:ownerId` or body `owner` that isn't the JWT user → 403;
  - a car can be read by its owner and its drivers;
  - admin writes need `x-admin-key`.
- [x] T160 [P] [US2] B-17 and B-18 tests in `../ciro-app-backend-local/src/modules/ciro-fuel/cars/cars.service.spec.ts`:
  - `ownershipCategory` is an enum with default `private`;
  - a duplicate plate, including the Arabic form of a Latin plate → 409 `FUEL_PLATE_TAKEN`;
  - `tankCapacity` below 1 → 400;
  - deleting during an open session → 409 `FUEL_CAR_SESSION_ACTIVE`;
  - delete sets `deletedAt` and `isActive: false`, and the car still resolves for history.
- [x] T161 [US2] B-03:
  - add `JwtAuthGuard` to the cars, car-ownerships, owner-drivers, driver-invitations, ciro-fuel-transactions, stations and fuel-prices controllers under `../ciro-app-backend-local/src/modules/ciro-fuel/`;
  - add ownership checks in their services: the actor is `req.user.userId`, `:ownerId` must match it, and a car can be read by its owner or drivers;
  - put `AdminKeyGuard` on `POST/PUT/DELETE /stations`, `PUT /fuel-prices` and `PUT /cars/admin/:id`.
- [x] T162 [P] [US2] B-17: add `ownershipCategory` (enum from `cars/enum/ownership-category.enum.ts`, default `private`) to `../ciro-app-backend-local/src/modules/ciro-fuel/cars/schemas/car.schema.ts`, `cars/dto/create-car.dto.ts`, `cars/dto/update-car.dto.ts`, `cars/interface/car-response.dto.ts` and `cars/mapper/car.mapper.ts`.
- [x] T163 [US2] B-18:
  - in `../ciro-app-backend-local/src/modules/ciro-fuel/cars/schemas/car.schema.ts`, add `plateKey` (Arabic letters mapped to Latin and Arabic-Indic digits to ASCII, with a unique index), `tankCapacity` minimum 1, and `deletedAt`; set the same minimum in `cars/dto/create-car.dto.ts`;
  - in `cars/cars.service.ts` and `cars/cars.repository.ts`: Mongo error 11000 on `plateKey` → 409 `FUEL_PLATE_TAKEN`; refuse delete during an open session; soft delete with `deletedAt` and `isActive: false`, hidden from lists;
  - backfill `plateKey` for existing cars, once at startup, from `cars/cars.module.ts`.
- [x] T164 [US2] Backend US2 exit:
  - add e2e cases to `../ciro-app-backend-local/test/ciro-fuel.e2e-spec.ts`: 401, 403, duplicate plate 409, and the delete guard;
  - the US1 e2e cases still pass with the app's ids;
  - `npm test` passes.

---

## Phase 6: User Story 2 — Owner adds and manages cars (Priority: P2)

**Goal**: the owner home shows the wallet (with top-up) and the owner's cars. The owner can add, edit and delete a car, and set its category.

**Independent test** (spec US2): as a new owner, add a car (no photo since A-4; optionally with its scanned tag, FR-069) and see it on the home and detail screens. Change its category and tank capacity. Try a duplicate plate and an invalid plate, then delete the car.

### Tests

- [x] T165 [P] [US2] Model tests:
  - `test/features/ciro_fuel/data/models/car_ownership_and_upload_model_test.dart`: the `CarOwnershipResponseDto` list (with several per car, the newest `updatedAt` wins), and `DELETE /car-ownerships/:id` returning the record or `null`; the `POST /chat/upload` response URL (parsed like `ChatRemoteDataSource.uploadFile`); the `GET /cars/owner/:ownerId` list;
  - `test/features/ciro_fuel/data/models/top_up_model_test.dart`: the checkout response in each status, `redirectUrl` `null`, `GET /ciro-fuel-payment/:id`, and a 502 body carrying `paymentId`.
- [x] T166 [P] [US2] Rule tests:
  - `test/features/ciro_fuel/domain/rules/plate_rules_test.dart`: Latin `ABD1234`; `abd 1234` → upper-case; Arabic `أبد١٢٣٤` and `أبد1234`; an invalid letter (C, F, I, M, O, P, Q, W, Y); 0 or 5 digits; mixed scripts → the mixed-script error; spaces ignored;
  - `test/features/ciro_fuel/domain/rules/car_input_rules_test.dart`: tank more than 0 and at most 300 L, up to 3 decimals, Arabic-Indic digits; km a whole number from 0 to 1,999,999.
- [x] T167 [P] [US2] Cars repository test in `test/features/ciro_fuel/data/repositories/cars_repository_impl_test.dart`:
  - owner cars flow network → `fuel_cars` (relation owner) → stream;
  - offline → the cache with `lastSynced`, and every write returns `offline`;
  - a successful create, update or delete refreshes the cache;
  - **403** → `forbidden`; **404** → `notFound`;
  - **409** `FUEL_PLATE_TAKEN` → `plateTaken`; **409** `FUEL_CAR_SESSION_ACTIVE` on delete → `carBusy`;
  - a duplicate plate before B-18 (500) → `unknown`;
  - the category comes from car-ownerships until the car carries `ownershipCategory`, then from the car.
- [x] T168 [P] [US2] Top-up repository test in `test/features/ciro_fuel/data/repositories/top_up_repository_impl_test.dart`:
  - the `Idempotency-Key` header is sent and reused on a retry;
  - 400 email → `checkoutEmailRequired`; 400 name or phone → `checkoutProfileIncomplete`;
  - **409** different amount → a new key; **409** in progress → wait, then retry with the same key;
  - 502 with `paymentId` → `checkoutUncertain`, carrying the id; 502 without it, or 503 → `checkoutUnavailable`;
  - **404** on the status → `notFound`;
  - offline → `offline`.
- [x] T169 [P] [US2] Cubit tests in `test/features/ciro_fuel/presentation/bloc/`:
  - `fuel_home_cubit_test.dart` (owner part): the wallet from `ParentWalletCubit`, the cars, the empty state, offline with "last updated", error with Retry, and both sections when the user owns and drives;
  - `car_form_cubit_test.dart`: per-field validation; ~~photo pick → upload → URL~~ (removed by A-4, T256); save only online; `plateTaken` keeps the input; the offline message; edit pre-fills the form;
  - `car_detail_cubit_test.dart`: the fields, the no-tag message, a category change, delete after confirmation, delete while offline;
  - `fuel_top_up_cubit_test.dart`: amount from 10 to 10,000 SAR; creating → paying only for an `https` `*.edfapay.com` redirect; the email retry keeps the key; 502 → confirming; the return URL or a close → confirming; completed → wallet refreshed → done; failed; still pending after 3 minutes; the poller stops in `close()`.

### Implementation

- [x] T170 [P] [US2] Entities `lib/features/ciro_fuel/domain/entities/car_draft.dart` and `lib/features/ciro_fuel/domain/entities/top_up.dart` (`TopUpCheckout`).
- [x] T171 [P] [US2] Rules `lib/features/ciro_fuel/domain/rules/plate_rules.dart` and `lib/features/ciro_fuel/domain/rules/car_input_rules.dart` (data-model §4). Makes T166 pass.
- [x] T172 [P] [US2] Models `lib/features/ciro_fuel/data/models/car_ownership_model.dart` and `lib/features/ciro_fuel/data/models/top_up_checkout_model.dart`. Makes T165 pass.
- [x] T173 [US2] Extend `lib/features/ciro_fuel/data/datasources/cars_remote_data_source.dart`:
  - `GET /cars/owner/:ownerId`;
  - `POST /cars` with `owner` = the signed-in user id;
  - `PUT /cars/:id`, never sending `owner`;
  - `DELETE /cars/:id`;
  - `POST /chat/upload` (multipart `file` → URL);
  - list, create and patch `/car-ownerships` (R24).
- [x] T174 [P] [US2] `TopUpRemoteDataSource` in `lib/features/ciro_fuel/data/datasources/top_up_remote_data_source.dart`: `POST /ciro-fuel-payment/checkout`, with the `Idempotency-Key` from `lib/core/services/idempotency_key_service.dart`, and `GET /ciro-fuel-payment/:paymentId`.
- [x] T175 [US2] Repositories:
  - `lib/features/ciro_fuel/domain/repositories/cars_repository.dart` and `lib/features/ciro_fuel/data/repositories/cars_repository_impl.dart`;
  - `lib/features/ciro_fuel/domain/repositories/top_up_repository.dart` and `lib/features/ciro_fuel/data/repositories/top_up_repository_impl.dart`.

  Makes T167 and T168 pass.
- [x] T176 [US2] Owner section of the home (FR-060, FR-002, FR-005):
  - `lib/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart`: the cars stream, role sections and the offline label;
  - `lib/features/ciro_fuel/presentation/pages/fuel_home_page.dart`: `ParentBalanceCard` from family_allowance (hidden until tapped), **Top up**, a row of car tiles, **Add car**, an empty state explaining Ciro Fuel, `LastUpdatedLabel` offline, and error with Retry.

  If US1 wasn't built first, create these two files here.
- [x] T177 [P] [US2] `CarTile` in `lib/features/ciro_fuel/presentation/widgets/car_tile.dart`: photo, brand, model, plate, and a "no tag" badge.
- [x] T178 [P] [US2] `CarFormCubit` in `lib/features/ciro_fuel/presentation/bloc/car_form_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/cars/car_form_page.dart`, for add and edit:
  - `image_picker` from the camera or gallery (`maxWidth: 1600`, `imageQuality: 85`);
  - pickers for vehicle category, fuel type and ownership category;
  - the plate help text and the mixed-script message;
  - Save stays disabled until every required field is valid (FR-061; the photo was removed by A-4, T256), and while sending;
  - the "needs a connection" message.
- [x] T179 [P] [US2] `CarDetailCubit` in `lib/features/ciro_fuel/presentation/bloc/car_detail_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/cars/car_detail_page.dart`:
  - every field, and the category with a Change action;
  - whether a tag is paired, or "can't be fueled until Ciro pairs a tag";
  - Edit and Delete for the owner only; drivers see it read-only (FR-068);
  - the delete confirmation says its drivers lose access and the history stays (FR-065).
- [x] T180 [P] [US2] Top-up flow (R22):
  - `FuelTopUpCubit` in `lib/features/ciro_fuel/presentation/bloc/fuel_top_up_cubit.dart`;
  - `lib/features/ciro_fuel/presentation/pages/top_up/fuel_top_up_page.dart`: `WalletNumpad` from `lib/features/payment/presentation/widgets/wallet_numpad.dart`, the email prompt and the result states;
  - `lib/features/ciro_fuel/presentation/pages/top_up/fuel_checkout_webview_page.dart`: `webview_flutter`; the host and a lock icon in the app bar; a `NavigationDelegate` that sends non-`http(s)` links to `url_launcher` (external); it closes on `AppConstants.fuelCheckoutReturnUrlPrefixes`, and the user can close it at any time.
- [x] T181 [P] [US2] Widget tests in `test/features/ciro_fuel/presentation/pages/`:
  - `fuel_home_page_owner_test.dart`: empty, populated, offline and error states; the balance hidden until tapped;
  - `car_form_page_test.dart`: the plate help, the mixed-script message, and "already registered" keeping the input. Save is disabled with a tank capacity of 0, above 300 L, or with more than 3 decimals; it is enabled once every required field is valid;
  - `car_detail_page_test.dart`: the no-tag message, the delete dialog text, read-only for drivers;
  - `fuel_top_up_page_test.dart`: the amount limits, the email prompt and the still-pending message.
- [x] T182 [US2] Add **Top up** (→ `fuelTopUp`) to the own-car low-balance hint in `lib/features/ciro_fuel/presentation/widgets/low_balance_hint.dart` (FR-016 MAY).
- [x] T183 [US2] Register `fuelCarNew`, `fuelCarDetail`, `fuelCarEdit` and `fuelTopUp` in `lib/core/routing/app_router.dart`. Add `fuel.home.owner.*`, `fuel.cars.*` and `fuel.top_up.*` to `assets/translations/en.json` and `assets/translations/ar.json`. Regenerate DI.
- [ ] T184 [US2] US2 exit:
  - `flutter analyze` and `flutter test test/features/ciro_fuel` pass;
  - `specs/027-ciro-fuel/quickstart.md` §5 passes on a device;
  - SC-010: a car is added in under 2 minutes;
  - the duplicate-plate message shows (after B-18);
  - a sandbox EdfaPay top-up works, including killing and reopening the app, and a double tap makes only one checkout.

---

## Phase 7: Backend for User Story 3 (P3)

**Purpose**: B-05 (cars I drive), B-06 (my invitations), B-07 (remove a driver from one car) and B-08 (invitation rules). **Blocking for US3.**

- [x] T185 [P] [US3] Tests:
  - `../ciro-app-backend-local/src/modules/ciro-fuel/cars/cars.service.spec.ts`: B-05 returns only active, not-deleted cars, with the owner populated; B-07 removes the driver from `car.drivers`, and from `owner-drivers` only when they drive no other car of this owner; 404 when they aren't a driver; a session start afterwards → 403;
  - `../ciro-app-backend-local/src/modules/ciro-fuel/driver-invitations/driver-invitations.service.spec.ts`: B-06 received and sent lists are populated and filtered by the JWT user; B-08: the sender must own the car, the driver isn't the owner and isn't already a driver, a second `sent` invitation → 409 `FUEL_INVITE_EXISTS`, a re-invite after a rejection is allowed, and only the invited driver can accept or reject.
- [x] T186 [US3] B-05: `GET /cars/driving` (JWT, declared before `/cars/:id`), returning `PopulatedCarResponseDto[]`, in `../ciro-app-backend-local/src/modules/ciro-fuel/cars/cars.controller.ts`, `cars.service.ts` and `cars.repository.ts`.
- [x] T187 [US3] B-07: `DELETE /cars/:carId/drivers/:driverId` (JWT, owner only) in `../ciro-app-backend-local/src/modules/ciro-fuel/cars/cars.controller.ts` and `cars.service.ts`. When the driver drives no other car of this owner, also remove them through `../ciro-app-backend-local/src/modules/ciro-fuel/owner-drivers/owner-drivers.service.ts`.
- [x] T188 [P] [US3] B-06: `GET /driver-invitations/received` and `/sent` (JWT, declared before `/:id`) in `../ciro-app-backend-local/src/modules/ciro-fuel/driver-invitations/driver-invitations.controller.ts`, `driver-invitations.service.ts` and `driver-invitations.repository.ts`, with a populated DTO in `interface/driver-invitation-response.dto.ts` and `mapper/driver-invitation.mapper.ts`.
- [x] T189 [US3] B-08:
  - put the rules in `../ciro-app-backend-local/src/modules/ciro-fuel/driver-invitations/driver-invitations.service.ts`;
  - in `schemas/driver-invitation.schema.ts`, replace the `{owner, driver, car}` unique index with a partial unique index on `status: "sent"`, and drop the old index at startup;
  - use `FUEL_INVITE_EXISTS` from `fuel-error-codes.ts`.
- [x] T190 [US3] Backend US3 exit: e2e cases in `../ciro-app-backend-local/test/ciro-fuel.e2e-spec.ts`:
  - invite → accept → the car is in the driving list → a session start works → remove → a session start → 403;
  - reject → re-invite.

---

## Phase 8: User Story 3 — Owner invites drivers; drivers accept or reject (Priority: P3)

**Goal**: the owner invites a Ciro contact to a car. The contact accepts or rejects. Accepted drivers see the car under "My cars" and can fuel it. The owner can remove a driver.

**Independent test** (spec US3): with two users, invite the second, accept, and check "My cars". The second user's tag tap works. Remove them; the next tap is refused. Repeat with a rejection.

### Tests

- [x] T191 [P] [US3] Model tests in `test/features/ciro_fuel/data/models/drivers_model_test.dart`:
  - `DriverInvitationResponseDto` (the `POST` result and `GET /:id`);
  - accept and reject (`data: null`);
  - `PopulatedDriverInvitationResponseDto` for `/received` (owner populated) and `/sent` (driver populated);
  - `OwnerDriversResponseDto`, where 404 "Owner drivers not found" → an empty list;
  - `PopulatedCarResponseDto` from `/cars/driving` (owner name and avatar, relation driver);
  - the B-07 response (`CarResponseDto`).
- [x] T192 [P] [US3] Drivers repository test in `test/features/ciro_fuel/data/repositories/drivers_repository_impl_test.dart`:
  - invite: **409** → `inviteExists`; **403** → `forbidden`; **404** → `notFound`;
  - accept or reject: **409** "already accepted|rejected" → `inviteAnswered`, and the invitation is refreshed;
  - remove driver: **404** → `notFound`;
  - every write offline → `offline`;
  - received and sent lists are cached in `fuel_invitations`, people in `fuel_people`;
  - driving cars are cached in `fuel_cars` with relation driver;
  - the repository never calls `GET /driver-invitations`.
- [x] T193 [P] [US3] Cubit tests in `test/features/ciro_fuel/presentation/bloc/`:
  - `invite_driver_cubit_test.dart`: contacts from `ContactsService.syncContacts()`; the owner, current drivers and people already invited are hidden; send is online-only; the `inviteExists` message;
  - `invitations_cubit_test.dart`: the pending list; accept → the car appears in My cars; reject; offline;
  - extend `car_detail_cubit_test.dart`: drivers and invitations with their status; remove after confirmation;
  - extend `fuel_home_cubit_test.dart`: My cars for drivers, pending invitations, and the drivers row for owners.

### Implementation

- [x] T194 [P] [US3] Types and errors:
  - entity `lib/features/ciro_fuel/domain/entities/driver_invitation.dart`;
  - models `lib/features/ciro_fuel/data/models/driver_invitation_model.dart` and `lib/features/ciro_fuel/data/models/owner_drivers_model.dart`;
  - add `inviteAnswered` to `lib/features/ciro_fuel/domain/entities/fuel_failure.dart`, `lib/features/ciro_fuel/data/datasources/fuel_error_messages.dart` and `lib/features/ciro_fuel/data/datasources/fuel_error_mapper.dart`, and its `fuel.errors` key.

  Makes T191 pass.
- [x] T195 [US3] Remote data sources:
  - `DriversRemoteDataSource` in `lib/features/ciro_fuel/data/datasources/drivers_remote_data_source.dart`: `POST /driver-invitations {owner, driver, car}`, `PUT /:id/accept` and `/reject`, `DELETE /:id`, `GET /received`, `GET /sent`, `GET /owner-drivers/owner/:ownerId` and `DELETE /cars/:carId/drivers/:driverId`;
  - `getDrivingCars()` (`GET /cars/driving`) in `lib/features/ciro_fuel/data/datasources/cars_remote_data_source.dart`.
- [x] T196 [US3] Repositories:
  - `lib/features/ciro_fuel/domain/repositories/drivers_repository.dart` and `lib/features/ciro_fuel/data/repositories/drivers_repository_impl.dart`;
  - driving cars in `lib/features/ciro_fuel/data/repositories/cars_repository_impl.dart`.

  Makes T192 pass.
- [x] T197 [P] [US3] `InviteDriverCubit` in `lib/features/ciro_fuel/presentation/bloc/invite_driver_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/cars/invite_driver_page.dart`: a contact picker with search (R26).
- [x] T198 [P] [US3] `InvitationsCubit` in `lib/features/ciro_fuel/presentation/bloc/invitations_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/driver/invitations_page.dart`: the owner's name and photo, the car's photo, brand, model and plate, and **Accept** / **Reject** (FR-072).
- [x] T199 [US3] Owner view of drivers (FR-071, FR-074):
  - in `lib/features/ciro_fuel/presentation/bloc/car_detail_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/cars/car_detail_page.dart`: drivers and invitations with their status, **Invite driver**, and remove after a confirmation;
  - `DriverTile` in `lib/features/ciro_fuel/presentation/widgets/driver_tile.dart`, which shows the categories of the cars the driver drives (design D-6).
- [x] T200 [US3] Fuel home in `lib/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/fuel_home_page.dart`:
  - "My cars" with the owner's name and each car's photo, brand, model, plate and fuel type (FR-075);
  - an entry for pending invitations;
  - a drivers row for owners (FR-060).
- [x] T201 [US3] Start header for drivers: in `lib/features/ciro_fuel/data/repositories/fuel_session_repository_impl.dart`, look the car up in `fuel_cars` (relation driver) before `GET /cars/:id`.
- [x] T202 [P] [US3] Widget tests in `test/features/ciro_fuel/presentation/pages/`:
  - `invite_driver_page_test.dart`: hidden picks and the invite-exists message;
  - `invitations_page_test.dart`: the Accept and Reject buttons;
  - `car_detail_drivers_test.dart`: driver statuses and the remove confirmation.
- [x] T203 [US3] Register `fuelCarInvite` and `fuelInvitations` in `lib/core/routing/app_router.dart`. Add `fuel.drivers.*` and `fuel.invitations.*` to `assets/translations/en.json` and `assets/translations/ar.json`. Regenerate DI.
- [ ] T204 [US3] US3 exit: the two-phone script in `specs/027-ciro-fuel/quickstart.md` §6 passes:
  - invite → accept → the car is in My cars → a tag tap works → remove → a tag tap is refused (`notDriverOfCar`);
  - reject → re-invite.

---

## Phase 9: Backend for User Story 4 (P4)

**Purpose**: B-16, the populated transaction detail, and the owner's read access to sessions and evidence. **Blocking for US4.** B-04 was done in Phase 3.

- [x] T205 [P] [US4] Tests:
  - `../ciro-app-backend-local/src/modules/ciro-fuel/ciro-fuel-transactions/ciro-fuel-transactions.service.spec.ts`: the detail has the car summary, driver, station `{id, name, address}`, `unitPrice`, `readings`, the skipped and owner-entered flags, and the evidence booleans;
  - `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/payment-verifications.service.spec.ts`: the car owner (`carOwnerIdSnapshot`) can read the session and its images; other users get 404.
- [x] T206 [US4] B-16:
  - populate `GET /ciro-fuel-transactions/:id` in `../ciro-app-backend-local/src/modules/ciro-fuel/ciro-fuel-transactions/ciro-fuel-transactions.controller.ts`, `ciro-fuel-transactions.service.ts`, `interface/ciro-fuel-transaction-response.dto.ts` (a detail DTO) and `mapper/ciro-fuel-transaction.mapper.ts`;
  - let the owner read sessions through `findByIdForDriverOrOwner` in `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/payment-verifications.service.ts`, used by `GET :id` and `GET :id/images/:type` in the controller.
- [x] T207 [US4] Backend US4 exit: an e2e case in `../ciro-app-backend-local/test/ciro-fuel.e2e-spec.ts` where the owner reads a driver's evidence images (JPEG) and the populated detail.

---

## Phase 10: User Story 4 — History, fuel prices and partner stations (Priority: P4)

**Goal**:
- owners see all transactions, newest first, with filters, a detail screen with three evidence photos, and this month's totals;
- anyone can check prices and partner stations.

**Independent test** (spec US4): after one accepted and one failed fueling:
- both show in the history with the right status;
- each detail shows its three photos;
- the totals count completed payments only;
- the filters work.

Prices and stations match the backend.

### Tests

- [x] T208 [P] [US4] Model tests in `test/features/ciro_fuel/data/models/fuel_transaction_model_test.dart`:
  - the list DTO (§7.1) in every status, with `failureReason` present and absent;
  - an unknown status → `null`;
  - `amountPaid` → halalas and `amountRefueled` → ml;
  - the B-16 detail DTO (car, driver, station, `unitPrice`, `readings`, flags, evidence);
  - a detail from before B-16 (ids only).
- [x] T209 [P] [US4] Transactions repository test in `test/features/ciro_fuel/data/repositories/fuel_transactions_repository_impl_test.dart`:
  - newest first;
  - filters for car, driver, month (Asia/Riyadh month boundaries) and a status set, alone and combined;
  - monthly totals count completed payments only;
  - offline → the cache;
  - **403** → `forbidden`; **404** → `notFound`.
- [x] T210 [P] [US4] Cubit tests in `test/features/ciro_fuel/presentation/bloc/`:
  - `fuel_transactions_cubit_test.dart`: the filters, Clear all, a `carId` filter that can be removed, and the "no match" state;
  - `fuel_transaction_detail_cubit_test.dart`: the detail, whether evidence is available, and the skipped and owner-entered labels;
  - `fuel_prices_cubit_test.dart`: the five types, "last updated", and `pricesUnavailable`;
  - `stations_cubit_test.dart`: active stations only; nearest first with distances when location is allowed; by name when it isn't;
  - extend `fuel_home_cubit_test.dart`: the monthly totals and the 3 most recent transactions.

### Implementation

- [x] T211 [P] [US4] Entities `FuelTransaction`, `FuelTransactionDetail`, `TransactionFilter` and `MonthlyTotals` in `lib/features/ciro_fuel/domain/entities/fuel_transaction.dart`.
- [x] T212 [P] [US4] `FuelTransactionModel` (list and detail; cache rows with `detail_json`) in `lib/features/ciro_fuel/data/models/fuel_transaction_model.dart`. Makes T208 pass.
- [x] T213 [US4] Data:
  - `TransactionsRemoteDataSource` in `lib/features/ciro_fuel/data/datasources/transactions_remote_data_source.dart`: `GET /ciro-fuel-transactions/owner/:ownerId` and `GET /:id`;
  - `lib/features/ciro_fuel/domain/repositories/fuel_transactions_repository.dart` and `lib/features/ciro_fuel/data/repositories/fuel_transactions_repository_impl.dart`: sorting, filters and totals on the phone; until B-16, names are joined from `fuel_cars`, `fuel_stations` and `fuel_people`.

  Makes T209 pass.
- [x] T214 [P] [US4] Evidence images:
  - `EvidenceImage` in `lib/features/ciro_fuel/presentation/widgets/evidence_image.dart`: `CachedNetworkImage` with `FuelEvidenceCacheManager`, at `UrlUtils.resolveMediaUrl('/payment-verification/$id/images/$type')`;
  - `lib/features/ciro_fuel/presentation/pages/history/evidence_viewer_page.dart`: full screen with zoom.
- [x] T215 [P] [US4] `FuelTransactionsCubit` in `lib/features/ciro_fuel/presentation/bloc/fuel_transactions_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/history/fuel_transactions_page.dart` (FR-080):
  - each row shows the car, driver, date and time, liters, SAR amount and status chip;
  - filter chips for car, driver, month and status, plus Clear all;
  - an empty state and a "no match" state.
- [x] T216 [P] [US4] `FuelTransactionDetailCubit` in `lib/features/ciro_fuel/presentation/bloc/fuel_transaction_detail_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/history/fuel_transaction_detail_page.dart`:
  - every FR-081 field, plus the odometer and D.T.E. when present, and never `ocrRaw`;
  - the three evidence photos, each opening the viewer;
  - the skipped and owner-entered labels.
- [x] T217 [P] [US4] Prices and stations:
  - `FuelPricesCubit` in `lib/features/ciro_fuel/presentation/bloc/fuel_prices_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/info/fuel_prices_page.dart` (FR-084);
  - `StationsCubit` in `lib/features/ciro_fuel/presentation/bloc/stations_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/info/stations_page.dart` (FR-085), with distances from `CurrentPositionReader`.
- [x] T218 [US4] Home and car detail:
  - this month's totals and the 3 most recent transactions in `lib/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/fuel_home_page.dart` (FR-083);
  - recent transactions and **Full history** (`fuelTransactions?carId=`) in `lib/features/ciro_fuel/presentation/bloc/car_detail_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/cars/car_detail_page.dart` (FR-067).
- [x] T219 [P] [US4] Widget tests `fuel_transactions_page_test.dart`, `fuel_transaction_detail_page_test.dart`, `fuel_prices_page_test.dart` and `stations_page_test.dart` in `test/features/ciro_fuel/presentation/pages/`.
- [x] T220 [US4] Register `fuelTransactions` (with `?carId`), `fuelTransactionDetail`, `fuelPrices` and `fuelStations` in `lib/core/routing/app_router.dart`. Add `fuel.history.*`, `fuel.prices.*` and `fuel.stations.*` to `assets/translations/en.json` and `assets/translations/ar.json`. Regenerate DI.
- [x] T221 [US4] US4 exit: the History, Prices and Stations checks in `specs/027-ciro-fuel/quickstart.md` §6 pass.

---

## Phase 11: User Story 1 completion — owner pushes, cancel, requests (P1, release gate)

**Purpose**: the P1 items that depend on backend work outside Phase 3, and on screens from US2 and US4:
- owner pushes (FR-055, FR-058);
- cancel (G-04);
- the driver's low-balance hint (FR-016);
- skip and pump-entry requests (FR-031 to FR-039).

US1 already works without these. They're needed before release.

### Backend

- [x] T222 [US1] B-14 cancel, in `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/`:
  - add `canceled` to `enum/payment-verification-status.enum.ts` and leave it out of the active statuses in `consts/payment-verification.constants.ts`;
  - add `POST /payment-verification/:id/cancel` to `payment-verifications.controller.ts` and `payment-verifications.service.ts`: driver only, open statuses only, 409 if already final;
  - add cases to `payment-verifications.service.spec.ts`.
- [x] T223 [US1] B-15: add `ownerWalletCoversFullTank` to the start response in `../ciro-app-backend-local/src/modules/ciro-fuel/payment-verifications/payment-verifications.service.ts`, `interface/payment-verification-response.dto.ts` and `mapper/payment-verification.mapper.ts`. It compares the owner's balance (wallet module) with `tankCapacity × published price` and never returns the balance. Add spec cases.
- [x] T224 [US1] B-11 pushes:
  - create `../ciro-app-backend-local/src/modules/ciro-fuel/fuel-notifications.templates.ts` (en and ar; contracts/push-notifications.md §1);
  - send them through `src/modules/notifications/push.service.ts`: payment completed and failed from `ciro-fuel-transactions/ciro-fuel-payments.service.ts`, rejected from `payment-verifications/payment-verifications.service.ts`;
  - owners aren't notified about their own fuelings, except `insufficient_balance`;
  - add spec cases.
- [ ] T225 [P] [US1] B-25 (backend only): replace the placeholder card references of `mock-card-transfer.provider.ts` with the real provider configuration in `../ciro-app-backend-local/src/modules/ciro-fuel/ciro-fuel-transactions/payment-transfer.provider.ts` and `ciro-fuel-transactions.module.ts`.
- [ ] T226 [US1] B-23 (owned by the backend team): get the published skip and pump-entry contract (G-34, G-37), and replace the PROVISIONAL §10 of `specs/027-ciro-fuel/contracts/rest-api.md` with it. **T233–T236 wait for this.**

### App: pushes, cancel and hints

- [x] T227 [P] [US1] Push tests in `test/core/services/push_notification_service_fuel_test.dart`:
  - `isFuelType`;
  - tap routing: `fuel.payment_completed` and `fuel.payment_failed` → the transaction detail; `fuel.session_rejected` → the rejection page; skip and pump-entry requests → the request page;
  - on receipt, `FuelEventBus` fires;
  - nothing is written to the cache from the payload.
- [x] T228 [US1] Fuel pushes:
  - in `lib/core/services/push_notification_service.dart`: `isFuelType` next to `isAllowanceType`, a local notification in the foreground, and tap routing;
  - `FuelEventBus` (`@lazySingleton`, the same pattern as `AllowanceEventBus`) in `lib/features/ciro_fuel/data/realtime/fuel_event_bus.dart`;
  - `lib/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart` listens to it and refreshes.

  Makes T227 pass.
- [x] T229 [P] [US1] Rejection detail page `lib/features/ciro_fuel/presentation/pages/history/rejection_detail_page.dart`, with `RejectionDetailCubit` in `lib/features/ciro_fuel/presentation/bloc/rejection_detail_cubit.dart`:
  - it reads `GET /payment-verification/:id` as the owner (B-16);
  - it shows the car, driver, station, date and time, and every reason;
  - tests in `test/features/ciro_fuel/presentation/pages/rejection_detail_page_test.dart` and `test/features/ciro_fuel/presentation/bloc/rejection_detail_cubit_test.dart`;
  - register the `fuelRejection` route.
- [x] T230 [US1] Insufficient-balance banner with **Top up** at the top of Fuel home (FR-055), in `lib/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/fuel_home_page.dart`. Add cases to `fuel_home_cubit_test.dart` and `fuel_home_page_test.dart`.
- [x] T231 [US1] Driver low-balance hint from `ownerWalletCoversFullTank` (B-15) in `lib/features/ciro_fuel/presentation/bloc/fuel_start_cubit.dart` and `lib/features/ciro_fuel/presentation/widgets/low_balance_hint.dart`. Add cases to `fuel_start_cubit_test.dart`.
- [x] T232 [US1] Cancel (B-14):
  - add `cancel` to `session_remote_data_source.dart`, `fuel_session_repository.dart` / `fuel_session_repository_impl.dart` and `fuel_session_cubit.dart`;
  - add **Cancel session** to `lib/features/ciro_fuel/presentation/widgets/close_session_dialog.dart`;
  - `canceled` clears the active session;
  - add cases to `fuel_session_cubit_test.dart` and `close_session_dialog_test.dart`.

### App: owner requests (blocked until T226)

- [ ] T233 [US1] Request models and the capability flag:
  - `lib/features/ciro_fuel/data/models/owner_request_model.dart`, tested in `test/features/ciro_fuel/data/models/owner_request_model_test.dart` against the published contract;
  - the owner-requests capability turns on `canAskOwner` in `dashboard_capture_cubit.dart` and `pump_capture_cubit.dart`.
- [ ] T234 [US1] Data:
  - `lib/features/ciro_fuel/data/datasources/owner_requests_remote_data_source.dart`;
  - `lib/features/ciro_fuel/domain/repositories/owner_requests_repository.dart` and `lib/features/ciro_fuel/data/repositories/owner_requests_repository_impl.dart`: create a skip or pump-entry request with the last frame, withdraw, list waiting requests for the owner, approve or decline, send pump numbers;
  - test in `test/features/ciro_fuel/data/repositories/owner_requests_repository_impl_test.dart`: 403, 404, 409, 410 and offline.
- [ ] T235 [US1] Driver side:
  - in `lib/features/ciro_fuel/presentation/widgets/read_tips_sheet.dart`, the ask-owner buttons with confirmation, and for the owner's own car **Skip this step** / **Enter the pump numbers**;
  - waiting view `lib/features/ciro_fuel/presentation/pages/session/owner_request_waiting_view.dart`: waiting, time left and **Withdraw**; approved → next step; declined → Rescan or leave; expired;
  - `fuel_session_cubit.dart` polls with `BackoffPoller` and resumes to the waiting view (FR-056);
  - the "skipped" and "entered by the owner" labels in `step_progress.dart` and `fuel_result_view.dart`;
  - tests in `fuel_session_cubit_test.dart` and `test/features/ciro_fuel/presentation/pages/owner_request_waiting_view_test.dart`.
- [ ] T236 [US1] Owner side:
  - `OwnerRequestsCubit` in `lib/features/ciro_fuel/presentation/bloc/owner_requests_cubit.dart`, with the inbox at the top of Fuel home;
  - the skip sheet `lib/features/ciro_fuel/presentation/widgets/skip_request_sheet.dart`;
  - `PumpEntryCubit` in `lib/features/ciro_fuel/presentation/bloc/pump_entry_cubit.dart` and `lib/features/ciro_fuel/presentation/pages/session/pump_entry_page.dart`: a zoomable frame; car, driver, station, fuel type and published price; liters up to 3 decimals, price and total in whole halalas; `PumpChecks` warnings; **Send** / **Decline**; an "ended" state;
  - register the `fuelRequest` route;
  - tests: `owner_requests_cubit_test.dart`, `pump_entry_cubit_test.dart` and `pump_entry_page_test.dart`.
- [x] T237 [US1] Phase exit:
  - "Notifications and requests" in `specs/027-ciro-fuel/quickstart.md` §6 passes: the paid push opens the transaction; the rejected push opens the reasons; the insufficient-balance push and banner show; skip and pump entry follow the published contract;
  - `fuel.push.*` and `fuel.requests.*` are in `assets/translations/en.json` and `assets/translations/ar.json`.

---

## Phase 12: Polish and cross-cutting checks

- [x] T238 [P] RTL and state review (SC-012): open every Fuel screen in ar and en, in its loading, empty, offline and error states. Fix problems in that screen's file under `lib/features/ciro_fuel/presentation/`. Arabic button labels use letter spacing 0 (design/screens.md §5.2).
- [x] T239 [P] Architecture test in `test/features/ciro_fuel/architecture_test.dart`. It scans `lib/features/ciro_fuel/` and fails on:
  - `Image.network`, hard-coded URLs, or raw server messages in the UI;
  - ML Kit imported outside `data/ocr/ocr_snapshot.dart`, `ocr_engine.dart` and `input_image_factory.dart`;
  - `camera` imported outside `lib/core/services/scan_camera.dart` and `data/ocr/`;
  - `nfc_manager` imported outside `data/devices/nfc_car_tag_reader.dart`;
  - a `domain/` import other than `equatable` (and `fpdart` in repositories).
- [x] T240 [P] Teardown audit (constitution V): every `close()` in `lib/features/ciro_fuel/presentation/bloc/` stops its streams, pollers, timers, NFC session and camera. The pages dispose their webview and text controllers.
- [x] T241 Remove the T014 placeholder from `lib/core/routing/app_router.dart` and any unused `fuel.*` keys from `assets/translations/en.json` and `assets/translations/ar.json`.
- [x] T242 Full run:
  - `flutter analyze` (warnings count as errors) and `flutter test` pass;
  - `npm test` and `npm run test:e2e` pass in `../ciro-app-backend-local`;
  - record the final APK and IPA size change against `main` for the PR.
- [x] T243 Logout check (`specs/027-ciro-fuel/quickstart.md` §7). With cars, transactions, an open session and viewed evidence photos, log out, then log in as another user:
  - Ciro Fuel shows nothing from the first user;
  - the `ciro_fuel.db` tables are empty;
  - `tmp/fuel_evidence/` is gone;
  - the evidence image cache is empty.
- [ ] T244 **Accuracy audit (SC-003, SC-004).** Record the method and the results in `specs/027-ciro-fuel/accuracy-audit.md`. It needs T112 (lab set), T158 (device runs) and B-01 deployed to staging (T054), so the server keeps the values that were read.
  - **Sample**: at least 200 locked readings, covering dashboards and pumps from 3 or more stations, in daylight and at night. At least half come from real sessions on the staging backend in `../ciro-app-backend-local` (the `payment-verifications` collection, with each step's evidence photo). The rest come from the T109 lab exports in `test/features/ciro_fuel/data/ocr/fixtures/eval/`.
  - **SC-003**: a person reads each value from the photo without seeing the locked value, then compares the two. It passes when at least 98 % match.
  - **SC-004**: for every real session in the sample, the numbers stored for each step (odometer, D.T.E., liters, unit price, total) are the numbers visible in that step's evidence photo. It passes only at 100 %. Any mismatch is a release-blocking bug, to fix before T245.
  - `ocrRaw` is used only to explain a mismatch. It is never shown in the app.
- [ ] T245 **Manual check on a real phone with NFC.** Use a release build on a mid-range Android phone with NFC and on an iPhone with iOS 15.5 or later, against the seeded backend (`specs/027-ciro-fuel/quickstart.md` §2.2), at a real or seeded station:
  - tap the paired tag → the session opens and shows the car and the station;
  - airplane mode: the dashboard and pump still lock (SC-005), and sending says it needs a connection;
  - the three camera steps each give one haptic on lock, and the preview stays smooth;
  - pick ¾ on the gauge;
  - the result reaches "Paid" by itself within 10 s of the server change;
  - kill and reopen mid-session → back on the same step;
  - NFC off on Android → **Scan car QR code** and **Open NFC settings** work;
  - repeat in Arabic;
  - record the phone models and results in the PR.

---

## Phase 13: Real UI alignment (2026-12-07)

**Purpose**: Fuel takes the look of `screenshots/real_ui/` and keeps the spec's behavior ([design/screens.md §8](design/screens.md), spec D-9). Every task keeps the existing `ValueKey`s and translation keys, adds new strings in en and ar, and passes the en + ar widget tests at 2x text.

- [x] T246 Tokens and font: `FuelColors` and the Cairo text style in `lib/features/ciro_fuel/presentation/widgets/fuel_style.dart`; Cairo 400–800 + `OFL.txt` in `assets/fonts/cairo/` and the `Cairo` family in `pubspec.yaml`; `FuelPageText` gives Fuel pages the Cairo font, the Fuel color scheme and the button, chip, card, divider and progress themes. Every `AppColors` use under `lib/features/ciro_fuel/presentation/` moves to `FuelColors`.
- [x] T247 [P] Shared widgets: `FuelLogo` (logo + "ciro" + "FUEL"), `IconBox`, `SectionHeader`, `CheckRow` (ok / warning), `FuelWalletCard`, `VehicleHeroCard`; restyle `FlowHeader` (Back at the start side, Close at the end), `CameraHeader` (rounded translucent buttons), `ScanFieldChips` (dark pills, green check), `GuideBoxOverlay`, `StepProgress`, `InfoRow`, `PaymentStatusChip`, `CarPhoto` (rectangle), `CarTile`, `TransactionTile`, `DriverTile`, `PumpWarningList`, `GaugePicker`.
- [x] T248 Owner home (`fuel_home_page.dart`): top bar with Back and `FuelLogo` (no avatar: the app has no real source for the user's photo yet, the wallet home uses mock data); `FuelWalletCard` with **Top up** and this month's spending and liters (R-10); Start fueling card; side-scrolling car cards with **Add car**; drivers row with photos and car categories (R-11; `FuelHomeState.people` from `DriversRepository.watchPeople`); recent fuelings in one card with the payment status (R-12); prices and stations links. Banners (unpaid, resume, invitations) restyled.
- [x] T249 Start screen (`fuel_start_page.dart`): title "New fueling", "4 steps · under 3 minutes", the steps card (R-2), the station reminder, the tap / QR actions; after the session opens, `VehicleHeroCard` with the fuel chip and plate, and the station (R-1).
- [x] T250 Camera steps (`capture_screen.dart`, capture views): hint pill, field chips, bottom bar with Tips and the automatic-reading ring (R-5); step numbers 1 / 2 / 3 (R-2). Locked dashboard: the frozen evidence frame under a review sheet with check rows for the car, odometer, range and station, **Next** and **Rescan**; the gauge picker is on the dashboard-before sheet since T254 (was dashboard-after; R-3, R-6). Locked pump: a light review page with the photo, the "photo read" badge, check rows for the amount, liters, price per liter and the published-price match, turning to warnings for FR-042 (R-7, R-8).
- [x] T251 Fueling screen (`fuel_to_ask_view.dart`): pump icon in rings, "Ask for {fuel}", the body text, rows for the fuel, price and update time, the payment tip, **Scan the pump display** with a camera icon (R-4).
- [x] T252 Result (`fuel_result_view.dart`): header "Fueling result"; status pill; wallet card with the amount; "Paid to the station" only once completed; rows for liters, price, fuel, station, source "Owner's Ciro wallet" and the total; **Back to home**. Rejected and failed results use the same parts (R-9).
- [ ] T253 Check: `flutter analyze` clean for Ciro Fuel; Ciro Fuel and payment tests pass; new widget tests for the shared widgets and the home drivers row; screenshots of the restyled screens in en and ar into `screenshots/phase-13/`. *Analyze and tests done with Phase 14 (car detail category row and home tests fixed at 2x text). Screenshots not taken: no simulator on the Windows machine used.*

---

## Phase 14: API.md alignment (2026-12-07)

**Purpose**: The client matches the backend reference [API.md](API.md) (spec [API.md alignment](spec.md#apimd-alignment-2026-12-07), A-1 to A-10). Decisions: the tank level is picked on step 1; the unpaid banner shows for any failed payment, with neutral wording; manual review is shown as a status only.

- [x] T254 Tank level before fueling (A-1, FR-045): `DashboardCaptureCubit` asks for the gauge on dashboard-before and saves it (`FuelSessionRepository.saveTankLevelBefore`, column `tank_level_before_ml`, local schema 2 with an upgrade); dashboard-after sends it as `currentTankLevelLiters` and asks only when it is missing (`askTankLevel`, title "before fueling"). `StepRequestBuilder` sends only API.md's fields.
- [x] T255 [P] Paged lists and `/me` routes (A-2, A-3): `FuelApi.getPage` / `getAll`; cars, ownerships, invitations, owner drivers, stations, transactions and sessions read through them; no owner id in bodies; invitation body `{ driver, car }`.
- [x] T256 [P] Cars (A-4, A-5): car photo upload, `CarPhotoPicker` and the form's photo removed; categories from `/car-ownerships/me`, set with `PATCH /car-ownerships/:id`; `hasTag` from `nfcId` or the driver relation (restricted cars have no `nfcId`).
- [x] T257 Session (A-6, A-10): local Cancel; resume from the newest `/payment-verification/me`; the accepted session's payment found in `/ciro-fuel-transactions/me/driven` by `paymentVerificationId`; `amountHalalas`.
- [x] T258 [P] Statuses and errors (A-7, A-8): `manualReviewPending` (result "waiting for the owner", resume at step 4), reasons `litersExceedTankSpace` and `manualReviewRejected`, invitation `expired`, uppercase failure reasons; `FuelErrorMessages` / `FuelErrorMapper` follow API.md's messages (403 no longer a driver, 409 car changed owner / plate / invitation, 410 invitation expired, 503 price not configured); prices 404 / 500 / 503 → prices unavailable.
- [x] T259 [P] QR payload (A-9): `CarQrPayload` accepts `ciro-fuel:car:<id>` or a bare id of up to 64 `[A-Za-z0-9:_-]`; hex ids upper-cased.
- [x] T260 Texts in en and ar: waiting for the owner, the new reasons, expired invitations, neutral unpaid banner, local cancel, the step 1 / step 3 subtitles, the "before fueling" gauge title; removed the photo, wallet-empty and cancel-offline texts.
- [x] T261 Tests: repository wire tests against API.md routes and bodies, codec, mapper, QR, cubits and views updated; full Ciro Fuel run 1,057 pass (the 4 `architecture_test` failures are Windows path separators).
- [ ] T262 Backend team: confirm the `nfcId` format (API.md shows `04:A2:...`; the app reads uppercase hex without separators) and whether `ownerWalletCoversFullTank` (FR-016) comes back; top-up stays on `/ciro-fuel-payment/*` until API.md covers it.

---

## Phase 15: Owner and driver sides of Fuel home (2026-12-13)

**Purpose**: owned cars and driven cars no longer share one page (spec FR-002, FR-075, D-10; [design/screens.md §8.3](design/screens.md), R-17). The owner side matches `screenshots/real_ui/owner_home.png`; the driver side holds "My cars" and the invitations. Keep the existing `ValueKey`s, add new strings in en and ar, and pass the en + ar widget tests at 2x text.

- [x] T263 Home side state (`fuel_home_cubit.dart`): `FuelHomeSide { owner, driver }`; `FuelHomeState.side`, `hasOwnerSide` (owns a car, or has no cars and no invitations), `hasDriverSide` (`drivingCars` not empty or `pendingInvitations > 0`), `showSideSwitch` (both); `FuelHomeCubit.selectSide(side)` saves the pick in `FuelLocalDataSource` (key `fuel_home_side`) and the cubit opens on it, falling back to the side that applies (owner first). Cubit tests for every combination and the saved pick.
- [x] T264 Owner side and switch (`fuel_home_page.dart`, new `widgets/home_side_switch.dart`, key `home-side-switch`, options `side-owner` / `side-driver`): the switch under `_TopBar` only when `showSideSwitch`; the owner side keeps the wallet card, banners, Start fueling, `_CarsSection` titled "Vehicles", `_DriversSection`, `_SpendingSection` and info links. Remove `_DrivingSection` and `_InvitationsEntry` from it.
- [x] T265 Driver side (`fuel_home_page.dart`, depends on T263): resume banner, Start fueling, "My cars" (key `driving-section`): one car → `VehicleHeroCard` with the owner's name and taps to the car detail (read-only, FR-068); several → `_CardRow` of `CarCard`s; none → the "no owner added you yet" text. Then the invitations entry and the info links.
- [x] T266 [P] Texts in en and ar: `fuel.home.side_owner` ("Owner" / "مالك"), `fuel.home.side_driver` ("Driver" / "سائق"), `fuel.home.my_cars` → "Vehicles" / "المركبات" (owner side), `fuel.home.driving_title` → "My cars" / "سياراتي" (driver side), `fuel.home.driving_empty` ("No owner has added you as a driver yet" / "لم يضفك أي مالك كسائق بعد").
- [x] T267 Tests: update `test/features/ciro_fuel/presentation/pages/fuel_home_drivers_test.dart` and the home page tests: owner-only has no switch and no `driving-section`; driver-only has no wallet card, no `cars-section`, no switch; both shows the switch and each side shows only its own sections; the saved side reopens; en + ar at 2x text. Screenshots of both sides in en and ar into `screenshots/phase-15/`. *Done 2026-12-13: new `fuel_home_sides_test.dart` (both sides, en + ar at 2x), side tests in `fuel_home_cubit_test.dart`, `fuel_prefs` tests in `fuel_local_data_source_test.dart` (local schema 3); Ciro Fuel run 1,080 pass, 1 fail (`fuel_error_messages_test`, which reads `../ciro-app-backend-local` and is unrelated). Screenshots taken 2026-12-13 on the iPhone 18 Pro simulator (iOS 27.2) with a temporary preview entry that fed `FuelHomePage` sample data (no backend), since deleted: `screenshots/phase-15/{en,ar}_{owner,driver}_{top,bottom}.png`.*

**Checkpoint**: a user who owns one car and drives another sees the owner car only under "Vehicles" and the driven car only under "My cars", and moves between them with the switch.

---

## Phase 16: Owner pairs the car tag (2026-12-16)

**Purpose**: the owner scans the car's NFC tag on the add-car and edit-car forms and on the car detail screen (spec FR-069, US2 scenarios 8, 10–12, G-22). The scanned value is the tag's UID, sent as the car's `nfcId`. The car's own id is set by the server.

- [x] T268 B-26 backend in `../ciro-app-backend-local/src/modules/ciro-fuel/cars`:
  - `nfcId` moves from `dto/admin-update-car.dto.ts` to `dto/create-car.dto.ts` (optional, trimmed and upper-cased, `DEVICE_ID_PATTERN`, at most 64 characters), so `POST /cars` and `PUT /cars/:id` accept it; `gpsId` stays admin-only;
  - `DELETE /cars/:id/tag` (main owner only; 403 for co-owners and drivers, 404 for strangers): `CarsService.unpairTag`, `CarsRepository.unpairTagOwned` with `$unset` (never `null`, because of the unique sparse index);
  - soft delete also unsets `nfcId`, so a deleted car's tag can be paired again;
  - a tag on another car is 409 `FUEL_DEVICE_TAKEN` (already in `cars.service.ts`);
  - tests: `cars.service.spec.ts` (DTO rules, 409 on create and update, unpair access), `cars.controller.spec.ts`, `cars.repository.spec.ts`, and `test/ciro-fuel.e2e-spec.ts` "owner pairs the tag (B-26)";
  - API.md §5 updated.
  - G-38 (2026-12-16): `GET /cars/driving` no longer returns `nfcId` or `gpsId` (`CarMapper.toPopulatedResponseDto`, `PopulatedCarResponseDto`); a controller test and the B-05 e2e check pin it. Drivers must never see `nfcId`.
- [X] T269 [P] Domain and data:
  - `CarDraft.tagId` (`String?`) in `lib/features/ciro_fuel/domain/entities/`; drop `localPhotoPath` and `uploadedPhotoUrl` (A-4, already gone in code);
  - `Car.tagSuffix` (`String?`, last 4 characters of `nfcId`, owner only; `domain/rules/tag_suffix.dart`) next to `hasTag`, in `car_model.dart`; a driven car never keeps any part of it;
  - cache schema v4: `fuel_cars.tag_suffix`;
  - `CarsRemoteDataSource` create and update send `nfcId` only when set; new `unpairTag(carId)` → `DELETE /cars/:id/tag`; the repository returns `Either<FuelFailure, Car>`;
  - `FuelErrorCode.tagTaken`; `fuel_error_mapper.dart` maps `FUEL_DEVICE_TAKEN` to it, and the 409 text `This NFC tag is already assigned to a car` when no code is sent.
- [X] T270 [P] `CarFormCubit` (`lib/features/ciro_fuel/presentation/bloc/car_form_cubit.dart`):
  - `scanTag()` through the injected `CarTagReader` (no `nfc_manager` in presentation, constitution §I);
  - tag state `unavailable | off | idle | scanning | read(suffix) | failed`, from `CarTagReader.availability()`;
  - `removeTag()`; save sends the tag, online only (FR-006, constitution §III);
  - `tagTaken` keeps every other value and clears only the tag;
  - `close()` calls `CarTagReader.stop()` (constitution §V).
- [X] T271 [P] `car_form_page.dart`: a **Car tag** row (key `car-tag-field`):
  - **Scan tag**; "Tag read ··XXXX" with **Rescan** and **Remove**;
  - hidden with no NFC; **Open NFC settings** on Android when NFC is off (as on the start screen, T129);
  - no text input for the tag.
- [X] T272 [P] `car_detail_page.dart` and `CarDetailCubit`, owner only:
  - **Pair tag** when no tag is paired; "Tag ··XXXX" with **Replace** and **Unpair** when one is. Pair and Replace open the edit form, where the tag is scanned; Unpair is `CarDetailCubit.unpairTag`;
  - **Unpair** asks for a confirmation that the car can't be fueled without a tag;
  - after either action the car is refreshed, so `hasTag`, the `CarTile` "no tag" badge (T177) and the home update;
  - the no-tag text becomes "can't be fueled until a tag is paired" (US2 scenario 8).
- [X] T273 [P] Texts in en and ar: `fuel.cars.tag.*` (label, scan prompt, read, rescan, remove, pair, replace, unpair, unpair confirmation, NFC off, NFC unavailable) and `fuel.errors.tagTaken`.
- [X] T274 Tests:
  - `car_form_cubit_test.dart`: scan read, cancelled, no NFC, NFC off, `tagTaken`, offline, save with and without a tag, the reader stopped on close;
  - `car_form_page_test.dart`: the row hidden without NFC, no text field for the tag, the suffix shown and not the full UID;
  - `car_detail_cubit_test.dart`: pair, replace, unpair after confirmation;
  - the data source sends `nfcId` only when set, and `FUEL_DEVICE_TAKEN` becomes `tagTaken`.
- [ ] T275 Phase 16 exit:
  - `flutter analyze` and `flutter test test/features/ciro_fuel` pass (2026-12-16: analyze clean; 1,121 pass, 1 fails: `fuel_error_messages_test`, because the backend's station message now carries the configured radius, not `10 meters`. Not caused by Phase 16);
  - backend `npm test` and `npm run test:e2e` pass (not run on 2026-12-16: no Node.js on the dev machine; `tsc`, ESLint and Prettier pass);
  - on a device: add a car with its tag, start fueling with that tag, unpair the tag, then pair it with a second car.

**Checkpoint**: an owner adds a car, scans its tag, and a driver can start fueling with that tag, without a Ciro admin.

---

## Phase 17: Prototype UI (2026-12-17)

**Purpose**: Fuel takes the look, wording and screen order of the design team's prototype and keeps its behavior.
- Spec: [Prototype UI](spec.md#prototype-ui-2026-12-17) (PU-001 to PU-101, SC-015 to SC-017).
- Plan: [Prototype UI](plan.md#prototype-ui-2026-12-17).
- Research: R33–R46. Data model: §7. Design: [design/screens.md §9](design/screens.md).

**Rules for every task**:
- Keep every existing `ValueKey` and translation key. Only values change, unless a task names a new key.
- Tests come first and fail first.
- Widget tests run in en and ar at 2× text.
- Nothing is copied from the prototype except the painters a task names (R33).

**PROTO** = `/Users/zeyadmostafa/Downloads/Project/app/`.

### 17.1 Setup

- [X] T276 Copy the prototype assets into `assets/icons/fuel/` (design §9.3, R35) and register them.
  - **From `PROTO/assets/icons/`**: `QR.svg`→`qr.svg`, `greenFuel.svg`→`green_fuel.svg`, `Fuel.svg`→`fuel.svg`, `pin.svg`, `greenPin.svg`→`green_pin.svg`, `road.svg`, `drop.svg`, `shield.svg`, `Wallet.svg`→`wallet.svg`, `Plus.svg`→`plus.svg`, `exchange.svg`, `homeIcon.svg`→`home.svg`, `info.svg`, `close.svg`, `flash_on.svg`, `flash_off.svg`, `credit.svg`, `car.svg`, `indicator.svg`, `wifi.svg`, `Toyota Camry.svg`→`car_side.svg`, `bankIcon.svg`→`bank_icon.svg`, `blueBankIcon.svg`→`blue_bank_icon.svg`, `mada.svg`.
  - **From `PROTO/assets/Images/`**: `fuelImage.png`→`fuel_nozzle.png`, `logo.png`→`ciro_fuel_logo.png`.
  - **Don't copy** `car.png`, `Toyota Camry.png` or `driver.png`.
  - Add `    - assets/icons/fuel/` after `    - assets/icons/reels/` in `pubspec.yaml`.
  - Add `lib/features/ciro_fuel/presentation/widgets/fuel_assets.dart`: a `FuelAssets` class with one `static const String` per asset.
- [X] T277 [P] Texts in `assets/translations/en.json` and `assets/translations/ar.json` (design §9.4, R45). Both files keep the same keys.
  - **New values for existing `fuel.*` keys**:
    - `start.s1`–`s4`, `start.s1_sub`–`s4_sub`, `start.steps_title`, `start.partner_reminder`, `start.your_car`, `start.begin`;
    - `capture.dashboard_before_title`, `capture.dashboard_after_title`, `capture.pump_title`, `capture.hint_dashboard`, `capture.hint_pump`, `capture.auto_read`, `capture.field_total`, `capture.review_title`, `capture.locked_title`, `capture.live_photo`, `capture.row_car`, `capture.row_station`, `capture.photo_read`, `capture.price_match`, `capture.price_match_ok`;
    - `session.fuel_to_ask_body`, `session.fuel_to_ask_continue`, `session.pay_tip`;
    - `result.header`;
    - `home.top_up`, `home.month_spent`, `home.month_liters`.
  - **New Arabic only**: `capture.odometer`, `capture.range`, `result.paid_to_station`, `result.back_home`, and `home.wallet_title` = `محفظة Ciro`.
  - **New keys**:
    - `start.identify_car`;
    - `capture.hint_dashboard_after`, `capture.field_ciro_code`, `capture.zoom`, `capture.row_gauge`, `capture.matches`, `capture.ciro_code_read`, `capture.next_start_fueling`, `capture.retake`, `capture.pump_review_title`, `capture.next_photograph_odometer`;
    - step 4: `capture.step4_title`, `capture.tab_before`, `capture.tab_pump`, `capture.tab_after`, `capture.check_title`, `capture.check_hint`, `capture.confirm_data`, `capture.gauge_before`, `capture.ciro_code`, `capture.verified`, `capture.liters_added`, `capture.documentation`, `capture.all_documented`;
    - tips: `tips.sheet_before`, `tips.sheet_pump`, `tips.sheet_after`, `tips.before_1`–`before_3`, `tips.pump_1`–`pump_3`, `tips.after_1`–`after_3`, `tips.got_it`. The tips are the prototype's three per step, from the `showCameraInfoSheet` calls in `PROTO/lib/features/refueling/screens/*_camera_screen.dart`;
    - `session.expected_quantity`, `session.about_liters`, `session.approx_amount`, `session.about_amount`;
    - `result.today_at`, `result.paid_auto`, `result.source`, `result.owner_card`, `result.authorization`, `result.amount_paid`.
  - Don't use the prototype strings §9.4 lists as unused.
  - **Done differently**: `result.header` keeps its value, because the same title sits on failed and rejected results. The prototype's "Transaction completed" is the new key `result.completed_header`, used only for a completed payment (T311).
- [X] T278 [P] Check that a driver can read their own step images (quickstart §8 step 2, R40) against the seeded backend. Record the result under R40 in `specs/027-ciro-fuel/research.md`. If the route returns 403, switch T310's photo source to the R40 fallback before starting T310.
  - **Done (2026-12-17)** from the backend source: the route allows the session's driver and the car owner. The live request stays in quickstart §8 step 2.

### 17.2 Foundational: tokens and shared widgets

**Blocks 17.3 and 17.4.**

- [X] T279 Tokens in `lib/features/ciro_fuel/presentation/widgets/fuel_style.dart` (design §9.1, R34).
  - **`FuelColors`**: new values for `primary`, `primaryDark`, `primaryLight`, `detect`, `background`, `textPrimary`, `textSecondary`, `divider`, `border`, `hero`, `wallet`, `cameraPill`, `cameraButton`. Add `cameraChip`, `cameraChipBorder`, `cameraButtonBorder` and `receiptCard` (`#004CB7`). Error, warning and info stay as they are.
  - **`FuelRadius`**: card 22, vehicle 26, sheet 28, button 18, reviewButton 16, headerButton 14, pill 50.
  - **New `FuelSizes`**: button 56, reviewPrimary 54, reviewSecondary 52, headerButton 44, cameraButton 46, page padding 18 × 14.
  - **`FuelText`**: the §9.1 type scale.
  - **`const bool kFuelFrostedCamera = true`** (R36).
  - **Theme** in `presentation/widgets/fuel_page_text.dart`: buttons 56 high with radius 18; outlined buttons white with `border`; cards radius 22.
- [X] T280 [P] Widget tests first in the new `test/features/ciro_fuel/presentation/widgets/prototype_widgets_test.dart`:
  - `MaskedValue` shows `****` plus the unit and never the number;
  - `ScanFieldChips` has no gauge chip, and its Ciro code chip is hidden, neutral or green for `ciroCodeRead` null, false or true;
  - `VehicleHeroCard(car: null)` shows `fuel.start.identify_car` and the `car_side.svg` picture; with a car it shows the name without a year, the plate and the fuel chip;
  - `FlowHeader` shows Back only when `onBack` is set;
  - `ReadTipsSheet` shows three tips and **Got it**;
  - a completed `PaymentStatusChip` shows `fuel.result.paid_auto` with a check.
- [X] T281 [P] `FuelLogo` in `presentation/widgets/fuel_logo.dart` becomes `Image.asset(FuelAssets.logo, height: height)` (default 30). Keep the constructor.
  - **Done**: the image's "ciro" is dark, so `onDark: true` puts it on a small white plate (the wallet card keeps the logo, PU-093).
- [X] T282 [P] `FlowHeader` in `presentation/widgets/flow_header.dart`:
  - header buttons 44×44, white, radius 14, 4 % black shadow;
  - title 18 w700 `textPrimary`, subtitle 12.5 w500 `textSecondary`;
  - Back (`arrow_back_ios_rounded`, 19) at the start side, only when `onBack` is set; Close at the end side.
- [X] T283 [P] `CameraHeader` in `presentation/widgets/camera_header.dart`:
  - round buttons 46: white 18 % with a white 22 % border, and `BackdropFilter` blur 12 when `kFuelFrostedCamera` is on;
  - Close, centered title with `fuel.capture.step_label`, and flash with `flash_on` / `flash_off` SVGs;
  - keep the torch keys.
- [X] T284 [P] Port `ScannerCornersPainter` from `PROTO/lib/features/refueling/widgets/camera/scanner_corners_painter.dart` into `presentation/widgets/guide_box_overlay.dart`. Draw it on the guide box in place of today's outline, and keep the dimmed area outside the box.
  - **Done**: locked corners are `detect` green, like the locked chips; `primary` hardly shows on the dark camera.
- [X] T285 [P] `ScanFieldChips` in `presentation/widgets/scan_field_chips.dart`:
  - prototype chip: black 55 %, white 15 % border, radius 50, 12 w600 white; a locked chip is `detect` with a check;
  - a `bool? ciroCodeRead` parameter for the `fuel.capture.field_ciro_code` chip (hidden, neutral or green);
  - no gauge chip; chip order per PU-021.
- [X] T286 [P] `ReadTipsSheet` in `presentation/widgets/read_tips_sheet.dart` takes the look of the prototype's `camera_info_sheet.dart`. `ReadTipsSheet.show(context, step)` (step: the domain's `CaptureStep`) gives a title and three tips per step (`fuel.tips.sheet_*`, `before_*`, `pump_*`, `after_*`) and **Got it**. The can't-read variant keeps its texts and buttons, in the same style.
- [X] T287 [P] `CheckRow` in `presentation/widgets/check_row.dart` and `InfoRow` in `presentation/widgets/info_row.dart` take the row of the prototype's `parsed_data_card.dart` / `captured_details_card.dart`:
  - a 40 px icon box, radius 12, `primaryLight`, with an SVG;
  - title 13 w500 `textSecondary`, value 14 w700;
  - a trailing green check, or a warning icon. Keep the `ok` and `warning` states.
- [X] T288 [P] New `presentation/widgets/masked_value.dart`: `MaskedValue(text:, unit:, masked:, style:)`, ported from the prototype's `masked_balance_text.dart`.
- [X] T289 [P] `VehicleHeroCard` in `presentation/widgets/vehicle_hero_card.dart` takes the look of the prototype's `assigned_vehicle_card.dart`:
  - `hero` gradient, radius 26, label `fuel.start.your_car`, fuel chip;
  - a 240×85 picture: `CarPhoto` when `imageUrl` is set, else `SvgPicture.asset(FuelAssets.carSide)`;
  - `brand model` with no year, and a plate pill;
  - the `car: null` variant from T280.
- [X] T290 [P] `PaymentStatusChip` in `presentation/widgets/payment_status_chip.dart`: the prototype pill (`primaryLight` background, `primary` text 13 w700, padding 16×7). Completed shows `fuel.result.paid_auto` with a check. The other statuses keep their labels and colors.

### 17.3 User Story 1: the driver's flow in the prototype's screens (P2–P9)

**Goal**: start, the three cameras, the step 1 review, the fueling screen, the pump review, the step 4 review and the receipt look like the prototype, with unchanged sending rules.

**Independent test**: quickstart §8 steps 3–11 in ar and en.

**Tests first**

- [X] T291 [P] [US1] New `test/features/ciro_fuel/domain/rules/fuel_estimate_test.dart`:
  - capacity 60 000 ml and level 15 000 ml → `expectedMl` 45 000 and `totalHalalasFor(45000, price)`;
  - any `null` input → `null`;
  - level ≥ capacity → `null`.
- [X] T292 [P] [US1] In `test/features/ciro_fuel/domain/rules/car_qr_payload_test.dart`, `ciroCodeMatches` is:
  - `true` for `ciro-fuel:car:04a2b1` against start id `04A2B1`;
  - `false` for another id;
  - `null` when either is `null`.
- [X] T293 [P] [US1] New `test/features/ciro_fuel/data/ocr/value_mark_mapping_test.dart`: a crop box maps to the right evidence-photo fractions at rotation 0, 90 and 270, and a box outside the photo is dropped. In `test/features/ciro_fuel/data/devices/mobile_scanner_qr_image_reader_test.dart`, the barcode corners become a `ValueMark`.
- [X] T294 [P] [US1] Saved step 1 reading:
  - `test/features/ciro_fuel/data/datasources/fuel_local_data_source_test.dart`: the 4 → 5 upgrade keeps rows and adds `before_reading_json`, and `clearAll()` empties it;
  - `test/features/ciro_fuel/data/repositories/fuel_session_repository_impl_test.dart`: a 200 on dashboard-before saves the reading and the match; a 4xx saves nothing; `cachedActive()` merges the reading into `readings.before`; `startId` never appears in the row.
- [X] T295 [P] [US1] Cubit tests:
  - `test/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit_test.dart` and `pump_capture_cubit_test.dart`: `toggleZoom` sets `zoomed` and calls `ScanCamera.setZoom` with 2 or the maximum, and zoom returns to 1 on `close()`. A lock in before mode sets `ciroCodeMatches` from `startId`;
  - new `test/features/ciro_fuel/presentation/bloc/fuel_to_ask_cubit_test.dart`: the estimate is present or hidden;
  - `test/features/ciro_fuel/presentation/bloc/fuel_start_cubit_test.dart`: `assignedCar` is set for exactly one active car with a tag across owned and driven cars, and is `null` for none or two.
- [X] T296 [P] [US1] Widget tests in `test/features/ciro_fuel/presentation/pages/`:
  - `fuel_start_page_test.dart`: the assigned car or the neutral prompt; **Start** opens the tag prompt; no camera before the session starts;
  - `dashboard_capture_view_test.dart` and `pump_capture_view_test.dart`: no shutter; the `auto-read` ring and `zoom-toggle`; chips per step; labels only for `marks`; **Next** disabled until a gauge pick; a pump warning row;
  - `fuel_to_ask_view_test.dart`: the estimate rows shown or hidden;
  - new `step_four_review_test.dart`: tabs and carousel stay in step; **Retake** calls `rescan` for the after step only; **Confirm data** calls `submit`; the odometer drop warning; "—" with no saved reading;
  - `fuel_result_view_test.dart`: the card with a masked holder and number and no digits; hidden on failed, rejected and expired; `paid_to_station` only when completed; the row wording; Close and `result-home` both call `onHome`.

**Domain and data**

- [X] T297 [P] [US1] Domain types (data-model §7.1):
  - `MarkedValue` in `lib/features/ciro_fuel/domain/entities/fuel_enums.dart`;
  - new `domain/entities/value_mark.dart`;
  - new `domain/entities/fuel_estimate.dart` and `domain/rules/fuel_estimate.dart`;
  - `ciroCodeMatches` in `domain/rules/car_qr_payload.dart`;
  - `marks` and `ciroCodeMatches` on `DashboardReading`, and `marks` on `PumpReading`, in `domain/entities/readings.dart` (in `props`);
  - `marks` on `ScanProgress` in `domain/entities/scan_progress.dart`;
  - `startId` on `StartedSession` in `domain/entities/fuel_session.dart`.
- [X] T298 [US1] `QrImageReader.readQr` returns `QrRead?` (`lib/features/ciro_fuel/domain/services/qr_image_reader.dart`). `data/devices/mobile_scanner_qr_image_reader.dart` builds the box from `Barcode.corners` and `BarcodeCapture.size`. Update `data/ocr/dashboard_reader_service.dart` and the other callers.
- [X] T299 [US1] Boxes through the OCR pipeline (R39), once per lock only:
  - `DashboardCandidate` and `PumpCandidate` keep the winning token's box (`lib/features/ciro_fuel/data/ocr/dashboard_text_parser.dart`, `pump_text_parser.dart`);
  - `ReadingStabilizer` (`data/ocr/reading_stabilizer.dart`) keeps the boxes of the frame that locks;
  - `MeterScanPipeline` (`data/ocr/meter_scan_pipeline.dart`) maps them from crop pixels to evidence-photo fractions with its crop rectangle and rotation, and sets `ScanProgress.marks`.
- [X] T300 [US1] Zoom (R37):
  - `setZoom(double)` and `maxZoom` on `ScanCamera` in `lib/core/services/scan_camera.dart`, clamped to the controller's range;
  - `toggleZoom()` in `lib/features/ciro_fuel/presentation/bloc/capture_cubit_base.dart`, and `CaptureScanning.zoomed` in `capture_state.dart` (in `props`);
  - back to 1× in `close()`.
- [X] T301 [US1] Keep the step 1 reading (R40, data-model §7.3):
  - `schemaVersion = 5`, the `before_reading_json` column and the upgrade in `lib/features/ciro_fuel/data/datasources/fuel_local_data_source.dart`;
  - `FuelSessionModel.toActiveRow(beforeReading:)` and the merge in `fromActiveRow` in `data/models/fuel_session_model.dart`;
  - `FuelSessionRepositoryImpl` saves the reading after dashboard-before returns 200 (`data/repositories/fuel_session_repository_impl.dart`).
- [X] T302 [US1] Keep the start id in memory (R38):
  - `FuelSessionRepositoryImpl` keeps the normalized tag UID or QR id from `start()` in one private in-memory slot, `(sessionId, startId)`;
  - it adds the id to the `StartedSession` from `start()` and from `cachedActive()` when the session id matches;
  - it never writes the id to SQLite and never logs it;
  - on lock in before mode, `DashboardCaptureCubit` (`lib/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart`) sets `ciroCodeMatches(reading.qrValue, _context?.startId)` on the reading.
- [X] T303 [P] [US1] `FuelToAskCubit.load(fuel, {capacityMl, levelBeforeMl})` adds `FuelEstimate? estimate` to `FuelToAskReady` (`lib/features/ciro_fuel/presentation/bloc/fuel_to_ask_cubit.dart`). `presentation/pages/session/fuel_session_page.dart` passes `_capacity(state)` and `state.started?.tankLevelBeforeMl`.
- [X] T304 [P] [US1] `FuelStartCubit` (`lib/features/ciro_fuel/presentation/bloc/fuel_start_cubit.dart`) gets `CarsRepository` through its constructor:
  - read the first values of `watchOwnedCars()` and `watchDrivingCars()`, keep `isActive && hasTag`, and remove duplicates by id;
  - exactly one car → `StartReady.assignedCar`;
  - regenerate DI with `dart run build_runner build --delete-conflicting-outputs`.

**Screens**

- [X] T305 [US1] Start page (P2, PU-010–PU-013) in `lib/features/ciro_fuel/presentation/pages/start/fuel_start_page.dart`:
  - `FlowHeader` with Back, `fuel.start.title` and `fuel.start.subtitle`;
  - `VehicleHeroCard(car: assignedCar)`, then `started.car` once the session opens;
  - the process steps card with four rows and the `qr`, `green_fuel`, `car` and `credit` icons;
  - the pin and `partner_reminder`;
  - a bottom 56 px **Start** (`fuel.start.begin`) that opens the existing tag prompt or QR fallback.
- [X] T306 [US1] Cameras (P3, P6, P7, PU-020–PU-024) in `lib/features/ciro_fuel/presentation/pages/session/capture_screen.dart`, `dashboard_capture_view.dart` and `pump_capture_view.dart`:
  - a dark top gradient and `CameraHeader` with each step's title;
  - the hint pill (`hint_dashboard`, `hint_dashboard_after` or `hint_pump`) and the corners from T284;
  - `ScanFieldChips` per step, with the Ciro code chip on step 1 only;
  - the second pill, `fuel.capture.auto_read`;
  - a bottom row: the tips button (`tips-button`, info SVG), `_AutoReadRing` (`auto-read`), and a zoom toggle (new key `zoom-toggle`, label 1× or 2×).
- [X] T307 [US1] Step 1 review (P4, PU-030–PU-032) in `lib/features/ciro_fuel/presentation/widgets/locked_values_panel.dart` (before mode) and the new `presentation/widgets/value_marks_overlay.dart`:
  - the photo across the top 44 %, with the dark gradient and green labels from `reading.marks`;
  - a 62 % sheet with radius 28 on `background`, showing `locked_title` and `live_photo`;
  - rows: vehicle (`ciro_code_read` or `matches`, from `ciroCodeMatches`), odometer, range, fuel gauge (`GaugePicker` inline) and location;
  - **Next: start fueling** (`continue`) and **Retake** (`rescan`);
  - restyle `presentation/widgets/gauge_picker.dart` as the prototype's chip row.
- [X] T308 [US1] Fueling screen (P5, PU-040, PU-041) in `lib/features/ciro_fuel/presentation/pages/session/fuel_to_ask_view.dart`:
  - a badge: the green fuel SVG in two rings;
  - `fuel_to_ask_title` at 22 w800 and the body at 13.5;
  - a summary card with `expected_quantity`, the price and its update time, and `approx_amount`. The estimate rows show only when `estimate != null`;
  - the auto-pay banner (`pay_tip`, shield SVG);
  - `fuel_to_ask_continue` with a camera icon (`continue`).
- [X] T309 [US1] Pump review (PU-052) in `lib/features/ciro_fuel/presentation/widgets/locked_values_panel.dart` (pump mode):
  - a light page; `FlowHeader` with `pump_review_title` and step 2 of 4;
  - the photo card with the `photo_read` badge;
  - a data card: amount, liters, price per liter, price match and fuel type;
  - FR-042 warnings as warning rows;
  - **Next: photograph the odometer** (`continue`) and **Retake** (`rescan`); send errors stay as today.
- [X] T310 [US1] Step 4 review (P8, PU-050–PU-053): the new `lib/features/ciro_fuel/presentation/widgets/step_four_review.dart`, which `presentation/pages/session/dashboard_capture_view.dart` shows in after mode in place of `LockedValuesPanel`:
  - `FlowHeader` with `step4_title` and step 4 of 4;
  - a step bar with three tabs (keys `tab-before`, `tab-pump`, `tab-after`) tied to a `PageView` (dispose its controller);
  - photos: `EvidenceImage` for the dashboard-before and pump steps, and `Image.file(evidence.filePath)` for the after step;
  - PU-051 data cards built from the session's pump values, the saved `readings.before`, `started.tankLevelBeforeMl` and `started.station`, with the `odometerDrop` warning;
  - **Confirm data** (`continue`) uses the existing submit-and-complete; **Finish** (`finish`) when `stepSent`; **Retake** (`rescan`) rescans the after step;
  - `_afterView` in `presentation/pages/session/fuel_session_page.dart` passes the session and started data.
- [X] T311 [US1] Receipt (P9, PU-080–PU-083):
  - the new `lib/features/ciro_fuel/presentation/widgets/receipt_bank_card.dart` ports the card art and `_EmvChipLinesPainter` from `PROTO/lib/features/refueling/widgets/transaction/alrajhi_bank_card.dart`. Its only input is `amountHalalas`. The holder shows `•••• ••••` and the number `•••• •••• •••• ••••`. The bank and mada SVGs and the network label stay as drawn;
  - `presentation/pages/session/fuel_result_view.dart`: header `result.header` and `today_at`; the status pill; the card per data-model §7.4; `paid_to_station` only when completed; rows for liters, price per liter, `source` = `owner_card`, and `authorization` = the amount; **Back to home** (`result-home`) with the home SVG;
  - the result header's Close in `fuel_session_page.dart` calls `onHome`.

### 17.4 User Story 2: the owner's wallet card on Fuel home (P1)

**Independent test**: quickstart §8 step 12 in ar and en.

- [X] T312 [P] [US2] Widget tests in `test/features/ciro_fuel/presentation/pages/fuel_home_page_owner_test.dart` and `fuel_home_sides_test.dart`:
  - the logo image is centered and the avatar ring holds the person icon;
  - `wallet-balance` and both month figures are masked together, and `balance-toggle` shows them together;
  - `top-up` opens top-up;
  - no bank SVG anywhere in the home tree;
  - the sides and the switch are unchanged.
- [X] T313 [US2] `_TopBar` in `lib/features/ciro_fuel/presentation/pages/fuel_home_page.dart` (PU-090):
  - Back 40×40, white, radius 12, 8 % shadow and a 0.4 border;
  - `FuelLogo(height: 30)` centered;
  - an avatar ring: green 20, white 18, and `Icons.person_rounded` on `primaryLight` 16.
- [X] T314 [US2] Wallet card (PU-091–PU-093) in `lib/features/ciro_fuel/presentation/widgets/fuel_wallet_card.dart`:
  - port `WalletCardBackgroundPainter` and `WalletIconPainter` from `PROTO/lib/features/home/widgets/wallet_card_painters.dart`;
  - lay it out like the prototype's `wallet_card.dart`, `wallet_balance_section.dart` and `wallet_statistics_row.dart`: radius 28, `fuel_nozzle.png`, `home.wallet_title`, the eye, a white **Top up** pill with `plus.svg`, a divider and two stats;
  - `MaskedValue` for the balance and both figures;
  - no bank name or bank icon.
- [X] T315 [US2] The rest of the owner and driver sides (PU-094) in `lib/features/ciro_fuel/presentation/pages/fuel_home_page.dart`, `presentation/widgets/home_side_switch.dart`, `car_tile.dart`, `driver_tile.dart`, `transaction_tile.dart` and `section_header.dart`:
  - padding 18, card radius 22, section titles 18 w700;
  - the prototype icons where §9.3 has one;
  - keep every key.

### 17.5 Other screens, checks and exit

- [X] T316 [P] PU-100 restyle pass. The tokens already reach these files; fix the hard-coded sizes and radii, and the Material icons §9.3 replaces. Leave `pages/dev/` as it is. Files, under `lib/features/ciro_fuel/presentation/`:
  - `pages/cars/car_form_page.dart`, `car_detail_page.dart`, `invite_driver_page.dart`;
  - `pages/driver/invitations_page.dart`;
  - `pages/history/fuel_transactions_page.dart`, `fuel_transaction_detail_page.dart`, `evidence_viewer_page.dart`, `rejection_detail_page.dart`;
  - `pages/info/fuel_prices_page.dart`, `stations_page.dart`;
  - `pages/top_up/fuel_top_up_page.dart`, `fuel_checkout_webview_page.dart`;
  - `pages/start/fuel_qr_scan_page.dart`;
  - `pages/session/session_expired_view.dart`, `finishing_view.dart`;
  - `widgets/close_session_dialog.dart`, `low_balance_hint.dart`, `pump_warning_list.dart`, `rejection_reason_text.dart`, `fuel_error_text.dart`, `session_summary_card.dart`, `icon_box.dart`, `person_avatar.dart`, `car_photo.dart`, `evidence_image.dart`.
- [ ] T317 Frosted-glass frame check (R36, quickstart §8 step 5) on a mid-range Android phone. If raster time breaks SC-006, set `kFuelFrostedCamera = false` in `lib/features/ciro_fuel/presentation/widgets/fuel_style.dart`. Record the result under R36 in `specs/027-ciro-fuel/research.md`.
- [ ] T318 Phase 17 exit:
  - `flutter analyze` is clean and `flutter test test/features/ciro_fuel` passes;
  - quickstart §8 steps 1–14 pass on Android and on an iPhone;
  - screenshots of the 9 prototype screens in ar and en are in `specs/027-ciro-fuel/screenshots/phase-17/`;
  - the SC-015 side-by-side review is done;
  - SC-016: none of the prototype's sample values (`48,215`, `44.72`, `104.20`, `4417`, `كامري`, `أحمد علي`) appears in `lib/` or `assets/translations/`;
  - the product team's sign-off on the receipt's bank marks is noted here.
  - **Progress (2026-12-17)**: done here are analyze (no errors or warnings), `flutter test test/features/ciro_fuel` (1248 pass, 1 skipped; `fuel_error_messages_test` fails because it needs the backend source, as before Phase 17) and the SC-016 search (no matches; doc-comment examples were changed). Still open: quickstart §8 on Android and iPhone, the screenshots, the SC-015 review, the bank-mark sign-off, and T317.

**Checkpoint**: a driver fuels a car through screens that match the prototype side by side, every step is still sent online and on its own, and the owner sees the prototype's wallet card on Fuel home.

---

## Phase 18: Photo check, gauge reading and Ciro code (2026-12-18)

**Purpose**: fix what the 2026-12-18 laptop-screen test showed. The odometer read 5 km, the gauge and the Ciro code weren't read, and a photo of a screen passed as a live photo.
- Spec: [Session 2026-12-18](spec.md#session-2026-12-18), FR-044, FR-048, FR-049, FR-090 to FR-095, SC-018 to SC-022.
- Plan: [Photo check, gauge reading and Ciro code](plan.md#photo-check-gauge-reading-and-ciro-code-2026-12-18).
- Research: R47–R50. Data model: §8. Quickstart: §9. Backend: B-27, B-28.

**Rules for every task**: tests come first and fail first; widget tests run in en and ar at 2× text; every new text exists in both `assets/translations/en.json` and `ar.json`; every write is online only (FR-006).

### 18.1 Odometer fix (R50, FR-049, SC-022)

- [ ] T319 [US1] Export the 2026-12-18 frame (manual, on a device): in a release build with `ENABLE_DEV_TOOLS`, open the Smart camera lab, point it at the same laptop photo, and **Export**. Copy `{frame.jpg, ocr.json, expected.json}` to `test/features/ciro_fuel/data/ocr/fixtures/eval/2026-12-18-laptop/`, with the real odometer in `expected.json`. Record in R50 what ML Kit read, which confirms or corrects the split.
- [x] T320 [P] [US1] Parser tests in `test/features/ciro_fuel/data/ocr/dashboard_text_parser_test.dart`, with fixtures `fixtures/dashboard/split_*.json`:
  - `0482 5 km` on one line → 4825;
  - `0482` and `5 km` as two elements on one row → 4825;
  - `0482`, a `•` element, then `5 km` → 4825;
  - `ODO 12345 km` with `85 km` → odometer 12345, D.T.E. 85;
  - a `km` number of 1–2 digits never becomes the odometer when a number of 4 or more digits sits on the same row;
  - `TRIP 345.6` beside an odometer is still ignored;
  - the T319 frame (once exported) reads its full value. *(Open until T319; the display in the 2026-12-18 photo, `0482 15 km`, is covered by fixtures 49 and 50.)*
- [x] T321 [US1] Join split digits and rank long over short in `lib/features/ciro_fuel/data/ocr/dashboard_text_parser.dart` (and `number_normalizer.dart` if the join lives there), as R50 says. Makes T320 pass; T077 still passes. *(2026-12-19: a display in three parts (`0482 1 5 km`, the thin `1` apart) is joined too, up to 7 digits; it gave 4821 before. The iPhone test still locked on `5 km`: of the text variants tried, only `5 km` alone gives 5, so ML Kit missed `0482` there. T319's export will say why. Since then an odometer needs at least 3 digits as read, leading zeros included (`000005 km` reads 5): `5 km` or `ODO 0 km` alone gives no candidate and the camera keeps reading (R50). After the third iPhone test's debug log: 3 digits join a short number before `km` (`482 15 km` → 48215), and a number with a short one right after it that wasn't joined is never an odometer (`g482 15` gave 9482).)*
- [x] T322 [P] [US1] Registered-km warning (FR-049):
  - `OdometerCheck.belowRegistered` in `lib/features/ciro_fuel/domain/rules/odometer_check.dart`, tested in `test/features/ciro_fuel/domain/rules/odometer_check_test.dart`;
  - `PumpWarning.odometerBelowRegistered` raised by `DashboardCaptureCubit` on both dashboard steps from the session car's `lifetimeKm`, next to `odometerDrop`;
  - the warning row on the step 1 review and the step 4 recap;
  - text `fuel.capture.warn_odometer_below_registered` in en and ar;
  - cubit and widget tests.

### 18.2 Lab sets (R47, R48)

- [ ] T323 [US1] Lab export (`lib/features/ciro_fuel/presentation/bloc/smart_camera_lab_cubit.dart`, `pages/dev/smart_camera_lab_page.dart`): *(2026-12-19: `frame_luma.png`, `photo_check.json`, the `recaptured` label and the live photo check numbers are done; `gaugeEighths` waits for 18.5.)*
  - write `frame_luma.png`, the raw luma plane, lossless, beside `frame.jpg`;
  - `expected.json` gains `recaptured` (bool) and `gaugeEighths` (0–8 or null), set with two controls on the page before **Export**;
  - `smart_camera_lab_cubit_test.dart` covers both.
- [ ] T324 [US1] Collect the sets on both reference phones (manual):
  - `test/features/ciro_fuel/data/ocr/fixtures/eval/photo_check/`: at least 100 photos of screens (laptop, phone, tablet; dashboards and pumps; about 20, 40 and 70 cm; with and without 2× zoom) and at least 200 real frames (analog and digital dashboards, LCD and color-screen pumps, day and night);
  - `test/features/ciro_fuel/data/ocr/fixtures/eval/gauge/`: at least 100 step 1 frames with needle gauges marked E and F, labelled.

### 18.3 Photo check (R47, FR-090 to FR-092, SC-018)

- [x] T325 [P] [US1] `lib/features/ciro_fuel/data/ocr/fft.dart`: radix-2 1D and 2D FFT on `Float64List`, with `test/features/ciro_fuel/data/ocr/fft_test.dart` (a sine's peak lands in the right bin; 2D grid patterns give their peaks).
- [x] T326 [P] [US1] `test/features/ciro_fuel/data/ocr/photo_check_test.dart`, on synthetic luma frames:
  - a 3-px grid over the whole frame → suspected;
  - a grid only inside the guide box (a digital dashboard) → not suspected;
  - random texture → not suspected;
  - horizontal bands plus one grid patch → suspected;
  - a flat dark frame (fewer than 3 usable patches) → not suspected.
- [x] T327 [US1] `lib/features/ciro_fuel/data/ocr/photo_check.dart` (`PhotoCheck.inspect` → `PhotoCheckResult`, constants `T1`, `T2` and the patch layout). Makes T326 pass. *(2026-12-19: `t1` 12, `t2` 20 from the synthetic set; T329 replaces them with the lab set's.)*
- [x] T328 [US1] Pipeline hook: *(`photoCheck` seam on both readers; `PhotoCheck.run` returns at once for a frame smaller than one patch.)*
  - `MeterScanPipeline._onLock` runs the check in `Isolate.run` on the raw full frame, before the evidence is written, when `AppConstants.kFuelPhotoCheck` (new in `lib/core/theme/app_constants.dart`);
  - `PipelineUpdate.photoSuspected`, carried by both reader services into `DashboardReading` and `PumpReading` (data-model §8);
  - tests in `dashboard_reader_service_test.dart` and `pump_reader_service_test.dart` with a fake check.
- [ ] T329 [US1] `test/features/ciro_fuel/data/ocr/photo_check_eval_test.dart` (skipped when T324's folder is empty). It prints the catch rate and the false-alarm rate. Set `T1` and `T2` from it, record the numbers under R47, and apply the SC-018 gate: if it fails, `kFuelPhotoCheck = false`. *(2026-12-19: the test is written and skipped until T324 exports frames; setting `T1`/`T2` from it and the gate are still open. `kFuelPhotoCheck` is off by default since the iPhone test, where a laptop screen passed: switch it on only when this gate passes and T334–T337 ship.)*
- [x] T330 [P] [US1] Capture Cubit tests in `dashboard_capture_cubit_test.dart` and `pump_capture_cubit_test.dart`: *(In `capture_photo_check_test.dart`, for both Cubits.)*
  - suspected locks 1–3 → `CaptureSuspected(attempt)`, evidence deleted, scanning again;
  - the 4th → `CaptureLocked` with `photoSuspected: true`;
  - the count restarts when the step changes and doesn't touch failed attempts (FR-026);
  - a session already marked → accepted at once;
  - the owner's own car → the 4th accepted with no review call.
- [x] T331 [US1] `CaptureSuspected` in `presentation/bloc/capture_state.dart`; the count in `capture_cubit_base.dart`. Makes T330 pass. *(2026-12-19: built as `CaptureScanning.suspectedAttempt` plus `CaptureLocked.review` (`ReviewMark`), not a separate `CaptureSuspected` state, so the field chips keep updating under the message; data-model §8.3.)*
- [x] T332 [US1] Mark for review (FR-091): *(The backend answers 200, not 409, for a session already marked, so no special case is needed.)*
  - `FuelApi` route and `SessionRemoteDataSource.requestManualReview(id, reason)` → `POST /payment-verification/:id/manual-review`;
  - `FuelSessionRepository.requestOwnerReview(sessionId, CaptureStep)` with `ReviewReason.encode` (`domain/rules/review_reason.dart`); a 409 "already awaiting review" counts as marked;
  - the capture Cubits' submit marks first, then sends the step; a failed or offline mark sends nothing and keeps the locked state (FR-006);
  - tests for the body, the mapping and the order.
- [x] T333 [US1] Driver UI: *(Widget tests in `suspected_photo_ui_test.dart`. The result screen also says why it waits for the owner: `fuel.result.awaiting_owner_photo_body`.)*
  - `widgets/suspected_photo_banner.dart` over the camera, with the dashboard or pump wording (FR-090);
  - the locked review's header rule (FR-092, PU-030): "Data verified" only with no warning and no suspected photo, otherwise "Check the data"; a suspected photo shows the owner-review line instead of "Live camera photo";
  - the "needs the owner's review" notice after the 4th;
  - texts `fuel.capture.suspected_*` and `fuel.review.*` in en and ar;
  - widget tests.

### 18.4 Owner review (FR-093 to FR-095, SC-021)

- [ ] T334 [P] [US1] Domain and data:
  - `OwnerReview` (`domain/entities/owner_review.dart`), `FuelSession.ownerReview`, and `FuelSessionModel` reading `manualReview`;
  - `ReviewReason.decode` and its tests;
  - `FuelApi` routes and `SessionRemoteDataSource` methods for `GET /payment-verification/owner/reviews`, `GET /owner/reviews/:id`, and `POST /:id/manual-review/approve` and `/reject`;
  - repository `ownerReviews()`, `ownerReview(id)`, `approveReview(id, litersMl)`, `rejectReview(id, note)`;
  - `FuelErrorCode.reviewExpired` (410) and `reviewDecided` (409);
  - fixtures from API.md §9.
- [ ] T335 [US1] Driver result (FR-093, FR-095) in `fuel_result_cubit.dart` and `pages/session/fuel_result_view.dart`:
  - `manualReviewPending` shows the time left from `expiresAt` and keeps polling;
  - approved → payment;
  - `manual-review-rejected` → the owner's note plus FR-052;
  - expired → "the owner didn't answer in time";
  - `fake_async` tests.
- [ ] T336 [US1] Owner list (FR-094): `OwnerReviewsCubit` and a waiting-reviews banner at the top of the owner side of `fuel_home_page.dart`, refreshed on open and on the push; tests.
- [ ] T337 [US1] Review page (FR-094) `pages/reviews/owner_review_page.dart`, `OwnerReviewCubit` and the route `fuelOwnerReview` in `lib/core/routing/app_router.dart`:
  - car, driver, station, when it was sent and a countdown;
  - the reason, through `ReviewReason.decode`, in the app's own words or neutral words;
  - the three photos through `EvidenceImage`, opening the evidence viewer, and the read values;
  - **Approve** with liters filled in from the session (more than 0, up to 3 decimals, not above the tank capacity), showing the amount from `totalHalalas`;
  - **Reject** with an optional note (at most 500 characters);
  - decided and expired end states; online only;
  - cubit and widget tests.
- [ ] T338 [US1] Pushes: `ciroFuel.manualReviewRequested` (owner → review page) and `ciroFuel.manualReviewDecided` (driver → refresh the result) in the app's push handling, with tests.
- [ ] T339 [US4] "Approved by the owner after review", with when, on the transaction detail and as a badge on history rows (FR-095). It comes from `GET /payment-verification/owner/reviews/:id` by the transaction's `paymentVerificationId`. Tests.

### 18.5 Gauge reading (R48, FR-048, SC-019)

- [x] T340 [P] [US1] `test/features/ciro_fuel/data/ocr/gauge_reader_test.dart`, on synthetic crops with E and F elements: *(2026-12-19: also a half-circle gauge, an orange needle, tick marks, a white face, a sweep from E to F on three gauge shapes (never above ⌊8 × level − ½⌋, at most one eighth under) and `UprightCrop` turns. With T341's half-eighth margin, E, ½ and F read 0, 3 and 7, and 8/8 needs the tip past F.)*
  - a red needle at E, ½ and F, and at 3/8 → eighths 0, 4, 8 and 3 (rounded down);
  - no E/F pair → `null`;
  - a `½` that doesn't sit mid-sweep → `null`;
  - a white needle on a dark face;
  - an upright gauge (E below F).
- [x] T341 [US1] `lib/features/ciro_fuel/data/ocr/gauge_reader.dart` (`GaugeReader.read` → `GaugeCandidate?`). Makes T340 pass. *(2026-12-19: pixels through `data/ocr/pixel_source.dart` (`UprightCrop`, the crop in the text's coordinates). Beyond R48: the E–F line may lean up to 30°; bright pixels are tried when no red group is needle-shaped (a red band at E); near ½, where the needle runs along the bisector, the pivot comes from the needle's length (or the `½`'s side) instead of the crossing; levels are rounded down after taking half an eighth off (⌊8 × level − ½⌋: the 2026-12-19 iPhone frame read 1/8 at E with an allowance below each mark, and still 1/8 rounded strictly down, because the letters sit about 7–8° wider than the ticks; it now reads 0/8, so a needle on a mark reads the eighth below it); with the pivot on E–F (a half circle), the `½` tells the arc's side; a tip more than 0.15 past E or F is no reading. About 0.8 ms a frame on a desktop; T351 measures the phones.)*
- [x] T342 [US1] Pipeline and stabilizer: *(2026-12-19: `MeterScanPipeline.enrich` runs `readGaugeOf` on frames with an odometer; `DashboardReader.start(readGauge:)`. The stabilizer's give-up now keeps optional fields that are stable, so a flickering gauge doesn't cost a steady D.T.E. The lab always reads the gauge, in the taller box.)*
  - `ScanField.fuelGauge`, optional with the D.T.E. rule;
  - `DashboardCandidate.gauge`, read only on step 1 and only with `AppConstants.kFuelGaugeReading`;
  - `DashboardReading.gauge` (`GaugeLevel`) and `MarkedValue.fuelGauge`;
  - tests in `reading_stabilizer_test.dart` (a flickering gauge locks without it; a steady one locks with it) and in `dashboard_reader_service_test.dart`.
- [x] T343 [US1] Step 1 UI: *(2026-12-19: behind `AppConstants.kFuelGaugeReading`, off until T344 (`--dart-define=FUEL_GAUGE_READING=true`); `GuideBox.dashboardWithGauge`; `GaugeReadRow` with ⅛ ⅜ ⅝ ⅞ for the odd eighths and the picker's words for the quarters; texts `hint_dashboard_gauge`, `field_fuel_gauge`, `gauge_read_note`.)*
  - the guide box grows to about 86 % × 46 % on step 1 only, with the new hint;
  - a fuel gauge chip on step 1 (PU-021);
  - the gauge row read-only with its liters when read, the pick otherwise (PU-031, `widgets/gauge_picker.dart`);
  - the tank level from `GaugeLevel.levelMl`, saved in `before_reading_json.gaugeEighths`;
  - widget and cubit tests.
- [ ] T344 [US1] `test/features/ciro_fuel/data/ocr/gauge_eval_test.dart` on T324's gauge set. Record the read rate and the error under R48, and apply the SC-019 gate: if it fails, `kFuelGaugeReading = false`.

### 18.6 Ciro code required (R49, FR-044, SC-020)

- [ ] T345 [US2] B-27 backend in `../ciro-app-backend-local/src/modules/ciro-fuel/cars`:
  - `requireDashboardQr` (boolean, default `false`) on the car schema, `create-car.dto.ts` and update (main owner only);
  - returned by `/cars/me`, `/cars/me/driving`, `/cars/driving` and `/cars/:id`;
  - service, controller and e2e tests; API.md §5 updated.
- [ ] T346 [P] [US2] App data:
  - `Car.requireCiroCode`, `CarDraft.requireCiroCode`;
  - `CarModel` reads `requireDashboardQr`; when it is missing, the value is `false` and the setting is marked unavailable;
  - `CarsRemoteDataSource` sends it;
  - cache schema 6 `fuel_cars.require_ciro_code`, with an upgrade test (data-model §8.4).
- [ ] T347 [US2] **Require the Ciro code** switch on `car_form_page.dart` and `car_detail_page.dart`, main owner only, hidden while the setting is unavailable; `CarFormCubit` and `CarDetailCubit`; online only; texts; tests.
- [ ] T348 [US1] Required reading (`DashboardReaderService`, `MeterScanPipeline`):
  - when the code is required, keep streaming after a values lock without the car's code;
  - try `analyzeImage` on later same-value frames, at most one every 700 ms;
  - lock on the first frame with the car's code, which becomes the evidence;
  - `CiroCodeState` on `CaptureScanning`, with the hint after 3 s;
  - tests with a fake QR reader: missing → no lock; another car's code → `wrongCar` and no lock; a match → lock on that frame; `startId == null` → any code accepted (`readUnverified`); not required → unchanged.
- [ ] T349 [US1] Chips and review: the Ciro code chip's states (PU-021), and the vehicle row "matches" or "Ciro code read" (PU-032); widget tests.

### 18.6a Field test fixes (2026-12-19)

- [x] T353 [US1] Move-closer hint (R51, PU-022): `data/ocr/text_size.dart` (`TextSize.tooSmall`, `TextSizeHint`), `PipelineUpdate`/`ScanProgress`/`CaptureScanning.textTooSmall`, the pill text `move_closer` / `move_closer_zoom` as a live region, and step 1's gauge hint "Fill the frame with…". Tests in `text_size_test.dart`, `dashboard_reader_service_test.dart`, `dashboard_capture_cubit_test.dart` and `dashboard_capture_view_test.dart` (en and ar at 2×).
- [x] T354 [US1] Debug log of the recognized text (R51): `MeterScanPipeline` prints each new text with each line's position and height, the parser's candidate and the lock, in debug builds only. Tested with an overridden `debugPrint`.
- [x] T355 [US1] Focus (R52, PU-025): continuous autofocus and exposure when the camera opens; `ScanCamera.focusAt`; `CaptureCubitBase.focusAt`; `TapToFocus` with its ring; the `fuel.tips.focus` tip in the can't-read sheet (en, ar). Tests in `scan_camera_test.dart`, `tap_to_focus_test.dart`, `dashboard_capture_cubit_test.dart` and `dashboard_capture_view_test.dart`.
- [x] T356 [US1] The preview follows `ScanCamera.live`, so a rebuild while the camera is closed (app in the background) draws nothing instead of throwing (R52). Test in `scan_camera_test.dart`.
- [x] T357 [US1] Dashboard steps held sideways (R53, PU-026): capture locked to portrait up; `MeterScanPipeline.start(turnDegrees)`; `DashboardReader.start(sideways)`; `GuideBox.dashboardSideways` and `onPortraitPreview`; `SidewaysLayout`; `ClusterOutlinePainter`; `CaptureScreen(sideways)` with the turned header, controls column, chips and message, the turn cue while starting, and the turned tips card; `kFuelSidewaysDashboard`; strings `hint_dashboard_sideways` and `turn_phone` (en, ar). Tests in `scan_camera_test.dart`, `frame_cropper_test.dart`, `dashboard_reader_service_test.dart`, `dashboard_capture_cubit_test.dart`, `sideways_layout_test.dart` and `dashboard_capture_view_test.dart` (en and ar at 2×).
- [x] T358 [US1] 1080p for the dashboard steps behind `kFuelHdDashboard` (R54): `CaptureCubitBase.cameraPreset`, `veryHigh` in `DashboardCaptureCubit` when on. Test in `dashboard_capture_cubit_test.dart`.
- [x] T359 [US1] Bar fuel gauges (R54, FR-048): `BarGaugeReader`, tried before the needle; E–F pairs up to 16 glyph heights apart. Tests in `bar_gauge_reader_test.dart`, with the 2026-12-19 frame as a fixture.
- [ ] T360 [US1] On both reference phones: the frame time and heat with `FUEL_HD_DASHBOARD=true` (T110 method), and the bar reader's time per frame (≤ 6 ms, as T351). Turn `kFuelHdDashboard` on only if the frame time stays within SC-006. Record the numbers under R54.

### 18.7 Contracts, performance and exit

- [ ] T350 [P] Update the contracts:
  - `contracts/smart-camera.md`: §3 reader stream (gauge, `photoSuspected`, code retries), §4 lock rule (optional gauge, the code rule) and §5 states (`CaptureSuspected`, `ciroCode`);
  - `contracts/push-notifications.md`: the two review pushes;
  - `contracts/rest-api.md`: the manual review routes the app uses, and `requireDashboardQr`.
- [ ] T351 Performance on both reference phones (T110 method): the photo check per lock (target < 100 ms, in an isolate) and the gauge finder per frame (≤ 6 ms). Record the numbers under R47 and R48.
- [ ] T352 Phase 18 exit:
  - `flutter analyze` is clean and `flutter test test/features/ciro_fuel` passes;
  - backend tests for B-27 pass;
  - quickstart §9 steps 1–9 pass on Android and on an iPhone;
  - the 2026-12-18 laptop test, repeated, ends in owner review on the 4th try, and its odometer reads in full;
  - the SC-018 and SC-019 results are recorded, or their flags are off.

**Checkpoint**: a photo of a screen can't pass without the owner seeing it, the gauge fills the tank level on its own on common needle gauges, owners can require their car's Ciro code, and the odometer no longer locks on part of its number.

---

## Later / optional (not scheduled)

No tasks are scheduled here. Each item starts only when its gate is met.

- **Driver's own fuelings on the driver side** (from `/ciro-fuel-transactions/me/driven`): not in the spec yet; add a requirement before building it.
- **Gauge reading with a YOLO-nano model** (research R30):
  - **What**: a YOLOv8n or YOLO11n detector, exported as TFLite INT8 (about 2–3 MB) and run with `tflite_flutter` 0.12.1 (GPU delegate on iOS; NNAPI or GPU on Android). It reads the fuel and temperature gauges once, on the locked dashboard-after frame. It then **pre-selects** the gauge position.
  - **What stays the same**: the driver still confirms with one tap, FR-045 doesn't change, and `currentTankLevelLiters` still comes from the chosen position. It also gives an audit signal: tank level before and after, compared with the liters pumped.
  - **Training data**: 3–5k labelled dashboard frames from consenting evidence photos, which exist only once B-01 stores them.
  - **Start when**: field data from US1 shows the gauge pick is often wrong, or product wants an automatic check.
  - **Accept when**: the estimate is within ±⅛ tank in 90 % of a held-out set on the reference phones.
- *2026-12-18*: needle fuel gauges are read in Phase 18 (R48) without a model; the YOLO-nano item above stays for bar and digital gauges.
- **Recapture classifier** (research R47): a TFLite model, trained on T324's lab exports, that adds printed pictures to the photo check. Start when SC-018's printed-picture numbers show they get through.
- Backend, later: **B-28** (G-40): dashboard-before takes `dashboardQrValue` and `odometerKm`, checks the code when it is required, and compares the odometer with the car's last session.
- Seven-segment TFLite digit reader for the pump crop: only if the T112 go / no-go fails (plan Risk #1).
- Backend, later: B-19 (prices unavailable → 404), B-20 (server-side history paging, filters and totals; active and nearby stations), B-22 (asynchronous server re-check of pump numbers; needs sign-off), B-24 (a dedicated car-photo upload).
- Backend, conditional: B-21 (`qrCode` on start), only if printed stickers don't carry the tag id.
- ~~Backend, before release: G-38~~ Done in T268 (2026-12-16): `GET /cars/driving` no longer returns `nfcId` or `gpsId`. It still lists the car's other drivers.
- Pointing the wallet home's mock "Add amount" at the Fuel top-up flow (plan Risk #15).

---

## Dependencies and execution order

### Phase dependencies

| Phase | Needs | Notes |
|---|---|---|
| 1 Setup | — | T001 (amendment) is merged first. |
| 2 Foundational | Phase 1 | Blocks every story. T038 needs T001. |
| 3 Backend US1 | Phase 1 (T002) | Runs in parallel with Phase 4 §4.1. |
| 4 US1 §4.1 capture | Phase 2 | No backend. Ends with the T112 go / no-go. |
| 4 US1 §4.2–§4.7 | §4.1 and Phase 3 | Works against today's backend, but needs B-04 for the car header and B-02 for the payment status. |
| 5 Backend US2 | Phase 1 | Can run any time after Phase 3. |
| 6 US2 | Phase 2 | Phase 5 is needed only for the duplicate-plate message (FR-063) and the category on the car. |
| 7 Backend US3 | Phase 1 | **Blocking for US3.** |
| 8 US3 | Phase 2 and Phase 7 | |
| 9 Backend US4 | Phase 3 (B-04) | **Blocking for US4.** |
| 10 US4 | Phase 2 and Phase 9 | |
| 11 US1 completion | Phase 4, US2 (top-up), US4 (detail routes) | Backend T222–T226. T233–T236 wait for T226 (B-23). |
| 12 Polish | everything chosen for the release | T245 is the last task. |
| 13 Real UI | Phases 4–11 | Look only; behavior unchanged. |
| 14 API.md | Phase 13 | T262 waits for the backend team. |
| 15 Home sides | Phase 13 | |
| 16 Owner pairs the tag | Phase 6 (US2) and T268 (B-26) | T269–T274 run against the B-26 backend. |
| 17 Prototype UI | Phases 13–16 | 17.1 → 17.2 → 17.3 and 17.4 (independent of each other) → 17.5. T278 comes before T310. No backend task. |
| 18 Photo check, gauge, Ciro code | Phase 17; T345 (B-27) for 18.6 | 18.1 has no dependency. 18.2 comes before the gates T329 and T344. 18.4 needs T332. 18.6's app tasks need T345. T352 is last. |

### Story independence

- **US1** needs only Foundational plus its backend phase. It is testable with a seeded car (spec).
- **US2, US3 and US4** don't need US1 to work. They add to shared files that US1 creates (`fuel_home_cubit.dart`, `fuel_home_page.dart`, `app_router.dart`, the translation files). If a story is built before US1, it creates those files itself (T176).
- **Shared files mean sequential edits across stories**, not logical dependencies: `app_router.dart`, `assets/translations/*.json`, `fuel_home_*`, `car_detail_*` and `cars_remote_data_source.dart`.

### Within each section

- Tests → entities and rules → models → data sources → repositories → Cubits → widgets and pages → routes and translations → exit check.
- Within §4.1: A → B → C → D → E → F → G → H → I → J. C and D can start as soon as Phase 2 is done, because the parsers and the stabilizer are pure Dart.

---

## Parallel examples

### Phase 2

```text
T018 fuel_error_mapper_test   T020 fuel_api_test   T021 fuel_local_data_source_test
T022 fuel_units_test          T023 car_model_test  T024 station_and_prices_model_test
T025 auth logout order test   T026 backoff_poller_test
then: T027 enums · T028 failure · T029 car/person · T030 station/prices · T031 units · T032–T034 models/messages
```

### Phase 3 (backend US1) in parallel with Phase 4 §4.1 (capture)

```text
Backend dev:  T045, T046, T047, T049, T050 specs → T048 → T052, T053, T056, T057, T060 → T054, T055, T058, T059, T061 → T051 e2e → T062
App dev:      T063 → T064 → T065–T067 ; T068–T070 tests → T071–T074 ; T075–T078 fixtures/tests → T079–T081
```

### US1 §4.1 parsers and stabilizer (pure Dart, two people)

```text
Dev A: T075 fixtures → T076, T077 → T079 → T080
Dev B: T078 → T081 ; T082 → T083 ; T084
```

### US1 §4.2

```text
T113 session model test · T114 rules tests · T115 tag id test · T116 session repo test · T117 stations repo test
then: T118 entities · T119 rules · T120 model · T121 interfaces · T122 NFC reader · T123 position reader
```

### US2

```text
T165 model tests · T166 rule tests · T167 cars repo test · T168 top-up repo test · T169 cubit tests
then: T170 entities · T171 rules · T172 models · T174 top-up remote ; later T177–T180 widgets and pages
```

### US3

```text
T191 model tests · T192 repo test · T193 cubit tests → T194 types → T195 → T196 → T197 invite page · T198 invitations page
```

### US4

```text
T208 · T209 · T210 tests → T211 entities · T212 model → T213 → T214 evidence · T215 list · T216 detail · T217 prices/stations
```

---

### Phase 17 (prototype UI)

```text
After T279 (tokens), in parallel: T280 tests, then T281–T290, one shared widget each.
After 17.2, two people:
  A (US1): T291–T296 tests → T297 → T298–T302 (data) → T303–T304 → T305–T311 (screens)
  B (US2): T312 tests → T313–T315
T277 (texts) and T278 (image access check) run in parallel with all of 17.2.
```

## Implementation strategy

### MVP first (User Story 1)

1. Phase 1 Setup, with T001 merged first.
2. Phase 2 Foundational.
3. In parallel: Phase 3 (backend US1) and Phase 4 §4.1 (smart camera).
4. **Stop at T112** (ML Kit go / no-go). If it fails, switch to the seven-segment fallback before building the flow.
5. Phase 4 §4.2–§4.7, then T158: quickstart §4 on a device. This is the MVP demo: the owner fuels their own car.

### Incremental delivery

1. US1 MVP → demo.
2. Phase 5 + US2 → owners register cars and top up.
3. Phase 7 + US3 → drivers.
4. Phase 9 + US4 → history, prices, stations.
5. Phase 11 → P1 release completeness: pushes, cancel, driver hint, and owner requests once B-23 is published.
6. Phase 12 → polish, ending with the real-phone NFC check (T245).

### Parallel team

- **Backend dev**: Phases 3, 5, 7 and 9 in order, ahead of the app.
- **App dev A**: §4.1 smart camera, then §4.5 steps.
- **App dev B**: Phase 2 data layer, then §4.2–§4.4, then US2.
- **After the MVP**: US3 and US4 can be built side by side. Coordinate edits to the shared files.

---

## Requirement coverage (quick map)

| Requirements | Tasks |
|---|---|
| FR-001–FR-008 (general) | T014, T015, T041, T042, T153, T176, T238, T263–T267 (FR-002 sides) |
| FR-010–FR-016 (start) | T122, T123, T126–T132, T182, T231 |
| FR-020–FR-030 (smart camera) | T063–T112 |
| FR-031–FR-039 (owner requests) | T226, T233–T236 |
| FR-035–FR-047 (steps) | T105, T106, T114, T119, T138–T146 |
| FR-050–FR-058 (outcome, payment, pushes) | T147–T151, T224, T227–T230 |
| FR-056–FR-057 (resume, close) | T133–T137, T232 |
| FR-060–FR-068 (owner and cars) | T165–T184 |
| FR-069 (owner pairs the tag) | T268–T275 |
| FR-070–FR-075 (drivers) | T191–T204, T265 (FR-075 on the driver side) |
| FR-080–FR-085 (history, prices, stations) | T208–T221 |
| SC-005, SC-006 (offline, smooth preview) | T110, T245 |
| SC-002 (lock time) | T107–T112 |
| SC-003, SC-004 (accuracy, sent = photo) | T108, T112 (lab), T244 (audit) |
| SC-011 (no queued sends) | T116, T138 |
| Constitution V-A step 8 | T001, T021, T025, T038, T039, T243 |
| PU-001–PU-007 (look, language, headers) | T276, T277, T279–T290, T316 |
| PU-010–PU-013 (start) | T289, T304, T305 |
| PU-020–PU-024 (cameras) | T283–T286, T298–T300, T306, T317 |
| PU-030–PU-032 (step 1 review) | T297–T299, T302, T307 |
| PU-040–PU-041 (fueling) | T297, T303, T308 |
| PU-050–PU-053 (pump and step 4 reviews) | T278, T301, T309, T310 |
| PU-080–PU-083 (receipt) | T290, T311 |
| PU-090–PU-094 (home) | T281, T288, T313–T315 |
| PU-100–PU-101, SC-015–SC-017 | T316, T318 |
| FR-044, SC-020 (Ciro code required) | T345–T349 |
| FR-048, SC-019 (gauge reading), FR-030, FR-045 changes | T323, T324, T340–T344 |
| FR-049, SC-022 (odometer fix) | T319–T322 |
| FR-090–FR-092, SC-018 (photo check) | T323–T333, T351 |
| FR-093–FR-095, SC-021 (owner review) | T332, T334–T339 |
| Phase 18 contracts and exit | T350, T352 |

---

## Notes

- [P] = different files and no unfinished dependency inside the section.
- Every backend task names a path under `../ciro-app-backend-local` (see "Repos" at the top for why not `../chat-app-backend`).
- No task adds manual entry for the driver. The only typed numbers are the owner's pump entry (T236) and the liters the owner approves in a review (T337).
- Regenerate `injection.config.dart` after adding injectable classes (T016, T043, T158, T183, T203, T220).
- Commit after each task or logical group. Stop at any checkpoint to check that story on its own.
