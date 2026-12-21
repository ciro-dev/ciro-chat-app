# Smart camera contract (027)

The internal contract between the capture Cubits (presentation), the reader interfaces (domain) and the ML Kit pipeline (data). It pins the behaviour the spec's FR-020 to FR-030 depend on, so each piece can be built and tested separately. Decisions and alternatives are in research R3–R12.

## 1. Pieces and where they live

```text
presentation/bloc/dashboard_capture_cubit.dart   ─┐ owns: ScanCamera.open/close, timers, attempts, submit
presentation/bloc/pump_capture_cubit.dart        ─┘ talks to: DashboardReader / PumpReader (domain), FuelSessionRepository

domain/services/dashboard_reader.dart   abstract: Stream<ScanProgress<DashboardReading>> start(GuideBox, {readQr, sideways}); stop()
domain/services/pump_reader.dart        abstract: Stream<ScanProgress<PumpReading>> start(GuideBox); stop()
domain/services/qr_image_reader.dart    abstract: Future<String?> readQr(String jpegPath)

data/ocr/dashboard_reader_service.dart  @Injectable(as: DashboardReader)  ─┐ shared pipeline: MeterScanPipeline<C>
data/ocr/pump_reader_service.dart       @Injectable(as: PumpReader)       ─┘
data/ocr/meter_scan_pipeline.dart       frame gate → crop → InputImage → TextRecognizer → OcrSnapshot → parser → stabilizer
data/ocr/frame_gate.dart                one in flight, ≥ 200 ms between starts, drop while busy
data/ocr/guide_box_mapper.dart          preview rect → buffer IntRect (pure)
data/ocr/frame_cropper.dart             NV21 / BGRA8888 crop (pure, isolate-ready)
data/ocr/input_image_factory.dart       crop → InputImage.fromBytes(metadata)
data/ocr/ocr_snapshot.dart              RecognizedText → OcrSnapshot (the only ML Kit type mapping)
data/ocr/number_normalizer.dart         digits, separators, confusions (pure)
data/ocr/dashboard_text_parser.dart     OcrSnapshot → DashboardCandidate? (pure)
data/ocr/pump_text_parser.dart          OcrSnapshot → PumpCandidate? (pure)
data/ocr/reading_stabilizer.dart        candidates → field states + lock (pure)
data/ocr/evidence_encoder.dart          frame bytes → upright JPEG in Isolate.run
data/devices/mobile_scanner_qr_image_reader.dart  @Injectable(as: QrImageReader)

core/services/scan_camera.dart          @lazySingleton: CameraController owner (open/close/frames/torch)
```

## 2. `ScanCamera` (core)

| Member | Contract |
|---|---|
| `Future<void> open({ResolutionPreset preset})` | Back camera, `ResolutionPreset.high` unless `preset` says otherwise, `enableAudio: false`, `ImageFormatGroup.nv21` on Android or `bgra8888` on iOS. Throws `CameraAccessDenied` when permission is missing. Opening twice without `close()` is a no-op. *(2026-12-19, R52)* Then turns on continuous autofocus and exposure, aimed at the middle; a camera that can't still opens. *(2026-12-20, R53)* First, it locks the capture orientation to portrait up, so the frames never turn with the phone. *(R54)* The Cubit passes its `cameraPreset`: `veryHigh` on the dashboard steps when `kFuelHdDashboard` is on. |
| `CameraController get controller` | Valid between `open()` and `close()`; used only for `CameraPreview`. |
| `ValueListenable<CameraController?> live` | *(2026-12-19, R52)* The open controller, or null while closed. The preview builds from it, not from the Cubit's state, so it never draws a closed camera. |
| `Size? get portraitPreviewSize` | *(2026-12-19)* The preview's size on the portrait screen; null while closed. |
| `Future<bool> focusAt(Offset point)` | *(2026-12-19, R52)* Focus and exposure points at `point` of the preview, (0, 0) top left to (1, 1) bottom right, clamped; focus stays continuous. False when closed or not supported. |
| `Stream<CameraImage> frames()` | Calls `startImageStream`. **Single subscription.** Cancelling it calls `stopImageStream`. |
| `Future<void> stopFrames()` | Idempotent. |
| `Future<void> setTorch(bool on)` | `FlashMode.torch` / `off`. |
| `int get sensorOrientation` | From the camera description. |
| `Future<void> close()` | Stops frames, disposes the controller. Idempotent. Called from the Cubit's `close()` and when the app goes inactive. |

