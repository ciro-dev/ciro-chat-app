import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:ciro_chat_app/features/chat/domain/repositories/chat_repository.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/contacts/data/contacts_service.dart';

import '../auth/mocks.dart';

class _MockChatRepository extends Mock implements ChatRepository {}

class _MockContactsService extends Mock implements ContactsService {}

ChatSession _contact(String id) => ChatSession(
  id: id,
  name: id,
  lastMessage: '',
  timestamp: DateTime(2026),
  avatarUrl: '',
  isOnline: false,
  phoneNumber: '+20$id',
);

void main() {
  late MockChatLocalDataSource local;
  late MockAuthLocalDataSource auth;
  late ChatCubit cubit;

  setUp(() {
    local = MockChatLocalDataSource();
    auth = MockAuthLocalDataSource();
    final repository = _MockChatRepository();

    when(() => auth.getUserId()).thenAnswer((_) async => 'me');
    when(() => auth.getUserPhone()).thenAnswer((_) async => '+20me');
    // Keeps _initServices() parked after the user is loaded.
    when(() => local.initDB()).thenAnswer((_) => Future.any([]));
    when(
      () => local.watchContacts(),
    ).thenAnswer((_) => Stream.value([_contact('friend'), _contact('me')]));

    cubit = ChatCubit(
      local,
      MockSocketService(),
      auth,
      repository,
      _MockContactsService(),
    );
  });

  tearDown(() => cubit.close());

  test('watchLocalContacts leaves out the signed-in user', () async {
    await pumpEventQueue();
    expect(cubit.currentUserId, 'me');

    final contacts = await cubit.watchLocalContacts.first;

    expect(contacts.map((c) => c.id), ['friend']);
  });

  test('still leaves them out while currentUserId is empty', () async {
    await pumpEventQueue();
    cubit.reset();
    expect(cubit.currentUserId, isEmpty);

    final contacts = await cubit.watchLocalContacts.first;

    expect(contacts.map((c) => c.id), ['friend']);
  });
}
