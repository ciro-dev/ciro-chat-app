import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/utils/auth_token_cache.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/message.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/voice_note_file.dart';
import 'package:ciro_chat_app/features/chat/presentation/widgets/message_bubble_widget.dart';
// ignore: depend_on_referenced_packages
import 'package:file/local.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

class _Cache extends Mock implements BaseCacheManager {}

class _Chat extends MockCubit<ChatState> implements ChatCubit {}

const _url = 'https://api.example.com/uploads/note.m4a';

Message _voice({String? fileUrl, String? localPath}) => Message(
  id: 'm1',
  clientMessageId: 'c1',
  roomId: 'room',
  senderId: 'other',
  text: '',
  timestamp: DateTime(2026),
  type: MessageType.voiceNote,
  fileUrl: fileUrl,
  metadata: {
    'localPath': ?localPath,
    'waveformSamples': [0.5],
  },
);

void main() {
  late Directory folder;
  late String here;
  late _Cache cache;

  setUpAll(initUiTests);

  setUp(() {
    dotenv.loadFromString(envString: 'API_URL=https://api.example.com');
    folder = Directory.systemTemp.createTempSync('voice-note');
    addTearDown(() => folder.deleteSync(recursive: true));
    here = '${folder.path}/note.m4a';
    File(here).writeAsBytesSync([1]);
    cache = _Cache();
  });

  group('voiceNoteFile', () {
    test('takes the recording of this device', () async {
      final message = _voice(fileUrl: _url, localPath: here);
      expect(await voiceNoteFile(message, cache: cache), here);
      verifyZeroInteractions(cache);
    });

    test('downloads a note of another person, with the login token', () async {
      AuthTokenCache.set('token');
      addTearDown(() => AuthTokenCache.set(null));
      when(
        () => cache.getSingleFile(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => const LocalFileSystem().file(here));
      final message = _voice(fileUrl: _url, localPath: '${folder.path}/gone');
      expect(await voiceNoteFile(message, cache: cache), here);
      verify(
        () => cache.getSingleFile(
          _url,
          headers: {'Authorization': 'Bearer token'},
        ),
      ).called(1);
    });

    test('has nothing during the upload, and throws when offline', () async {
      expect(await voiceNoteFile(_voice(), cache: cache), isNull);
      when(
        () => cache.getSingleFile(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => throw const SocketException('offline'));
      await expectLater(
        voiceNoteFile(_voice(fileUrl: _url), cache: cache),
        throwsA(isA<SocketException>()),
      );
    });
  });

  group('the bubble', () {
    late List<String> prepared;

    Future<void> show(WidgetTester tester, Message message) async {
      prepared = [];
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('simform_audio_waveforms_plugin/methods');
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'preparePlayer') {
          prepared.add((call.arguments as Map)['path'] as String);
        }
        return call.method == 'getDuration' ? 1000 : true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      // The cache never finds its folder, like a download that hangs.
      const folders = MethodChannel('plugins.flutter.io/path_provider');
      messenger.setMockMethodCallHandler(
        folders,
        (_) => Completer<Object?>().future,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(folders, null));
      final chat = _Chat();
      when(() => chat.state).thenReturn(ChatInitial());
      await pumpUi(
        tester,
        ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (_, _) =>
              MessageBubbleWidget(message: message, currentUserId: 'me'),
        ),
        providers: [BlocProvider<ChatCubit>.value(value: chat)],
        scaffold: true,
      );
      await tester.pump();
    }

    testWidgets('gives the player a file', (tester) async {
      await show(tester, _voice(fileUrl: _url, localPath: here));
      expect(prepared, [here]);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    });

    testWidgets('never gives the player a web address', (tester) async {
      await show(tester, _voice(fileUrl: _url));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);

      // A tap tries again.
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(prepared, isEmpty);
    });
  });
}