## 3. Reader stream (`start`)

1. The reader subscribes to `ScanCamera.frames()`.
2. **Frame gate**: if a frame is in flight, or less than 200 ms has passed since the last start, the frame is **dropped**. Nothing is queued.
3. For each accepted frame, synchronously, before the callback returns:
   - copy the **crop** (R6, R7) into a new buffer;
   - copy the **full frame** into a ring of 3, keyed by frame number.
4. `TextRecognizer(script: latin).processImage(InputImage.fromBytes(crop, metadata))`, then `OcrSnapshot.from(recognized)`. Lines whose box falls outside the crop are dropped (safety net).
5. Parser → candidate or `null`. Stabilizer → field states. **Emit `ScanProgress`** only when the field states change (no per-frame rebuilds), or when `textTooSmall` does (R51: on or off after 2 frames in a row agree).
6. **On lock**:
   1. cancel the frame subscription (`stopImageStream`);
   2. take the ring entry of the **third** equal frame;
   3. `EvidenceEncoder` → JPEG file;
   4. `ocrRaw` = that frame's snapshot text, joined with `\n`, ≤ 4,000 characters;
   5. if `readQr`, call `QrImageReader.readQr(jpegPath)` and put the result in `DashboardReading.qrValue`;
   6. emit `ScanProgress(locked: reading, evidence: …)`;
   7. close the stream.
7. `stop()` cancels everything, closes nothing it doesn't own, and doesn't delete files. The Cubit owns evidence files.
8. Errors from ML Kit on a single frame are logged (`debugPrint`) and the frame is skipped. Three in a row end the stream with an error, and the Cubit shows `error(ocrUnavailable)`.

The recognizer is created per `start()` and closed when the stream ends. A fresh one per scan avoids state leaking between steps, and its creation cost is small next to a scan.

*(2026-12-20, R53)* **Held sideways**: `DashboardReader.start(box, sideways: true)` takes the box on the landscape layout and passes `box.onPortraitPreview` and `turnDegrees: 270` to `MeterScanPipeline.start`. The box maps to the buffer with the frame's own rotation; the crop is turned, and the recognizer, `UprightCrop`, the evidence photo and the marks use that rotation plus `turnDegrees`. *(R54)* On step 1 the gauge is read by `BarGaugeReader` first, then by the needle reader.

## 4. Lock rule (stabilizer)

| Step | Required fields | Lock when |
|---|---|---|
| Dashboard (before and after) | `odometer`; `dte` only when read in any of the last 3 frames | All required fields equal in the **same 3 consecutive processed frames**. If the odometer has been equal for 6 frames and D.T.E. still isn't stable, lock with `dteKm: null`. |
| Pump | `liters`, `unitPrice`, `total` | All three equal in the same 3 consecutive processed frames. |

Field state per frame:
- `notFound`: no value in the current frame;
- `reading`: a value, with a streak below 3;
- `locked`: set for every field at the moment of the lock.

A frame where a required field is `null` resets that field's streak (strict "in a row").

## 5. Capture Cubit state (presentation)

