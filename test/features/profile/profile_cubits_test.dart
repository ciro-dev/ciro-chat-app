import 'dart:async';
import 'dart:io';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/notification_settings.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/privacy_settings.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/user_profile.dart';
import 'package:ciro_chat_app/features/profile/domain/repositories/profile_repository.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/ciro_id_lookup_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/notification_settings_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/privacy_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_form_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements ProfileRepository {}

const _offline = ServerFailure('No Internet Connection');

const _sara = UserProfile(
  id: 'u1',
  name: 'Sara',
  bio: 'Hi',
  ciroId: 'sara_1',
  email: 's@x.com',
);

void main() {
  late _Repository repository;

  setUpAll(() {
    registerFallbackValue(PrivacyField.about);
    registerFallbackValue(PrivacyAudience.nobody);
    registerFallbackValue(NotificationSwitch.app);
  });

  setUp(() => repository = _Repository());

  void stubProfile(UserProfile? cached, Either<Failure, UserProfile> server) {
    when(repository.cachedProfile).thenAnswer((_) async => cached);
    when(repository.fetchProfile).thenAnswer((_) async => server);
  }

  When<Future<Either<Failure, UserProfile>>> whenUpdate() => when(
    () => repository.updateProfile(
      name: any(named: 'name'),
      bio: any(named: 'bio'),
      email: any(named: 'email'),
      avatarUrl: any(named: 'avatarUrl'),
      language: any(named: 'language'),
    ),
  );

  group('ProfileCubit', () {
    late ProfileCubit cubit;
    setUp(() => cubit = ProfileCubit(repository));
    tearDown(() => cubit.close());

    test('offline it keeps the stored profile', () async {
      stubProfile(_sara, const Left(_offline));
      await cubit.load();
      expect(cubit.state.profile, _sara);
      expect(cubit.state.loadFailure, _offline);
      expect(cubit.state.loading, isFalse);
    });

    test('an answer that arrives after a logout is dropped', () async {
      stubProfile(null, const Right(_sara));
      final answer = Completer<Either<Failure, UserProfile>>();
      when(repository.fetchProfile).thenAnswer((_) => answer.future);

      final load = cubit.load();
      await pumpEventQueue();
      cubit.reset();
      answer.complete(const Right(_sara));
      await load;

      expect(cubit.state, const ProfileState());
    });

    test('a load that started before a save keeps the saved profile', () async {
      const renamed = UserProfile(id: 'u1', name: 'Mona');
      stubProfile(null, const Right(_sara));
      final answer = Completer<Either<Failure, UserProfile>>();
      when(repository.fetchProfile).thenAnswer((_) => answer.future);
      whenUpdate().thenAnswer((_) async => const Right(renamed));

      final load = cubit.load();
      await pumpEventQueue();
      expect(await cubit.save(name: 'Mona'), isNull);
      answer.complete(const Right(_sara));
      await load;

      expect(cubit.state.profile, renamed);
    });

    test('a failed save returns why and keeps the profile', () async {
      stubProfile(null, const Right(_sara));
      whenUpdate().thenAnswer((_) async => const Left(_offline));
      await cubit.load();

      expect(await cubit.save(name: 'Mona'), _offline);
      expect(cubit.state.profile, _sara);
      expect(cubit.state.saving, isFalse);
    });

    test('a photo over 5 MB is not uploaded', () async {
      final dir = await Directory.systemTemp.createTemp('avatar_test');
      addTearDown(() => dir.delete(recursive: true));
      final photo = File('${dir.path}/big.jpg');
      final handle = await photo.open(mode: FileMode.write);
      await handle.truncate(ProfileCubit.maxAvatarBytes + 1);
      await handle.close();

      expect(
        await cubit.uploadAvatar(photo.path),
        const AvatarTooLargeFailure(),
      );
      verifyNever(() => repository.uploadAvatar(any()));
    });

    test('removing the photo sends an empty avatarUrl', () async {
      whenUpdate().thenAnswer((_) async => const Right(_sara));
      expect(await cubit.removeAvatar(), isNull);
      verify(() => repository.updateProfile(avatarUrl: '')).called(1);
    });
  });

  group('ProfileFormCubit', () {
    late ProfileCubit profile;
    late ProfileFormCubit form;

    Future<void> start(UserProfile current) async {
      stubProfile(null, Right(current));
      profile = ProfileCubit(repository);
      await profile.load();
      form = ProfileFormCubit(profile);
      addTearDown(profile.close);
      addTearDown(form.close);
    }

    Future<void> submit({
      String name = 'Sara',
      String bio = 'Hi',
      String ciroId = 'sara_1',
      String email = 's@x.com',
    }) => form.submit(name: name, bio: bio, ciroId: ciroId, email: email);

    void verifyNothingSent() {
      verifyNever(() => repository.changeCiroId(any()));
      verifyNever(
        () => repository.updateProfile(
          name: any(named: 'name'),
          bio: any(named: 'bio'),
          email: any(named: 'email'),
        ),
      );
    }

    test('without edits it finishes and sends nothing', () async {
      await start(_sara);
      await submit(name: ' Sara ', ciroId: 'Sara_1');
      expect(form.state.saved, isTrue);
      verifyNothingSent();
    });

    test('a new account can go on with every field empty', () async {
      await start(const UserProfile(id: 'u1', name: 'New User'));
      await submit(name: '', bio: '', ciroId: '', email: '');
      expect(form.state.saved, isTrue);
      verifyNothingSent();
    });

    test('a profile that never loaded does not block the user', () async {
      stubProfile(null, const Left(_offline));
      profile = ProfileCubit(repository);
      form = ProfileFormCubit(profile);
      addTearDown(profile.close);
      addTearDown(form.close);
      await submit(name: '', bio: '', ciroId: '', email: '');
      expect(form.state.saved, isTrue);
    });

    test('sends only the edited fields, trimmed', () async {
      await start(_sara);
      whenUpdate().thenAnswer((_) async => const Right(_sara));
      await submit(bio: '  ', name: ' Mona ');
      verify(() => repository.updateProfile(name: 'Mona', bio: '')).called(1);
      verifyNever(() => repository.changeCiroId(any()));
      expect(form.state.saved, isTrue);
    });

    test('shows every field error before it sends anything', () async {
      await start(_sara);
      await submit(name: ' ', ciroId: 'a b', email: '');
      expect(form.state.nameMissing, isTrue);
      expect(form.state.ciroIdError, CiroIdError.invalid);
      expect(form.state.emailError, EmailError.missing);
      expect(form.state.saved, isFalse);
      verifyNothingSent();

      form.clearErrors();
      expect(form.state, const ProfileFormState());
      await submit(ciroId: '', email: 'not-an-email');
      expect(form.state.ciroIdError, CiroIdError.missing);
      expect(form.state.emailError, EmailError.invalid);
    });

    test('a taken Ciro ID stops the save before the other fields', () async {
      await start(_sara);
      when(() => repository.changeCiroId('mona')).thenAnswer(
        (_) async => const Left(
          ServerFailure('x', code: 'CIRO_ID_TAKEN', statusCode: 409),
        ),
      );
      await submit(name: 'Mona', ciroId: 'Mona');
      expect(form.state.ciroIdError, CiroIdError.taken);
      expect(form.state.saving, isFalse);
      verifyNever(() => repository.updateProfile(name: any(named: 'name')));
    });

    test('a change that is too soon says when it is allowed', () async {
      await start(_sara);
      when(() => repository.changeCiroId(any())).thenAnswer(
        (_) async => const Left(
          ServerFailure(
            'x',
            code: 'CIRO_ID_CHANGE_TOO_SOON',
            statusCode: 409,
            data: {'nextChangeAt': '2027-01-05T10:00:00.000Z'},
          ),
        ),
      );
      await submit(ciroId: 'mona');
      expect(form.state.ciroIdError, CiroIdError.tooSoon);
      expect(form.state.nextCiroIdChange, DateTime.utc(2027, 1, 5, 10));
    });

    test('after a half-done save, a retry sends only the rest', () async {
      await start(_sara);
      const withNewId = UserProfile(
        id: 'u1',
        name: 'Sara',
        bio: 'Hi',
        ciroId: 'mona',
        email: 's@x.com',
      );
      when(
        () => repository.changeCiroId('mona'),
      ).thenAnswer((_) async => const Right(withNewId));
      whenUpdate().thenAnswer((_) async => const Left(_offline));

      await submit(name: 'Mona', ciroId: 'mona');
      expect(form.state.failure, _offline);

      whenUpdate().thenAnswer((_) async => const Right(withNewId));
      await submit(name: 'Mona', ciroId: 'mona');
      expect(form.state.saved, isTrue);
      verify(() => repository.changeCiroId('mona')).called(1);
    });
  });

  group('PrivacyCubit', () {
    const settings = PrivacySettings(
      lastSeen: PrivacyAudience.contacts,
      profilePhoto: PrivacyAudience.everyone,
      about: PrivacyAudience.contacts,
      status: PrivacyAudience.contacts,
    );
    late PrivacyCubit cubit;
    setUp(() {
      cubit = PrivacyCubit(repository);
      when(
        repository.fetchPrivacy,
      ).thenAnswer((_) async => const Right(settings));
    });
    tearDown(() => cubit.close());

    test('a load can be retried after a failure', () async {
      when(
        repository.fetchPrivacy,
      ).thenAnswer((_) async => const Left(_offline));
      await cubit.load();
      expect(cubit.state.failure, _offline);

      when(
        repository.fetchPrivacy,
      ).thenAnswer((_) async => const Right(settings));
      await cubit.load();
      expect(cubit.state, const PrivacyState(settings: settings));
    });

    test('shows a change at once and undoes a refused one only', () async {
      await cubit.load();
      final answer = Completer<Either<Failure, PrivacySettings>>();
      when(
        () => repository.updatePrivacy(
          PrivacyField.about,
          PrivacyAudience.nobody,
        ),
      ).thenAnswer((_) => answer.future);
      when(
        () => repository.updatePrivacy(
          PrivacyField.status,
          PrivacyAudience.everyone,
        ),
      ).thenAnswer((_) async => const Right(settings));

      final refused = cubit.change(PrivacyField.about, PrivacyAudience.nobody);
      expect(cubit.state.settings!.about, PrivacyAudience.nobody);
      await cubit.change(PrivacyField.status, PrivacyAudience.everyone);
      answer.complete(const Left(_offline));

      expect(await refused, _offline);
      expect(cubit.state.settings!.about, PrivacyAudience.contacts);
      expect(cubit.state.settings!.status, PrivacyAudience.everyone);
    });
  });

  test('NotificationSettingsCubit undoes a refused switch', () async {
    final cubit = NotificationSettingsCubit(repository);
    addTearDown(cubit.close);
    const settings = NotificationSettings(
      messages: true,
      calls: true,
      status: true,
      app: true,
    );
    when(repository.vibrateEnabled).thenAnswer((_) async => false);
    when(() => repository.setVibrateEnabled(any())).thenAnswer((_) async {});
    when(
      repository.fetchNotificationSettings,
    ).thenAnswer((_) async => const Right(settings));
    when(
      () => repository.updateNotificationSetting(any(), any()),
    ).thenAnswer((_) async => const Left(_offline));

    await cubit.load();
    expect(cubit.state.vibrate, isFalse);

    final refused = cubit.change(NotificationSwitch.calls, false);
    expect(cubit.state.settings!.calls, isFalse);
    expect(await refused, _offline);
    expect(cubit.state.settings, settings);

    await cubit.setVibrate(true);
    expect(cubit.state.vibrate, isTrue);
    verify(() => repository.setVibrateEnabled(true)).called(1);
  });

  test('CiroIdLookupCubit tells "not found" from "offline"', () async {
    const code = '3f9a2b7c1d';
    final cubit = CiroIdLookupCubit(repository);
    addTearDown(cubit.close);
    when(
      () => repository.findByProfileLink('gone', code),
    ).thenAnswer((_) async => const Left(ServerFailure('x', statusCode: 404)));
    when(
      () => repository.findByProfileLink('ali', code),
    ).thenAnswer((_) async => const Left(_offline));

    await cubit.find('gone', code);
    expect(cubit.state.notFound, isTrue);
    await cubit.find('ali', code);
    expect(cubit.state.notFound, isFalse);
    expect(cubit.state.failure, _offline);
  });
}
