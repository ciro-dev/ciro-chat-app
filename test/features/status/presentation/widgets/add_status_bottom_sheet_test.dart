import 'package:ciro_chat_app/features/status/domain/entities/status_content_type.dart';
import 'package:ciro_chat_app/features/status/presentation/widgets/add_status_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../../family_allowance/presentation/ui_test_helpers.dart';

class _MockPicker extends Mock
    with MockPlatformInterfaceMixin
    implements ImagePickerPlatform {}

void main() {
  late _MockPicker picker;
  late List<(String, bool)> picked;
  late List<StatusContentType> modes;
  late int cameraTaps;

  setUpAll(() async {
    await initUiTests();
    registerFallbackValue(
      const MediaOptions(allowMultiple: false, imageOptions: ImageOptions()),
    );
  });

  setUp(() {
    picker = _MockPicker();
    final original = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = original);
    picked = [];
    modes = [];
    cameraTaps = 0;
  });

  /// The page under the sheet, with a button that opens it.
  Future<void> openSheet(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) async {
    await pumpUi(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (_) => AddStatusBottomSheet(
              onCameraTap: () => cameraTaps++,
              onGalleryItemTap: (file, isVideo) =>
                  picked.add((file.path, isVideo)),
              onCategoryTap: modes.add,
            ),
          ),
          child: const Text('open'),
        ),
      ),
      locale: locale,
      textScale: textScale,
      scaffold: true,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder label(String key, [Locale locale = const Locale('en')]) =>
      find.text(tr(locale, 'status_create.$key'));

  testWidgets('the gallery is the photo picker of the phone', (tester) async {
    when(
      () => picker.getMedia(options: any(named: 'options')),
    ).thenAnswer((_) async => [XFile('/tmp/a.jpg')]);
    await openSheet(tester);
    await tester.tap(label('gallery'));
    await tester.pumpAndSettle();
    expect(picked, [('/tmp/a.jpg', false)]);

    final options =
        verify(
              () => picker.getMedia(options: captureAny(named: 'options')),
            ).captured.single
            as MediaOptions;
    // True would make iOS ask for access to the photo library.
    expect(options.imageOptions.requestFullMetadata, isFalse);
  });

  testWidgets('a picked video is opened as a video', (tester) async {
    when(
      () => picker.getMedia(options: any(named: 'options')),
    ).thenAnswer((_) async => [XFile('/tmp/b.MOV')]);
    await openSheet(tester);
    await tester.tap(label('gallery'));
    await tester.pumpAndSettle();
    expect(picked, [('/tmp/b.MOV', true)]);
  });

  testWidgets('closing the picker changes nothing', (tester) async {
    when(
      () => picker.getMedia(options: any(named: 'options')),
    ).thenAnswer((_) async => []);
    await openSheet(tester);
    await tester.tap(label('gallery'));
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
    expect(label('title'), findsOneWidget);
  });

  testWidgets('a picker that fails says so and closes the sheet', (
    tester,
  ) async {
    when(
      () => picker.getMedia(options: any(named: 'options')),
    ).thenThrow(Exception('no picker'));
    await openSheet(tester);
    await tester.tap(label('gallery'));
    await tester.pumpAndSettle();
    expect(label('pick_failed'), findsOneWidget);
    expect(label('title'), findsNothing);
  });

  testWidgets('offers camera, text and voice, no music and no AI', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(label('camera'));
    await tester.tap(label('text'));
    await tester.tap(label('voice'));
    expect(cameraTaps, 1);
    expect(modes, [StatusContentType.text, StatusContentType.voice]);
    expect(find.byIcon(Icons.music_note), findsNothing);
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
  });

  for (final locale in kLocales) {
    testWidgets('fits a narrow phone with large text ($locale)', (
      tester,
    ) async {
      await openSheet(tester, locale: locale, textScale: 2);
      expect(label('title', locale), findsOneWidget);
      expect(label('gallery', locale), findsOneWidget);
      expectHealthyScreen(tester, locale);
    });
  }

  test('the type of a file wins over its ending', () {
    expect(isVideoFile(XFile('/tmp/x', mimeType: 'video/mp4')), isTrue);
    expect(isVideoFile(XFile('/tmp/x.mp4', mimeType: 'image/jpeg')), isFalse);
    expect(isVideoFile(XFile('/tmp/x.heic')), isFalse);
  });
}
