import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/message.dart';
import 'package:ciro_chat_app/features/chat/domain/repositories/chat_repository.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/contacts/data/contacts_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import '../auth/mocks.dart';

class _MockChatRepository extends Mock implements ChatRepository {}

class _MockContactsService extends Mock implements ContactsService {}

/// Keeps what the cubit registers, so a test can play the server.
class _Socket extends Mock implements SocketService {
  final connectListeners = <void Function()>[];

  @override
  bool isConnected = false;

  @override
  void Function(String clientMessageId)? onMessageFailed;

  @override
  void addReconnectListener(void Function() listener) =>
      connectListeners.add(listener);

  void connected() {
    isConnected = true;
    for (final listener in connectListeners) {
      listener();
    }
  }
}

Message _message(String id, MessageStatus status) => Message(
  id: id,
  clientMessageId: id,
  roomId: 'room',
  senderId: 'me',
  text: 'hello',
  timestamp: DateTime(2026),
  status: status,
);

void main() {
  late MockChatLocalDataSource local;
  late _MockChatRepository repository;
  late _Socket socket;
  late ChatCubit cubit;

  setUpAll(() => registerFallbackValue(MessageStatus.sent));

  setUp(() async {
    local = MockChatLocalDataSource();
    repository = _MockChatRepository();
    socket = _Socket();
    final auth = MockAuthLocalDataSource();

    when(() => auth.getUserId()).thenAnswer((_) async => 'me');
    when(() => auth.getUserPhone()).thenAnswer((_) async => '+20me');
    when(() => local.initDB()).thenAnswer((_) async {});
    when(() => local.clearOnlineStatuses()).thenAnswer((_) async {});
    when(() => local.getStuckMessages()).thenAnswer((_) async => []);
    when(() => local.getPendingMessages()).thenAnswer((_) async => []);
    when(() => local.resetUnreadCount(any())).thenAnswer((_) async {});
    when(() => local.getRoomMessages(any())).thenAnswer((_) async => []);
    when(
      () => local.watchRoomMessages(any()),
    ).thenAnswer((_) => Stream.value([_message('m1', MessageStatus.pending)]));
    when(
      () => local.updateMessageStatus(any(), any()),
    ).thenAnswer((_) async {});
    when(
      () => repository.fetchRooms(),
    ).thenAnswer((_) async => const Right([]));
    when(
      () => repository.fetchRoomMessages(any()),
    ).thenAnswer((_) async => const Right([]));
    when(
      () => repository.getBlockList(),
    ).thenAnswer((_) async => const Right(['spammer']));

    cubit = ChatCubit(local, socket, auth, repository, _MockContactsService());
    await pumpEventQueue();
  });

  tearDown(() => cubit.close());

  group('block list', () {
    test('is read again on every connect', () async {
      expect(cubit.isUserBlocked('spammer'), isFalse);

      socket.connected();
      await pumpEventQueue();
      expect(cubit.isUserBlocked('spammer'), isTrue);

      // Unblocked on another phone.
      when(
        () => repository.getBlockList(),
      ).thenAnswer((_) async => const Right([]));
      socket.connected();
      await pumpEventQueue();
      expect(cubit.isUserBlocked('spammer'), isFalse);
    });

    test('is still known after a chat opens', () async {
      socket.connected();
      await pumpEventQueue();

      cubit.openRoom('room');
      await pumpEventQueue();

      final state = cubit.state as ChatRoomActive;
      expect(state.blockedUserIds, ['spammer']);
      expect(cubit.isUserBlocked('spammer'), isTrue);
    });

    test('is kept when the server cannot be reached', () async {
      socket.connected();
      await pumpEventQueue();

      when(
        () => repository.getBlockList(),
      ).thenAnswer((_) async => const Left(NetworkFailure()));
      socket.connected();
      await pumpEventQueue();

      expect(cubit.isUserBlocked('spammer'), isTrue);
    });

    test('block and unblock change the open chat', () async {
      when(
        () => repository.blockUser('friend'),
      ).thenAnswer((_) async => const Right(null));
      when(
        () => repository.unblockUser('friend'),
      ).thenAnswer((_) async => const Right(null));
      cubit.openRoom('room');
      await pumpEventQueue();

      expect(await cubit.blockUser('friend'), isTrue);
      expect((cubit.state as ChatRoomActive).blockedUserIds, ['friend']);
      expect((cubit.state as ChatRoomActive).messages, hasLength(1));

      expect(await cubit.unblockUser('friend'), isTrue);
      expect((cubit.state as ChatRoomActive).blockedUserIds, isEmpty);
    });

    test('is forgotten at logout', () async {
      socket.connected();
      await pumpEventQueue();

      cubit.reset();

      expect(cubit.isUserBlocked('spammer'), isFalse);
    });
  });

  test('a message the server refused is marked as failed', () async {
    cubit.openRoom('room');
    await pumpEventQueue();

    socket.onMessageFailed!('m1');
    await pumpEventQueue();

    verify(() => local.updateMessageStatus('m1', MessageStatus.error));
    final state = cubit.state as ChatRoomActive;
    expect(state.messages.single.status, MessageStatus.error);
  });

  test('a contact opens the chat that is already there', () async {
    final contact = ChatSession(
      id: '',
      name: 'Badr',
      lastMessage: '',
      timestamp: DateTime(2026),
      avatarUrl: '',
      phoneNumber: '+966500000001',
      contactUserId: 'badr-id',
    );
    when(
      () => local.getPrivateRoomWith('badr-id'),
    ).thenAnswer((_) async => contact.copyWith(id: 'room'));

    cubit.openRoom('', contact: contact);
    await pumpEventQueue();

    final state = cubit.state as ChatRoomActive;
    expect(state.roomId, 'room');
    expect(state.messages.single.id, 'm1');
  });

  test('a waiting message without a file is sent on the next connect, a '
      'picture only after its upload', () async {
    final location = _message(
      'location',
      MessageStatus.pending,
    ).copyWith(type: MessageType.location, metadata: {'latitude': 24.7});
    final picture = _message(
      'picture',
      MessageStatus.pending,
    ).copyWith(type: MessageType.image);
    when(
      () => local.getPendingMessages(),
    ).thenAnswer((_) async => [location, picture]);

    socket.connected();
    await pumpEventQueue();

    final sent = verify(
      () => socket.sendMessage(
        roomId: any(named: 'roomId'),
        messageId: captureAny(named: 'messageId'),
        text: any(named: 'text'),
        type: any(named: 'type'),
        fileUrl: any(named: 'fileUrl'),
        metadata: any(named: 'metadata'),
      ),
    ).captured;
    expect(sent.toSet(), {'location'});
  });
}
