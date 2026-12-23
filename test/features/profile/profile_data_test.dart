import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/profile/data/datasources/profile_remote_data_source.dart';
import 'package:ciro_chat_app/features/profile/data/models/profile_settings_models.dart';
import 'package:ciro_chat_app/features/profile/data/models/public_profile_model.dart';
import 'package:ciro_chat_app/features/profile/data/models/user_profile_model.dart';
import 'package:ciro_chat_app/features/profile/data/repositories/profile_repository_impl.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/notification_settings.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/privacy_settings.dart';
import 'package:ciro_chat_app/features/profile/domain/rules/ciro_id.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Remote extends Mock implements ProfileRemoteDataSource {}

class _DioClient extends Mock implements DioClient {}

class _AuthLocal extends Mock implements AuthLocalDataSource {}

const _me = {
  '_id': 'u1',
  'name': 'Sara',
  'phoneNumber': '+201000000000',
  'avatarUrl': '/uploads/avatars/a.jpg',
  'ciroId': 'sara_1',
  'bio': 'Hi',
  'completionPercentage': 80,
};
const _link = 'https://ciro.app/u/sara_1/3f9a2b7c1d';

void main() {
  group('models', () {
    test('a new account without optional fields', () {
      final profile = UserProfileModel.fromJson(const {
        '_id': 'u1',
        'name': 'New User',
        'phoneNumber': '+201000000000',
        'avatarUrl': '',
        'bio': '',
        'completionPercentage': 0,
      });

      expect(profile.ciroId, '');
      expect(profile.profileLink, '');
      expect(profile.email, '');
      expect(profile.chosenName, '');
    });

    test('a stored profile reads back the same', () {
      final profile = UserProfileModel.fromJson(_me);
      expect(UserProfileModel.tryDecode(profile.encode()), profile);
    });

    test('the profile link is read but never stored', () {
      final profile = UserProfileModel.fromJson(const {
        ..._me,
        'profileLink': _link,
      });
      expect(profile.profileLink, _link);
      expect(profile.encode(), isNot(contains('3f9a2b7c1d')));
      expect(UserProfileModel.tryDecode(profile.encode())!.profileLink, '');
    });

    test('an unreadable stored profile counts as none', () {
      expect(UserProfileModel.tryDecode(null), isNull);
      expect(UserProfileModel.tryDecode('{broken'), isNull);
      expect(UserProfileModel.tryDecode('[]'), isNull);
    });

    test('hidden photo and bio of another user', () {
      final profile = PublicProfileModel.fromJson(const {
        '_id': 'u2',
        'name': 'Ali',
        'ciroId': 'ali',
        'avatarUrl': '',
        'bio': '',
      });
      expect(profile.avatarUrl, '');
      expect(profile.bio, '');
    });

    test('privacy falls back to the server defaults', () {
      final settings = PrivacySettingsModel.fromJson(const {
        'about': 'nobody',
        'status': 'something new',
      });
      expect(settings.lastSeen, PrivacyAudience.contacts);
      expect(settings.profilePhoto, PrivacyAudience.everyone);
      expect(settings.about, PrivacyAudience.nobody);
      expect(settings.status, PrivacyAudience.contacts);
    });

    test('a missing notification switch is on', () {
      final settings = NotificationSettingsModel.fromJson(const {
        'calls': false,
      });
      expect(settings.calls, isFalse);
      expect(settings.messages, isTrue);
    });
  });

  test('imageSubtypeOf follows the extension', () {
    expect(imageSubtypeOf('/tmp/a.PNG'), 'png');
    expect(imageSubtypeOf('/tmp/a.webp'), 'webp');
    expect(imageSubtypeOf('/tmp/a.heic'), 'heic');
    expect(imageSubtypeOf('/tmp/a.jpg'), 'jpeg');
    expect(imageSubtypeOf('/tmp/no_extension'), 'jpeg');
  });

  group('parseProfileLink', () {
    test('reads the ID and the code', () {
      const link = (ciroId: 'sara_1', code: '3f9a2b7c1d');
      expect(parseProfileLink(_link), link);
      expect(parseProfileLink(' HTTPS://CIRO.app/u/Sara_1/3f9a2b7c1d '), link);
    });

    test('rejects any other code', () {
      for (final raw in [
        '',
        'sara_1',
        'ciro://contact/sara_1',
        'cirochat:///u/sara_1/3f9a2b7c1d',
        'http://ciro.app/u/sara_1/3f9a2b7c1d',
        'https://cirochat.com/u/sara_1/3f9a2b7c1d',
        'https://ciro.app.example.com/u/sara_1/3f9a2b7c1d',
        'https://ciro.app@example.com/u/sara_1/3f9a2b7c1d',
        'https://ciro.app/u/sara_1',
        'https://ciro.app/u/sara_1/3f9a2b7c1',
        'https://ciro.app/u/sara_1/3f9a2b7c1g',
        'https://ciro.app/u/a.b/3f9a2b7c1d',
        'https://ciro.app/u/sara_1/3f9a2b7c1d/more',
        'https://ciro.app/reels/3f9a2b7c1d',
        'https://%',
      ]) {
        expect(parseProfileLink(raw), isNull, reason: raw);
      }
    });
  });

  test('a profile link is looked up with its code', () async {
    late RequestOptions sent;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            sent = options;
            handler.resolve(
              Response(
                requestOptions: options,
                data: const {
                  'data': {'_id': 'u2', 'name': 'Ali', 'ciroId': 'ali'},
                },
              ),
            );
          },
        ),
      );
    final client = _DioClient();
    when(() => client.dio).thenReturn(dio);

    final data = await ProfileRemoteDataSourceImpl(
      client,
    ).findByProfileLink('ali', '3f9a2b7c1d');
    expect(sent.method, 'GET');
    expect(sent.path, '/users/ciro-id/ali/3f9a2b7c1d');
    expect(data['_id'], 'u2');
  });

  group('repository', () {
    late _Remote remote;
    late _AuthLocal authLocal;
    late ProfileRepositoryImpl repository;

    setUp(() {
      remote = _Remote();
      authLocal = _AuthLocal();
      repository = ProfileRepositoryImpl(remote, authLocal);
      when(authLocal.getUserId).thenAnswer((_) async => 'u1');
      when(() => authLocal.saveUserProfile(any())).thenAnswer((_) async {});
      when(() => remote.updateMe(any())).thenAnswer((_) async => _me);
    });

    test('sends only the changed fields', () async {
      await repository.updateProfile(bio: '');
      verify(() => remote.updateMe({'bio': ''})).called(1);

      await repository.updateProfile(name: 'Sara', email: 's@x.com');
      verify(
        () => remote.updateMe({'name': 'Sara', 'email': 's@x.com'}),
      ).called(1);
    });

    test('sends only the changed setting, with the API names', () async {
      when(() => remote.updatePrivacy(any())).thenAnswer((_) async => {});
      when(
        () => remote.updateNotificationSettings(any()),
      ).thenAnswer((_) async => {});

      await repository.updatePrivacy(
        PrivacyField.profilePhoto,
        PrivacyAudience.nobody,
      );
      await repository.updateNotificationSetting(
        NotificationSwitch.calls,
        false,
      );

      verify(() => remote.updatePrivacy({'profilePhoto': 'nobody'})).called(1);
      verify(
        () => remote.updateNotificationSettings({'calls': false}),
      ).called(1);
    });

    test('stores the profile the server sent', () async {
      when(remote.getMe).thenAnswer((_) async => _me);
      await repository.fetchProfile();

      final stored =
          verify(() => authLocal.saveUserProfile(captureAny())).captured.single
              as String;
      when(authLocal.getUserProfile).thenAnswer((_) async => stored);
      expect(await repository.cachedProfile(), UserProfileModel.fromJson(_me));
    });

    test('does not store or return the profile of another account', () async {
      when(authLocal.getUserId).thenAnswer((_) async => 'someone-else');
      when(remote.getMe).thenAnswer((_) async => _me);

      await repository.fetchProfile();
      verifyNever(() => authLocal.saveUserProfile(any()));

      when(
        authLocal.getUserProfile,
      ).thenAnswer((_) async => UserProfileModel.fromJson(_me).encode());
      expect(await repository.cachedProfile(), isNull);
    });
  });
}
