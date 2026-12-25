import 'dart:io';

import 'package:ciro_chat_app/features/chat/data/datasources/chat_local_data_source.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Message _message(
  String id, {
  MessageStatus status = MessageStatus.pending,
  MessageType type = MessageType.text,
}) => Message(
  id: id,
  clientMessageId: id,
  roomId: 'room',
  senderId: 'me',
  text: 'hello',
  timestamp: DateTime(2026),
  status: status,
  type: type,
);

ChatSession _chat({String id = 'room'}) => ChatSession(
  id: id,
  name: 'Badr',
  lastMessage: '',
  timestamp: DateTime(2026),
  avatarUrl: '',
  phoneNumber: '+966500000001',
  contactUserId: 'badr-id',
);

void main() {
  late Directory folder;
  late ChatLocalDataSourceImpl source;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    databaseFactory = databaseFactoryFfi;
    folder = await Directory.systemTemp.createTemp('chat_db');
    await databaseFactory.setDatabasesPath(folder.path);
    source = ChatLocalDataSourceImpl();
  });

  tearDown(() async {
    await source.database?.close();
    await folder.delete(recursive: true);
  });

  group('the user id of the other person', () {
    test('is kept with the chat', () async {
      await source.initDB();
      await source.saveRoom(_chat());

      expect((await source.getRoomById('room'))!.contactUserId, 'badr-id');
      final list = await source.watchRecentChats().first;
      expect(list.single.contactUserId, 'badr-id');
    });

    test('comes from the contact when the chat has no row yet', () async {
      await source.initDB();
      // The first message to a contact: the server made the room just now.
      await source.saveMessage(_message('m1'), room: _chat(id: ''));
      await source.saveMessage(_message('m2'));

      final saved = (await source.getRoomById('room'))!;
      expect(saved.contactUserId, 'badr-id');
      expect(saved.name, 'Badr');
    });

    test('finds the private chat with a person', () async {
      await source.initDB();
      await source.saveRoom(_chat());

      expect((await source.getPrivateRoomWith('badr-id'))?.id, 'room');
      expect(await source.getPrivateRoomWith('somebody'), isNull);
      expect(await source.getPrivateRoomWith(''), isNull);
    });

    test('has a column after an update of the app', () async {
      final old = await databaseFactory.openDatabase(
        join(folder.path, 'ciro_chat.db_v1'),
        options: OpenDatabaseOptions(
          version: 19,
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE rooms(
                id TEXT PRIMARY KEY, name TEXT, lastMessage TEXT,
                lastMessageId TEXT, timestamp TEXT, unreadCount INTEGER,
                isOnline INTEGER, avatarUrl TEXT, phoneNumber TEXT DEFAULT '',
                lastMessageSenderId TEXT DEFAULT '',
                lastMessageStatus TEXT DEFAULT 'pending',
                type TEXT DEFAULT 'PRIVATE', participants TEXT DEFAULT '[]',
                admins TEXT DEFAULT '[]'
              )
            ''');
            await db.execute('''
              CREATE TABLE contacts(
                id TEXT PRIMARY KEY, name TEXT, phoneNumber TEXT,
                avatarUrl TEXT, isOnline INTEGER
              )
            ''');
          },
        ),
      );
      await old.insert('rooms', {'id': 'room', 'name': 'Badr'});
      await old.close();

      await source.initDB();

      final kept = (await source.getRoomById('room'))!;
      expect(kept.name, 'Badr');
      expect(kept.contactUserId, isEmpty);
      await source.saveRoom(_chat());
      expect((await source.getRoomById('room'))!.contactUserId, 'badr-id');
    });
  });

  test('a deleted photo is not in the shared media any more', () async {
    await source.initDB();
    for (final (id, type) in [
      ('photo', MessageType.image),
      ('deleted', MessageType.image),
      ('video', MessageType.video),
      ('document', MessageType.file),
      ('text', MessageType.text),
    ]) {
      await source.saveMessage(_message(id, type: type));
    }
    await source.markMessageDeleted('deleted');

    final media = await source.getSharedMedia('room');

    expect(media.map((m) => m.id), unorderedEquals(['photo', 'video']));
  });

  test('a message can fail only while it is not sent', () async {
    await source.initDB();
    await source.saveMessage(_message('waiting'));
    await source.saveMessage(_message('sent', status: MessageStatus.sent));

    await source.updateMessageStatus('waiting', MessageStatus.error);
    await source.updateMessageStatus('sent', MessageStatus.error);

    expect(await source.getMessageStatus('waiting'), MessageStatus.error);
    expect(await source.getMessageStatus('sent'), MessageStatus.sent);
    expect(await source.getPendingMessages(), isEmpty);
  });

  test('the list shows every chat', () async {
    await source.initDB();
    for (var i = 0; i < 25; i++) {
      await source.saveRoom(_chat(id: 'room $i'));
    }
    expect(await source.watchRecentChats().first, hasLength(25));
  });

  test('forgets the contacts, but not the chats', () async {
    await source.initDB();
    final person = ChatSession(
      id: 'u2',
      name: 'Sara',
      lastMessage: '',
      timestamp: DateTime(2026),
      avatarUrl: '',
      phoneNumber: '+966501234567',
    );
    await source.upsertContacts([person]);
    await source.saveMessage(_message('m1'));

    await source.clearContacts();

    expect(await source.watchContacts().first, isEmpty);
    expect(await source.getMessageStatus('m1'), isNotNull);
  });
}
