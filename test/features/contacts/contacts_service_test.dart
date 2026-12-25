import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/contacts/data/contacts_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/phone_permissions.dart';

class _DioClient extends Mock implements DioClient {}

class _Dio extends Mock implements Dio {}

class _AuthLocal extends Mock implements AuthLocalDataSource {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Dio dio;
  late _AuthLocal auth;
  late PhonePermissions phone;
  late ContactsService service;
  late Map<String, String> addressBook;

  Response<T> ok<T>([T? data]) =>
      Response<T>(requestOptions: RequestOptions(), data: data);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    phone = PhonePermissions();
    addressBook = {'0501234567': 'Sara'};
    const channel = MethodChannel('flutter_contacts');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => [
        for (final MapEntry(:key, :value) in addressBook.entries)
          {
            'id': key,
            'displayName': value,
            'phones': [
              {
                'number': key,
                'label': {'label': 'mobile'},
              },
            ],
          },
      ],
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    dio = _Dio();
    final client = _DioClient();
    when(() => client.dio).thenReturn(dio);
    when(
      () => dio.post<dynamic>(any(), data: any(named: 'data')),
    ).thenAnswer((_) async => ok<dynamic>({'data': <dynamic>[]}));
    when(() => dio.delete<void>(any())).thenAnswer((_) async => ok<void>());
    auth = _AuthLocal();
    when(auth.getUserId).thenAnswer((_) async => 'u1');
    when(auth.getUserPhone).thenAnswer((_) async => '+966555555555');
    service = ContactsService(client, auth);
  });

  List<String> sentNumbers() =>
      (verify(
                () => dio.post<dynamic>(
                  '/users/sync-contacts',
                  data: captureAny(named: 'data'),
                ),
              ).captured.single
              as Map)['phoneNumbers']
          as List<String>;

  void expectNothingSent() =>
      verifyNever(() => dio.post<dynamic>(any(), data: any(named: 'data')));

  test('without the consent nothing is asked, read or sent', () async {
    // The phone already gave access, for example to save a contact.
    phone.states[Permission.contacts] = PermissionStatus.granted;

    expect(await service.isAllowed(), isFalse);
    await expectLater(
      service.syncContacts(),
      throwsA(isA<ContactsNotAllowed>()),
    );
    expect(phone.asked, isEmpty);
    expectNothingSent();
  });

  test('after the consent the numbers go out, without the names', () async {
    phone.answers[Permission.contacts] = PermissionStatus.granted;
    when(() => dio.post<dynamic>(any(), data: any(named: 'data'))).thenAnswer(
      (_) async => ok<dynamic>({
        'data': [
          {'id': 'u2', 'name': 'S.', 'phoneNumber': '+966501234567'},
        ],
      }),
    );

    expect(await service.allow(), ContactsAnswer.allowed);
    expect(await service.isAllowed(), isTrue);
    final people = await service.syncContacts();

    // A Saudi number that was saved without the country code (L4).
    expect(sentNumbers(), ['+966501234567']);
    expect(people.single.name, 'Sara');
  });

  test('an iPhone user can share only some contacts', () async {
    phone.answers[Permission.contacts] = PermissionStatus.limited;
    expect(await service.allow(), ContactsAnswer.allowed);
    expect(await service.isAllowed(), isTrue);
  });

  test('a refusal is kept, and says when only the settings help', () async {
    expect(await service.allow(), ContactsAnswer.refused);
    phone.answers[Permission.contacts] = PermissionStatus.permanentlyDenied;
    expect(await service.allow(), ContactsAnswer.refusedForGood);
    expect(await service.isAllowed(), isFalse);
  });

  test('another account on the same phone is asked again', () async {
    phone.answers[Permission.contacts] = PermissionStatus.granted;
    await service.allow();
    when(auth.getUserId).thenAnswer((_) async => 'u2');
    expect(await service.isAllowed(), isFalse);
  });

  test('sends no more numbers than the server takes', () async {
    phone.answers[Permission.contacts] = PermissionStatus.granted;
    addressBook = {for (var i = 0; i < 5001; i++) '+9665${10000000 + i}': 'x'};
    await service.allow();
    await service.syncContacts();
    expect(sentNumbers(), hasLength(ContactsService.maxNumbers));
  });

  test('turning it off deletes the numbers on the server', () async {
    phone.answers[Permission.contacts] = PermissionStatus.granted;
    await service.allow();
    await service.turnOff();
    verify(() => dio.delete<void>('/users/me/contacts')).called(1);
    expect(await service.isAllowed(), isFalse);
  });

  test('stays on when the server could not delete them', () async {
    phone.answers[Permission.contacts] = PermissionStatus.granted;
    await service.allow();
    when(
      () => dio.delete<void>(any()),
    ).thenThrow(DioException(requestOptions: RequestOptions()));
    await expectLater(service.turnOff(), throwsA(isA<DioException>()));
    expect(await service.isAllowed(), isTrue);
  });

  test('access taken back in the settings also deletes them', () async {
    phone.answers[Permission.contacts] = PermissionStatus.granted;
    await service.allow();
    phone.states[Permission.contacts] = PermissionStatus.denied;
    await expectLater(
      service.syncContacts(),
      throwsA(isA<ContactsNotAllowed>()),
    );
    verify(() => dio.delete<void>('/users/me/contacts')).called(1);
    expectNothingSent();
  });

  test('names for the map need access, and send nothing', () async {
    expect(await service.getDeviceContactsPhoneToName(), isEmpty);
    phone.states[Permission.contacts] = PermissionStatus.granted;
    expect(await service.getDeviceContactsPhoneToName(), {
      '+966501234567': 'Sara',
    });
    expectNothingSent();
  });
}
