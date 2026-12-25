import 'dart:io';

import 'package:ciro_chat_app/features/chat/data/datasources/chat_local_data_source.dart';
import 'package:ciro_chat_app/features/status/data/datasources/status_local_data_source.dart';
import 'package:ciro_chat_app/features/status/data/models/status_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

StatusModel _status(String id, {bool isMine = false, bool isViewed = false}) =>
    StatusModel(
      id: id,
      authorName: 'Sara',
      authorAvatar: '',
      timestamp: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      isMine: isMine,
      isViewed: isViewed,
    );

void main() {
  late Directory folder;
  late ChatLocalDataSourceImpl chats;
  late StatusLocalDataSourceImpl statuses;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    databaseFactory = databaseFactoryFfi;
    folder = await Directory.systemTemp.createTemp('status_db');
    await databaseFactory.setDatabasesPath(folder.path);
    // Statuses live in the database that the chats create.
    chats = ChatLocalDataSourceImpl();
    await chats.initDB();
    statuses = StatusLocalDataSourceImpl();
  });

  tearDown(() async {
    await chats.database?.close();
    await folder.delete(recursive: true);
  });

  test('statuses that the server no longer sends leave the phone', () async {
    for (final status in [
      _status('kept'),
      _status('taken-down'),
      _status('taken-down-seen', isViewed: true),
      _status('mine', isMine: true),
    ]) {
      await statuses.cacheStatus(status);
    }

    await statuses.keepOnly({'kept'});

    expect((await statuses.getStatuses(isViewed: false)).map((s) => s.id), [
      'kept',
    ]);
    expect(await statuses.getStatuses(isViewed: true), isEmpty);
    expect((await statuses.getMyStatuses()).map((s) => s.id), ['mine']);
  });
}