```dart
sealed class CaptureState extends Equatable {}
final class CaptureInitializing extends CaptureState {}
final class CaptureScanning extends CaptureState { final Map<ScanField, ScanFieldState> fields; final bool torchOn; }
final class CaptureLocked<R> extends CaptureState {
  final R reading; final EvidencePhoto evidence;
  final Set<PumpWarning> warnings;          // pump; dashboard-after uses odometerDrop
  final GaugePosition? gauge;               // dashboard-after only; null until picked
  final SubmitState submit;                 // idle | sending | failed(FuelErrorCode)
}
final class CaptureReadFailed extends CaptureState { final int attempts; final bool canAskOwner; }
final class CapturePermissionDenied extends CaptureState { final bool permanently; }
final class CaptureError extends CaptureState { final FuelErrorCode code; }
```

Timers:
- **10 s** from each `scanning` start → `CaptureReadFailed(attempts + 1)`, then `stop()` on the reader.
- `attempts` lives in the Cubit, so it resets when the step changes (FR-026).
- `canAskOwner = attempts >= 3 && capabilities.ownerRequests`. The capability stays false until B-23 ships.

Actions:

| Action | From | Effect |
|---|---|---|
| `rescan()` | `locked` or `readFailed` | Deletes the evidence file, back to `scanning` |
| `toggleTorch()` | `scanning` | `ScanCamera.setTorch` |
| `focusAt(point)` | `scanning` | `ScanCamera.focusAt` (R52, PU-025); ignored in other states |
| `pickGauge(p)` | `locked` (dashboard-after) | Sets the gauge |
| `submit()` | `locked`, with a gauge picked on dashboard-after | Repository call; see data-model §5.2 |
| `openSettings()` | `permissionDenied` | Opens the app's settings |

There is **no action that sets a value**.

`close()`:
1. cancel the reader subscription;
2. `reader.stop()`;
3. `ScanCamera.close()`;
4. cancel timers;
5. delete unsent evidence;
6. call `super.close()`.

Lock feedback: `HapticFeedback.lightImpact()`, once, in the Cubit, when the state first becomes `CaptureLocked` (research R32).

## 6. Evidence photo

| Property | Value |
|---|---|
| Source | The third locked frame, full frame, not the crop |
| Orientation | Upright (rotation from R7) |
| Size | Long side ≤ 1,600 px |
| Format | JPEG, quality 85, no EXIF |
| File | `getTemporaryDirectory()/fuel_evidence/<sessionId>_<step>_<epochMs>.jpg` |
| Upload | `MultipartFile.fromBytes(bytes, filename: '<step>.jpg', contentType: DioMediaType('image','jpeg'))` as part `file` |
| Deleted | Step accepted, Rescan, Cubit closed without sending, session ended, logout (V-A step 8) |

## 7. Performance budget (SC-006, FR-029)

| Measure | Budget | Where measured |
|---|---|---|
| UI-isolate work per processed frame (gate + crop + ring copy) | p90 ≤ 8 ms on the reference Android phone; otherwise the crop moves to a long-lived isolate | Lab page overlay + `Timeline` |
| ML Kit latency per crop | Recorded, no budget (native thread); expect 40–150 ms | Lab page |
| Processed frames | ≈ 5 fps (gate) | Lab page |
| Preview | No jank frames above 16 ms caused by the pipeline (DevTools frame chart) | Phase 1 exit |
| Memory | Ring ≤ 3 full frames (≈ 4 MB at 720p NV21) | Lab page |
| Time to lock (SC-002) | ≤ 5 s in 90 % of attempts in station light | Phase 1 field pilot, then Phase 3 |

## 8. Fixtures and test hooks

- `OcrSnapshot` has `toJson` / `fromJson`. The lab page exports `{ frame.jpg, ocr.json, expected.json }`.
- Parser tests read `test/features/ciro_fuel/data/ocr/fixtures/{dashboard,pump}/*.json`: at least 150 cases in total, each with `expected` or `"expected": null` for "must not produce a candidate".
- `MeterScanPipeline` takes an `OcrEngine` seam (`Future<OcrSnapshot> recognize(InputImage)`), so reader tests replay recorded snapshots without ML Kit.
