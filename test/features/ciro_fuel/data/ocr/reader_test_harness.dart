import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart'
    show CameraImageData, CameraImageFormat, CameraImagePlane;
import 'package:ciro_chat_app/core/services/scan_camera.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/frame_gate.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_engine.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/raw_frame.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/value_mark.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/qr_image_reader.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// A camera whose frames the test pushes by hand.
class FakeScanCamera extends ScanCamera {
  StreamController<CameraImage>? frameController;
  int cancels = 0;

  @override
  int get sensorOrientation => 90;

  @override
  Stream<CameraImage> frames() {
    frameController = StreamController<CameraImage>(onCancel: () => cancels++);
    return frameController!.stream;
  }

  @override
  Future<void> stopFrames() async {}

  void push(CameraImage image) => frameController?.add(image);
}

const frameW = 160;
const frameH = 90;

/// A landscape NV21 frame whose first byte carries [marker].
CameraImage nv21Frame(int marker) {
  final bytes = Uint8List(frameW * frameH * 3 ~/ 2);
  bytes[0] = marker;
  return CameraImage.fromPlatformInterface(
    CameraImageData(
      format: const CameraImageFormat(ImageFormatGroup.nv21, raw: 17),
      planes: [
        CameraImagePlane(
          bytes: bytes,
          bytesPerRow: frameW,
          bytesPerPixel: 1,
          width: frameW,
          height: frameH,
        ),
      ],
      width: frameW,
      height: frameH,
    ),
  );
}

/// Replays snapshots; can block, fail, and records what it was given.
class FakeOcrEngine implements OcrEngine {
  FakeOcrEngine(this.script);

  /// One entry per call: a snapshot, or an Exception to throw.
  final List<Object> script;
  int calls = 0;
  bool closed = false;
  Completer<void>? block;

  /// The rotation hint of each image, in degrees.
  final rotations = <int>[];

  @override
  Future<OcrSnapshot> recognize(InputImage image) async {
    final i = calls++;
    rotations.add(image.metadata?.rotation.rawValue ?? -1);
    final gate = block;
    if (gate != null) await gate.future;
    final item = script[i < script.length ? i : script.length - 1];
    if (item is Exception) throw item;
    return item as OcrSnapshot;
  }

  @override
  Future<void> close() async => closed = true;
}

class FakeEngines extends OcrEngineFactory {
  FakeEngines(this.engine);

  final FakeOcrEngine engine;

  @override
  OcrEngine create() => engine;
}

class FakeQr implements QrImageReader {
  FakeQr(this.value, {this.box});

  final String? value;
  final ValueMark? box;
  final paths = <String>[];

  @override
  Future<QrRead?> readQr(String imagePath) async {
    paths.add(imagePath);
    final v = value;
    return v == null ? null : QrRead(v, box: box);
  }
}

/// Records the frame the evidence was made from, and writes a small file.
class FakeEvidence {
  FakeEvidence(this.dir);

  final Directory dir;
  final markers = <int>[];
  final rotations = <int>[];
  final files = <File>[];

  Future<File> write(
    RawFrame frame,
    int rotation,
    String sessionId,
    String step,
  ) async {
    markers.add(frame.bytes[0]);
    rotations.add(rotation);
    final f = File('${dir.path}/${sessionId}_${step}_${files.length}.jpg')
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, frame.bytes[0]]);
    files.add(f);
    return f;
  }
}

/// A gate whose clock the test controls: each [tick] lets one frame in.
class TestClock {
  Duration now = Duration.zero;

  FrameGate gate() => FrameGate(clock: () => now);

  void tick() => now += const Duration(milliseconds: 250);
}

Future<void> settle([int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const previewSize = Size(360, 640);

/// A line well inside the crop's upright box.
OcrLine inside(String text, int row) =>
    OcrLine(text, IntRect(4, 4 + row * 12, 70, 14 + row * 12));

/// A line that falls outside any crop.
OcrLine outside(String text) =>
    OcrLine(text, const IntRect(500, 500, 600, 520));
