# Quickstart: Ciro Fuel (027)

How to set up, run and check each delivery phase on its own. Phases are defined in [plan.md](plan.md#delivery-phases).

Repos:
- app: this repo, branch `027-ciro-fuel`;
- backend: `../ciro-app-backend-local`, branch `027-ciro-fuel`.

## 1. Phase 0: setup and build

### 1.1 Toolchain

Flutter **3.41.9** / Dart **3.11.5**, as pinned today. Do not upgrade Flutter in this feature: the ML Kit pins depend on it (research F18).

### 1.2 Packages (`pubspec.yaml`)

```yaml
google_mlkit_text_recognition: 0.16.0   # exact pin; pulls google_mlkit_commons 0.12.0
nfc_manager: 4.4.0                       # exact pin
webview_flutter: 4.14.1                  # exact pin
# unchanged: camera ^0.11.1 (0.11.4), mobile_scanner ^7.3.0, geolocator, permission_handler, image, url_launcher
```

Then:

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # regenerates lib/core/di/injection.config.dart
```

### 1.3 iOS 15.5

1. `ios/Podfile`: `platform :ios, '15.5'`. In `post_install`, set `config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.5'`.
2. Add the ML Kit Apple Silicon simulator helper from `google_mlkit_commons` (its README, section "Apple Silicon simulator"):
   ```ruby
   require File.expand_path('.symlinks/plugins/google_mlkit_commons/ios/scripts/apple_silicon_simulator', __dir__)
   # inside post_install:
   mlkit_apple_silicon_simulator_patch(installer)
   ```
3. Xcode → Runner targets → iOS Deployment Target **15.5**.
4. `cd ios && pod install`.

### 1.4 NFC capability (iOS)

Developer portal → App ID → enable **NFC Tag Reading** → regenerate the profiles. Add the entitlement and `Info.plist` keys from [contracts/nfc-qr.md §4](contracts/nfc-qr.md#4-platform-configuration).

At the **first TestFlight upload**, check that App Store Connect accepts `com.apple.developer.nfc.readersession.formats = [TAG]`.

### 1.5 Check Phase 0

- `flutter analyze` is clean and `flutter test` passes.
- `flutter build apk --split-per-abi` and `flutter build ios` both succeed.
- **Size delta**: compare `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` with the `main` branch build, and the iOS `.ipa` the same way. Record both numbers in the PR (research R3).
- `flutter run` on an Apple Silicon simulator still starts (simulator helper).
- The 026 child "scan to link" screen still scans a QR (mobile_scanner unchanged).
- Logout with an empty fuel cache works; V-A step 8 runs (debug log `[AuthCubit] fuel cache cleared`).

## 2. Backend, local

### 2.1 Run it

```bash
cd ../ciro-app-backend-local
docker compose -f docker-compose.local.yml up -d     # API on :3000, Mongo replica set, Redis
```

Useful `.env` values for testing:

```dotenv
CIRO_FUEL_PAYMENT_VERIFICATION_SESSION_TTL_MS=180000    # 3 min, to test expiry quickly
ADMIN_API_KEY=dev-admin-key
# Optional, top-up only (sandbox):
EDFAPAY_API_KEY=…
EDFAPAY_SUCCESS_URL=https://ciro.chat/fuel/top-up/return?ok=1
EDFAPAY_FAILURE_URL=https://ciro.chat/fuel/top-up/return?ok=0
EDFAPAY_WEBHOOK_SECRET=…
```

App `.env`:
- `API_URL=http://<lan-ip>:3000`, or the ngrok URL;
- `EDFAPAY_RETURN_URL_PREFIXES=https://ciro.chat/fuel/top-up/return`.

### 2.2 Seed (curl)

Sign in on the phone first, then get `TOKEN` (the access token) and `ME` (your user id) from a debug log. Until B-03 most fuel routes need no token; send it anyway.

```bash
API=http://localhost:3000; H='Content-Type: application/json'; AUTH="Authorization: Bearer $TOKEN"

# Published prices (no auth until B-03)
curl -sX PUT $API/fuel-prices -H "$H" -d '{"gasoline_91":2.18,"gasoline_95":2.33,"gasoline_98":2.70,"diesel":1.66,"kerosene":1.04}'

# A station at YOUR current position (10 m radius until B-10). Use a GPS app reading taken where you will test.
curl -sX POST $API/stations -H "$H" -d '{"name":"Test Station","address":"Desk","lat":24.71136,"lng":46.67530,"fuelTypes":["gasoline_91","gasoline_95","diesel"]}'

# A car you own (photo URL can be any uploaded file for seeding)
CAR=$(curl -sX POST $API/cars -H "$H" -d "{\"brand\":\"Toyota\",\"model\":\"Camry\",\"licensePlate\":\"ABD 1234\",\"vehicleCategory\":\"sedan\",\"fuelType\":\"gasoline_95\",\"lifeTimeKilometers\":152000,\"tankCapacity\":60,\"image\":\"/uploads/seed.jpg\",\"owner\":\"$ME\"}" | jq -r .data.id)

# Pair your test tag: read its UID on the phone (Smart camera lab → "Read tag", or the start screen's debug log)
curl -sX PUT $API/cars/admin/$CAR -H "$H" -d '{"nfcId":"04A23B1C5D6E80"}'

# Money in the wallet (026 dev route; JWT + admin key; non-production only)
curl -sX POST $API/dev/wallet/simulate/top-up -H "$H" -H "$AUTH" -H 'x-admin-key: dev-admin-key' -d '{"amountHalalas":50000}'
```

QR fallback test: print a QR code with the text `ciro-fuel:car:04A23B1C5D6E80` (any QR generator) and put it on the dashboard.

### 2.3 Check the session API with curl (Phase 2 exit, no app)

```bash
SID=$(curl -sX POST $API/payment-verification -H "$H" -H "$AUTH" -d '{"nfcId":"04A23B1C5D6E80","lat":24.71136,"lng":46.67530}' | jq -r .data.id)
curl -sX POST $API/payment-verification/$SID/dashboard-before -H "$AUTH" -F file=@dash.jpg -F odometerKm=152340 -F distanceToEmptyKm=80 -F ocrRaw='ODO 152340 km'
curl -sX POST $API/payment-verification/$SID/pump-reading   -H "$AUTH" -F file=@pump.jpg -F fuelType=gasoline_95 -F liters=44.72 -F unitPrice=2.33 -F totalAmount=104.20
curl -sX POST $API/payment-verification/$SID/dashboard-after -H "$AUTH" -F file=@dash2.jpg -F currentTankLevelLiters=45 -F odometerKm=152342
curl -sX POST $API/payment-verification/$SID/complete -H "$AUTH" | jq '.data | {status, rejectionReasons, fuelTransaction}'
```

Expected:
- `accepted`, with `fuelTransaction` (B-02) moving from `pending` to `completed` within about 2 minutes (the sweep interval);
- with `unitPrice=2.18`: `rejected` with `unit-price-mismatch`;
- with a wallet below the amount: the transaction becomes `failed`, with `failureReason: insufficient_balance` after B-12.

### 2.4 Evidence image route (F6), check first

```bash
curl -s -D - -o out.bin $API/payment-verification/$SID/images/pump -H "$AUTH" | head -5; file out.bin
```

`out.bin` must be `JPEG image data`. If it is JSON (`{"success":true,…}`), B-04's interceptor fix is needed before the app shows evidence photos.

## 3. Phase 1: smart camera alone (no backend)

Build with dev tools: `flutter run --release --dart-define=ENABLE_DEV_TOOLS=true`, then **Wallet → (dev) → Smart camera lab**. Release mode, because ML Kit timings in debug mode mean nothing.

| Check | How | Pass |
|---|---|---|
| Offline (SC-005) | Airplane mode on, then scan a dashboard and a pump display | Values lock; nothing sent; no error |
| Lock rule (FR-022) | Watch the field chips | Each goes notFound → reading → locked; one haptic; the photo is the frame read |
| No D.T.E. | A dashboard without range | Locks on the odometer alone in ≤ about 1.5 s more |
| Rescan (FR-024) | Tap Rescan after a lock | Values and photo cleared; reading restarts |
| Tips (FR-025) | Point at a blank wall for 10 s | Tips + Rescan; attempt count 1; after 3, the "Can't read" layout |
| Preview smooth (SC-006) | DevTools performance overlay on the **reference phones** | No pipeline-caused jank; overlay p90 UI work ≤ 8 ms |
| Torch (FR-027) | Toggle | Works; survives a Rescan |
| Background | Lock the phone mid-scan, then unlock | Camera rebuilt; scanning resumes; no crash |
| Field pilot (SC-002 pre-check) | 20 dashboards + 20 pump displays at 3 or more stations (LCD seven-segment included) | Lock ≤ 5 s in ≥ 90 %; exported set saved |
| Accuracy (SC-003 pre-check) | `flutter test test/features/ciro_fuel/data/ocr/eval_test.dart` on the exported set | ≥ 98 % of locks equal the human reading. **Below that, stop and apply Risk #1's fallback.** |

Unit tests: `flutter test test/features/ciro_fuel/data/ocr test/features/ciro_fuel/domain`.

## 4. Phase 3: fueling flow (P1) on a device

Use the seeded owner, car, station and tag (§2.2). The owner fuels their own car; no invitation is needed.

1. **Start**: Wallet → Ciro Fuel → **Start fueling** → read the four steps → tap the tag. The car photo, brand, model, plate, fuel type and the station name and address show. Dashboard-before opens.
2. **Outside the 10 m radius** (walk away): the "must be at a Ciro Fuel partner station" message. Location off: an explanation and a Settings link.
3. **Dashboard before**: lock → Continue. Repeat with Wi-Fi off: "needs a connection", values stay, **Continue** works once back online (FR-006).
4. **Fuel to ask for** shows `95` and SAR 2.33 (FR-037).
5. **Pump**: show a pump photo on a second screen (or a real pump). Lock → warnings when the price ≠ 2.33 or the total ≠ liters × price (FR-042). Continue.
6. **Dashboard after**: lock, pick ¾ → shows 45.000 L for a 60 L tank (FR-045) → Continue sends the step **and** finishes (FR-047).
7. **Result**: accepted, the status goes "Waiting to pay" → "Paying" → "Paid" by itself (SC-009, ≤ 10 s after the server changes). Rejected run: every reason listed (FR-053), "no payment was made", **Start again**.
8. **Resume (SC-008)**: kill the app after step 3 and reopen Ciro Fuel within the TTL. You land on the pump step, with earlier steps done.
9. **Expiry**: with TTL = 3 min, wait and reopen. The expired message (FR-054); the active-session row is cleared.
10. **QR fallback**: on a phone without NFC (or Android with NFC off), **Scan car QR code** → the same start. A random QR code shows "not a Ciro Fuel car code".
11. **Close mid-session (FR-057)**: X → a confirmation explaining the 30-minute lock.
12. **RTL**: repeat steps 1–7 in Arabic (SC-012).

## 5. Phase 4: owner cars and top-up (P2)

- Add a car with every field + a camera photo (SC-010, < 2 min) → it appears with its photo.
- Plate `AB1 234` → format help. `أبد ABC` → mixed-script message. A duplicate plate → "already registered" (needs B-18; before that, the generic error).
- Change the category → it shows on the car. Edit tank capacity → it shows everywhere. Delete → confirmation → gone.
- Car without a tag: "can't be fueled until Ciro pairs a tag".
- Offline: cars shown with "last updated"; add, edit and delete say they need a connection.
- **Top-up** (sandbox EdfaPay): amount 50 → Pay → webview on `*.edfapay.com` → sandbox card → it returns by itself → "Topped up" → balance + SAR 50. Kill the app during the webview, reopen the top-up → status polled to its final value. Pay twice quickly → one checkout (same `Idempotency-Key`).

## 6. Phases 5–7

- **Drivers (P3)**, two phones, needs B-05…B-08: invite the second user → they accept → the car is in their "My cars" → their tag tap starts a session → the owner removes them → their next tap is refused (`notDriverOfCar`). Repeat with a rejection, then re-invite.
- **History (P4)**, needs B-16: one accepted and one failed fueling → list newest first, filters (car, driver, month, status), detail with three photos full screen, monthly totals count only completed payments. Prices screen shows 5 types with 2 decimals and "last updated". Stations: nearest first with distances; with location denied, sorted by name.
- **Notifications and requests (Phase 7)**: a driver's fueling, paid → the owner gets a push; tapping opens the transaction. Rejected → push → reasons screen. An insufficient balance → "Top up your Ciro wallet" push + a home banner. Skip and pump entry per the backend's published contract.

## 7. Logout

With cars, transactions, an open session and viewed evidence photos: log out, then log in as another user.

Expected:
- Ciro Fuel shows nothing from the first user;
- `ciro_fuel.db` tables are empty;
- `tmp/fuel_evidence/` is gone;
- the evidence image cache is empty (V-A step 8).

## 8. Prototype UI (2026-12-17)

Spec: [Prototype UI](spec.md#prototype-ui-2026-12-17) · Plan: [Prototype UI](plan.md#prototype-ui-2026-12-17). Use the seeded backend (§2.2), one car with a tag and a tank capacity, a release build, a mid-range Android phone and an iPhone. Run every check in Arabic and English.

1. **Tests**: `flutter analyze` clean; `flutter test test/features/ciro_fuel` passes (en + ar at 2× text).
2. **Image access (R40)**: as the driver, open a session, send step 1, then `GET /payment-verification/<id>/images/dashboard-before` with the driver's token → 200 with an image. If it's 403, stop and switch R40 to the fallback before building the step 4 recap.
3. **Start (PU-010–PU-013)**: with exactly one fuelable car, the vehicle card names it before the tap; with two, it shows "Tap the car tag to identify the car". **Start** asks for the tag; the camera opens only after the session opens.
4. **Cameras (PU-020–PU-024)**:
   - there is no shutter, and the ring sits in its place;
   - the chips are Ciro code, odometer and range (step 1), amount, liters and price per liter (pump), odometer and range (step 3), and there is no gauge chip;
   - the zoom toggle shows 2× and the guide box still frames the same area on both phones;
   - zoom is back to 1× when the next step's camera opens;
   - the tips sheet has three tips and **Got it**.
5. **Frame time (R36)**: on the Android phone, profile a pump scan with the frosted buttons on. If raster time pushes past SC-006, switch to the plain translucent buttons.
6. **Step 1 review (PU-030–PU-032)**: green labels sit on the odometer digits and on the Ciro code; "matches" shows when the sticker belongs to the car; **Next** is disabled until a gauge position is picked; no "needs about N L".
7. **Fueling (PU-041)**: with the gauge at ¼ on a 60 L tank, the card shows about 45 L and that times the published price; a car with no capacity hides both estimates.
8. **Pump review (PU-052)**: a pump price that differs from the published price shows a warning row; **Next** sends the pump step (offline: nothing is sent, and the message says a connection is needed).
9. **Step 4 review (PU-050–PU-053)**:
   - the tabs and carousel stay in step;
   - the before and pump photos load from the server;
   - an odometer lower than before shows the drop warning (FR-046);
   - **Retake** reopens only the odometer-after camera;
   - **Confirm data** finishes the session.
10. **Resume**: kill the app on the step 4 review and reopen. The recap is unchanged on the same phone. On a second phone signed in as the same driver, odometer-before shows "—" and the Ciro code row is hidden.
11. **Receipt (PU-080–PU-083, data-model §7.4)**:
    - the bank card shows the amount, masked holder and masked number;
    - "Paid to the station" appears only after completion;
    - rows say "Owner's card" and "Authorization amount";
    - a failed payment hides the card;
    - Close and **Back to home** both go to Fuel home.
12. **Home (PU-090–PU-094)**:
    - the logo image is centered and the avatar ring holds the person icon;
    - the eye shows and hides the balance and both month figures together;
    - **Top up** opens top-up;
    - there are no bank marks on the home card;
    - owner, driver and both sides behave as in §6.
13. **Everything else (PU-100)**: walk every other Fuel screen and its loading, empty, offline and error states. They use the new tokens, with no clipped text at the largest size.
14. **Side by side (SC-015, SC-016)**: screenshots of the 9 prototype screens in ar and en into `screenshots/phase-17/`. Compare with the prototype. The only differences are the ones SC-015 lists, and no sample value appears.

## 9. Photo check, gauge and Ciro code (2026-12-18)

Spec: Session 2026-12-18, FR-044, FR-048, FR-049, FR-090 to FR-095. Plan: Phase 18. Two phones (owner and driver), the backend with B-27, one test car with a needle fuel gauge marked E and F, its Ciro code on the dashboard, and a laptop showing a photo of that dashboard.

1. **Odometer (FR-049, SC-022)**: on the real dashboard, step 1 reads the full odometer. Point it at a dashboard whose odometer is below the car's registered km: the review warns and suggests Rescan, and **Next** still works.
2. **Gauge (FR-048)**: the step 1 gauge chip turns green and the gauge row shows the level in eighths, read-only, with its liters. Cover the gauge with a hand and rescan: the row asks for a pick, and **Next** waits for it.
3. **Ciro code required (FR-044)**: as the owner, turn on **Require the Ciro code** for the car. As the driver, cover the code: step 1 doesn't lock and the chip says the code isn't found. Show another car's code: the chip says it isn't this car's. Uncover it: the step locks.
4. **Photo of a screen (FR-090, FR-091)**: as the driver, point step 1 at the laptop. Each of the first 3 locks shows "This looks like a photo of a screen…" and reading restarts. The 4th locks; the review doesn't say "Data verified" or "Live camera photo", and the driver is told the owner must review. Finish the session normally.
5. **Waiting (FR-093)**: the driver's result says it is waiting for the owner's review, with the time left.
6. **Owner review (FR-094)**: the owner gets a push and sees the review at the top of Fuel home. The review shows the reason, the three photos and the read values. Approve with the liters filled in: the driver's result moves to the payment, and the history shows "Approved by the owner after review".
7. **Reject and time out (FR-095)**: repeat 4–5 and reject with a note: the driver sees the note and "pay the station another way". Repeat once more and wait 10 minutes: the driver sees that the owner didn't answer in time.
8. **Owner's own car (FR-091)**: as the owner, point step 1 at the laptop 4 times: the 4th is accepted and the session isn't marked.
9. **Real screens (SC-018)**: a car with a digital dashboard and a pump with a color screen lock without any suspected-photo message.
