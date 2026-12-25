// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// InjectableConfigGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:dio/dio.dart' as _i361;
import 'package:flutter_secure_storage/flutter_secure_storage.dart' as _i558;
import 'package:get_it/get_it.dart' as _i174;
import 'package:injectable/injectable.dart' as _i526;
import 'package:local_auth/local_auth.dart' as _i152;

import '../../features/auth/data/datasources/auth_local_data_source.dart'
    as _i852;
import '../../features/auth/data/datasources/auth_remote_data_source.dart'
    as _i107;
import '../../features/auth/data/repositories/auth_repository_impl.dart'
    as _i153;
import '../../features/auth/domain/repositories/auth_repository.dart' as _i788;
import '../../features/auth/presentation/bloc/auth_cubit.dart' as _i52;
import '../../features/call_history/data/datasources/call_history_local_data_source.dart'
    as _i291;
import '../../features/call_history/data/repositories/call_history_repository_impl.dart'
    as _i62;
import '../../features/call_history/domain/repositories/call_history_repository.dart'
    as _i454;
import '../../features/call_history/presentation/bloc/call_history_cubit.dart'
    as _i525;
import '../../features/call_recording/data/datasources/gallery_saver_service.dart'
    as _i772;
import '../../features/call_recording/data/datasources/recording_capture_service.dart'
    as _i832;
import '../../features/call_recording/data/datasources/recordings_local_data_source.dart'
    as _i750;
import '../../features/call_recording/data/repositories/recordings_repository_impl.dart'
    as _i771;
import '../../features/call_recording/domain/repositories/recordings_repository.dart'
    as _i59;
import '../../features/call_recording/presentation/bloc/call_recording_cubit.dart'
    as _i189;
import '../../features/chat/data/datasources/chat_local_data_source.dart'
    as _i94;
import '../../features/chat/data/datasources/chat_remote_data_source.dart'
    as _i980;
import '../../features/chat/data/repositories/chat_repository_impl.dart'
    as _i505;
import '../../features/chat/domain/repositories/chat_repository.dart' as _i420;
import '../../features/chat/presentation/bloc/chat_cubit.dart' as _i708;
import '../../features/ciro_fuel/data/datasources/cars_remote_data_source.dart'
    as _i460;
import '../../features/ciro_fuel/data/datasources/drivers_remote_data_source.dart'
    as _i1058;
import '../../features/ciro_fuel/data/datasources/fuel_api.dart' as _i536;
import '../../features/ciro_fuel/data/datasources/fuel_evidence_cache_manager.dart'
    as _i830;
import '../../features/ciro_fuel/data/datasources/fuel_local_data_source.dart'
    as _i560;
import '../../features/ciro_fuel/data/datasources/session_remote_data_source.dart'
    as _i13;
import '../../features/ciro_fuel/data/datasources/stations_remote_data_source.dart'
    as _i253;
import '../../features/ciro_fuel/data/datasources/transactions_remote_data_source.dart'
    as _i255;
import '../../features/ciro_fuel/data/devices/geolocator_position_reader.dart'
    as _i108;
import '../../features/ciro_fuel/data/devices/mobile_scanner_qr_image_reader.dart'
    as _i12;
import '../../features/ciro_fuel/data/devices/nfc_car_tag_reader.dart' as _i269;
import '../../features/ciro_fuel/data/ocr/dashboard_reader_service.dart'
    as _i622;
import '../../features/ciro_fuel/data/ocr/ocr_engine.dart' as _i846;
import '../../features/ciro_fuel/data/ocr/pump_reader_service.dart' as _i244;
import '../../features/ciro_fuel/data/realtime/fuel_event_bus.dart' as _i112;
import '../../features/ciro_fuel/data/repositories/cars_repository_impl.dart'
    as _i882;
import '../../features/ciro_fuel/data/repositories/drivers_repository_impl.dart'
    as _i257;
import '../../features/ciro_fuel/data/repositories/fuel_preferences_repository_impl.dart'
    as _i1068;
import '../../features/ciro_fuel/data/repositories/fuel_session_repository_impl.dart'
    as _i132;
import '../../features/ciro_fuel/data/repositories/fuel_transactions_repository_impl.dart'
    as _i36;
import '../../features/ciro_fuel/data/repositories/stations_repository_impl.dart'
    as _i787;
import '../../features/ciro_fuel/domain/entities/fuel_enums.dart' as _i252;
import '../../features/ciro_fuel/domain/repositories/cars_repository.dart'
    as _i659;
import '../../features/ciro_fuel/domain/repositories/drivers_repository.dart'
    as _i428;
import '../../features/ciro_fuel/domain/repositories/fuel_preferences_repository.dart'
    as _i864;
import '../../features/ciro_fuel/domain/repositories/fuel_session_repository.dart'
    as _i1036;
import '../../features/ciro_fuel/domain/repositories/fuel_transactions_repository.dart'
    as _i754;
import '../../features/ciro_fuel/domain/repositories/stations_repository.dart'
    as _i1018;
import '../../features/ciro_fuel/domain/services/car_tag_reader.dart' as _i213;
import '../../features/ciro_fuel/domain/services/current_position_reader.dart'
    as _i900;
import '../../features/ciro_fuel/domain/services/dashboard_reader.dart'
    as _i929;
import '../../features/ciro_fuel/domain/services/pump_reader.dart' as _i3;
import '../../features/ciro_fuel/domain/services/qr_image_reader.dart' as _i175;
import '../../features/ciro_fuel/presentation/bloc/car_detail_cubit.dart'
    as _i790;
import '../../features/ciro_fuel/presentation/bloc/car_form_cubit.dart'
    as _i677;
import '../../features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart'
    as _i637;
import '../../features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart'
    as _i1033;
import '../../features/ciro_fuel/presentation/bloc/fuel_prices_cubit.dart'
    as _i176;
import '../../features/ciro_fuel/presentation/bloc/fuel_result_cubit.dart'
    as _i600;
import '../../features/ciro_fuel/presentation/bloc/fuel_session_cubit.dart'
    as _i22;
import '../../features/ciro_fuel/presentation/bloc/fuel_start_cubit.dart'
    as _i867;
import '../../features/ciro_fuel/presentation/bloc/fuel_to_ask_cubit.dart'
    as _i34;
import '../../features/ciro_fuel/presentation/bloc/fuel_transaction_detail_cubit.dart'
    as _i300;
import '../../features/ciro_fuel/presentation/bloc/fuel_transactions_cubit.dart'
    as _i574;
import '../../features/ciro_fuel/presentation/bloc/invitations_cubit.dart'
    as _i1028;
import '../../features/ciro_fuel/presentation/bloc/invite_driver_cubit.dart'
    as _i791;
import '../../features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart'
    as _i930;
import '../../features/ciro_fuel/presentation/bloc/reading_lock_feedback.dart'
    as _i543;
import '../../features/ciro_fuel/presentation/bloc/rejection_detail_cubit.dart'
    as _i675;
import '../../features/ciro_fuel/presentation/bloc/smart_camera_lab_cubit.dart'
    as _i569;
import '../../features/ciro_fuel/presentation/bloc/stations_cubit.dart'
    as _i670;
import '../../features/contacts/data/contacts_service.dart' as _i850;
import '../../features/family_allowance/data/datasources/allowance_api.dart'
    as _i494;
import '../../features/family_allowance/data/datasources/allowance_dev_remote_data_source.dart'
    as _i47;
import '../../features/family_allowance/data/datasources/allowance_local_data_source.dart'
    as _i755;
import '../../features/family_allowance/data/datasources/allowance_remote_data_source.dart'
    as _i282;
import '../../features/family_allowance/data/datasources/allowance_requests_remote_data_source.dart'
    as _i1050;
import '../../features/family_allowance/data/datasources/family_remote_data_source.dart'
    as _i45;
import '../../features/family_allowance/data/realtime/allowance_event_bus.dart'
    as _i93;
import '../../features/family_allowance/data/realtime/allowance_realtime_sync.dart'
    as _i309;
import '../../features/family_allowance/data/repositories/allowance_dev_repository_impl.dart'
    as _i851;
import '../../features/family_allowance/data/repositories/allowance_repository_impl.dart'
    as _i474;
import '../../features/family_allowance/data/repositories/allowance_requests_repository_impl.dart'
    as _i956;
import '../../features/family_allowance/data/repositories/family_repository_impl.dart'
    as _i1056;
import '../../features/family_allowance/domain/repositories/allowance_dev_repository.dart'
    as _i1046;
import '../../features/family_allowance/domain/repositories/allowance_repository.dart'
    as _i681;
import '../../features/family_allowance/domain/repositories/allowance_requests_repository.dart'
    as _i1022;
import '../../features/family_allowance/domain/repositories/family_repository.dart'
    as _i881;
import '../../features/family_allowance/presentation/bloc/allowance_simulator_cubit.dart'
    as _i700;
import '../../features/family_allowance/presentation/bloc/child_allowance_cubit.dart'
    as _i848;
import '../../features/family_allowance/presentation/bloc/child_detail_cubit.dart'
    as _i826;
import '../../features/family_allowance/presentation/bloc/child_settings_cubit.dart'
    as _i205;
import '../../features/family_allowance/presentation/bloc/children_list_cubit.dart'
    as _i697;
import '../../features/family_allowance/presentation/bloc/family_role_cubit.dart'
    as _i629;
import '../../features/family_allowance/presentation/bloc/link_child_cubit.dart'
    as _i424;
import '../../features/family_allowance/presentation/bloc/link_to_parent_cubit.dart'
    as _i623;
import '../../features/family_allowance/presentation/bloc/parent_wallet_cubit.dart'
    as _i904;
import '../../features/family_allowance/presentation/bloc/request_money_cubit.dart'
    as _i357;
import '../../features/family_allowance/presentation/bloc/requests_inbox_cubit.dart'
    as _i506;
import '../../features/map/data/datasources/map_location_service.dart' as _i248;
import '../../features/map/data/datasources/map_remote_data_source.dart'
    as _i341;
import '../../features/map/data/repositories/map_repository_impl.dart' as _i457;
import '../../features/map/domain/repositories/map_repository.dart' as _i973;
import '../../features/map/presentation/bloc/map_cubit.dart' as _i301;
import '../../features/map/presentation/utils/marker_icon_factory.dart'
    as _i548;
import '../../features/moderation/data/repositories/moderation_repository_impl.dart'
    as _i378;
import '../../features/moderation/domain/repositories/moderation_repository.dart'
    as _i106;
import '../../features/payment/data/datasources/minutes_remote_data_source.dart'
    as _i122;
import '../../features/payment/data/datasources/top_up_remote_data_source.dart'
    as _i408;
import '../../features/payment/data/repositories/minutes_repository_impl.dart'
    as _i524;
import '../../features/payment/data/repositories/top_up_repository_impl.dart'
    as _i933;
import '../../features/payment/data/services/app_store_impl.dart' as _i501;
import '../../features/payment/domain/repositories/minutes_repository.dart'
    as _i70;
import '../../features/payment/domain/repositories/top_up_repository.dart'
    as _i292;
import '../../features/payment/domain/services/app_store.dart' as _i332;
import '../../features/payment/presentation/bloc/apple_purchases.dart' as _i598;
import '../../features/payment/presentation/bloc/buy_minutes_cubit.dart'
    as _i356;
import '../../features/payment/presentation/bloc/fuel_top_up_cubit.dart'
    as _i789;
import '../../features/payment/presentation/bloc/minutes_shop.dart' as _i287;
import '../../features/profile/data/datasources/profile_remote_data_source.dart'
    as _i847;
import '../../features/profile/data/repositories/account_deletion_repository_impl.dart'
    as _i379;
import '../../features/profile/data/repositories/profile_repository_impl.dart'
    as _i334;
import '../../features/profile/domain/repositories/account_deletion_repository.dart'
    as _i384;
import '../../features/profile/domain/repositories/profile_repository.dart'
    as _i894;
import '../../features/profile/presentation/bloc/change_phone_cubit.dart'
    as _i962;
import '../../features/profile/presentation/bloc/ciro_id_lookup_cubit.dart'
    as _i528;
import '../../features/profile/presentation/bloc/delete_account_cubit.dart'
    as _i467;
import '../../features/profile/presentation/bloc/notification_settings_cubit.dart'
    as _i903;
import '../../features/profile/presentation/bloc/privacy_cubit.dart' as _i809;
import '../../features/profile/presentation/bloc/profile_cubit.dart' as _i800;
import '../../features/profile/presentation/bloc/profile_form_cubit.dart'
    as _i688;
import '../../features/reels/data/datasources/reels_prefetch_service.dart'
    as _i192;
import '../../features/reels/data/datasources/reels_remote_datasource.dart'
    as _i876;
import '../../features/reels/data/repositories/reels_repository_impl.dart'
    as _i1070;
import '../../features/reels/domain/repositories/reels_repository.dart'
    as _i695;
import '../../features/reels/presentation/bloc/capture_cubit.dart' as _i63;
import '../../features/reels/presentation/bloc/comments_cubit.dart' as _i1035;
import '../../features/reels/presentation/bloc/creator_profile_cubit.dart'
    as _i1037;
import '../../features/reels/presentation/bloc/mention_suggestions_cubit.dart'
    as _i586;
import '../../features/reels/presentation/bloc/reels_feed_bloc.dart' as _i1020;
import '../../features/reels/presentation/bloc/reels_interaction_cubit.dart'
    as _i853;
import '../../features/reels/presentation/bloc/search_cubit.dart' as _i981;
import '../../features/reels/presentation/bloc/upload_cubit.dart' as _i646;
import '../../features/reels/presentation/services/reels_player_pool.dart'
    as _i210;
import '../../features/status/data/datasources/music_remote_data_source.dart'
    as _i1015;
import '../../features/status/data/datasources/status_local_data_source.dart'
    as _i137;
import '../../features/status/data/datasources/status_remote_data_source.dart'
    as _i483;
import '../../features/status/data/repositories/music_repository_impl.dart'
    as _i95;
import '../../features/status/data/repositories/status_repository_impl.dart'
    as _i539;
import '../../features/status/domain/repositories/music_repository.dart'
    as _i289;
import '../../features/status/domain/repositories/status_repository.dart'
    as _i171;
import '../../features/status/presentation/bloc/music_cubit.dart' as _i208;
import '../../features/status/presentation/bloc/status_creation_cubit.dart'
    as _i451;
import '../../features/status/presentation/bloc/status_cubit.dart' as _i484;
import '../../features/talk_translate/data/repositories/talk_translate_repository_impl.dart'
    as _i919;
import '../../features/talk_translate/data/services/mic_talk_recorder.dart'
    as _i568;
import '../../features/talk_translate/data/services/stream_talk_player.dart'
    as _i544;
import '../../features/talk_translate/domain/repositories/talk_translate_repository.dart'
    as _i652;
import '../../features/talk_translate/domain/services/talk_audio.dart' as _i235;
import '../../features/talk_translate/presentation/bloc/talk_translate_cubit.dart'
    as _i143;
import '../../features/translation/data/datasources/translation_data_channel_datasource.dart'
    as _i934;
import '../../features/translation/data/datasources/translation_remote_datasource.dart'
    as _i440;
import '../../features/translation/data/datasources/translation_socket_datasource.dart'
    as _i907;
import '../../features/translation/data/datasources/translation_voice_datasource.dart'
    as _i664;
import '../../features/translation/data/repositories/translation_repository_impl.dart'
    as _i645;
import '../../features/translation/data/services/translation_consent.dart'
    as _i562;
import '../../features/translation/domain/repositories/translation_repository.dart'
    as _i683;
import '../../features/translation/presentation/bloc/translation_cubit.dart'
    as _i601;
import '../../features/video_call/data/datasources/video_call_remote_data_source.dart'
    as _i5;
import '../../features/video_call/data/repositories/livekit_video_call_repository_impl.dart'
    as _i786;
import '../../features/video_call/domain/repositories/video_call_repository.dart'
    as _i220;
import '../../features/video_call/presentation/bloc/call_cubit.dart' as _i104;
import '../../features/video_call/presentation/bloc/video_call_cubit.dart'
    as _i804;
import '../network/dio_client.dart' as _i667;
import '../network/socket_service.dart' as _i917;
import '../services/audio_route_service.dart' as _i172;
import '../services/biometric_gate_service.dart' as _i692;
import '../services/call_audio_session_service.dart' as _i91;
import '../services/callkit_service.dart' as _i527;
import '../services/idempotency_key_service.dart' as _i81;
import '../services/notification_action_service.dart' as _i607;
import '../services/push_notification_service.dart' as _i64;
import '../services/scan_camera.dart' as _i438;
import '../services/system_settings_service.dart' as _i504;
import '../services/token_refresh_service.dart' as _i785;
import '../services/watch_session_service.dart' as _i710;

extension GetItInjectableX on _i174.GetIt {
  // initializes the registration of main-scope dependencies inside of GetIt
  _i174.GetIt init({
    String? environment,
    _i526.EnvironmentFilter? environmentFilter,
  }) {
    final gh = _i526.GetItHelper(this, environment, environmentFilter);
    final appModule = _$AppModule();
    final storageModule = _$StorageModule();
    final localAuthModule = _$LocalAuthModule();
    gh.factory<_i543.ReadingLockFeedback>(() => _i543.ReadingLockFeedback());
    gh.factory<_i63.CaptureCubit>(() => _i63.CaptureCubit());
    gh.factory<_i934.TranslationDataChannelDataSource>(
      () => _i934.TranslationDataChannelDataSource(),
    );
    gh.factory<_i664.TranslationVoiceDataSource>(
      () => _i664.TranslationVoiceDataSource(),
    );
    gh.lazySingleton<_i361.Dio>(() => appModule.dio);
    gh.lazySingleton<_i558.FlutterSecureStorage>(
      () => storageModule.secureStorage,
    );
    gh.lazySingleton<_i917.SocketService>(() => _i917.SocketService());
    gh.lazySingleton<_i152.LocalAuthentication>(
      () => localAuthModule.localAuthentication,
    );
    gh.lazySingleton<_i91.CallAudioSessionService>(
      () => _i91.CallAudioSessionService(),
    );
    gh.lazySingleton<_i81.IdempotencyKeyService>(
      () => const _i81.IdempotencyKeyService(),
    );
    gh.lazySingleton<_i438.ScanCamera>(() => _i438.ScanCamera());
    gh.lazySingleton<_i504.SystemSettingsService>(
      () => _i504.SystemSettingsService(),
    );
    gh.lazySingleton<_i772.GallerySaverService>(
      () => _i772.GallerySaverService(),
    );
    gh.lazySingleton<_i832.RecordingCaptureService>(
      () => _i832.RecordingCaptureService(),
    );
    gh.lazySingleton<_i846.OcrEngineFactory>(() => _i846.OcrEngineFactory());
    gh.lazySingleton<_i112.FuelEventBus>(() => _i112.FuelEventBus());
    gh.lazySingleton<_i755.AllowanceLocalDataSource>(
      () => _i755.AllowanceLocalDataSource(),
    );
    gh.lazySingleton<_i93.AllowanceEventBus>(() => _i93.AllowanceEventBus());
    gh.lazySingleton<_i248.MapLocationService>(
      () => _i248.MapLocationService(),
    );
    gh.lazySingleton<_i548.MarkerIconFactory>(() => _i548.MarkerIconFactory());
    gh.lazySingleton<_i192.ReelsPrefetchService>(
      () => _i192.ReelsPrefetchService(),
    );
    gh.lazySingleton<_i210.ReelsPlayerPool>(() => _i210.ReelsPlayerPool());
    gh.factory<_i235.TalkRecorder>(() => _i568.MicTalkRecorder());
    gh.lazySingleton<_i137.StatusLocalDataSource>(
      () => _i137.StatusLocalDataSourceImpl(),
    );
    gh.factory<_i900.CurrentPositionReader>(
      () => _i108.GeolocatorPositionReader(),
    );
    gh.factory<_i235.TalkPlayer>(() => _i544.StreamTalkPlayer());
    gh.factory<_i213.CarTagReader>(() => _i269.NfcCarTagReader());
    gh.lazySingleton<_i852.AuthLocalDataSource>(
      () => _i852.AuthLocalDataSourceImpl(gh<_i558.FlutterSecureStorage>()),
    );
    gh.lazySingleton<_i667.DioClient>(
      () => _i667.DioClient(gh<_i852.AuthLocalDataSource>(), gh<_i361.Dio>()),
    );
    gh.lazySingleton<_i536.FuelApi>(() => _i536.FuelApi(gh<_i667.DioClient>()));
    gh.lazySingleton<_i494.AllowanceApi>(
      () => _i494.AllowanceApi(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i847.ProfileRemoteDataSource>(
      () => _i847.ProfileRemoteDataSourceImpl(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i710.WatchSessionApi>(
      () => _i710.DioWatchSessionApi(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i830.FuelEvidenceCacheManager>(
      () => _i830.FuelEvidenceCacheManager(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i850.ContactsService>(
      () => _i850.ContactsService(
        gh<_i667.DioClient>(),
        gh<_i852.AuthLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i332.AppStore>(() => _i501.AppStoreImpl());
    gh.lazySingleton<_i64.PushNotificationService>(
      () => _i64.PushNotificationService(gh<_i667.DioClient>()),
    );
    gh.factory<_i440.TranslationRemoteDataSource>(
      () => _i440.TranslationRemoteDataSource(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i94.ChatLocalDataSource>(
      () => _i94.ChatLocalDataSourceImpl(),
    );
    gh.lazySingleton<_i710.WatchSessionService>(
      () => _i710.WatchSessionService(
        gh<_i710.WatchSessionApi>(),
        gh<_i852.AuthLocalDataSource>(),
        gh<_i755.AllowanceLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i172.AudioRouteService>(
      () => _i172.AudioRouteServiceImpl(),
    );
    gh.factory<_i175.QrImageReader>(() => _i12.MobileScannerQrImageReader());
    gh.lazySingleton<_i5.VideoCallRemoteDataSource>(
      () => _i5.VideoCallRemoteDataSourceImpl(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i291.CallHistoryLocalDataSource>(
      () =>
          _i291.CallHistoryLocalDataSourceImpl(gh<_i94.ChatLocalDataSource>()),
    );
    gh.lazySingleton<_i527.CallKitService>(() => _i527.CallKitServiceImpl());
    gh.lazySingleton<_i408.TopUpRemoteDataSource>(
      () => _i408.TopUpRemoteDataSource(
        gh<_i536.FuelApi>(),
        gh<_i81.IdempotencyKeyService>(),
      ),
    );
    gh.lazySingleton<_i454.CallHistoryRepository>(
      () => _i62.CallHistoryRepositoryImpl(
        gh<_i291.CallHistoryLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i785.TokenRefreshService>(
      () => _i785.TokenRefreshService(gh<_i852.AuthLocalDataSource>()),
    );
    gh.lazySingleton<_i562.TranslationConsent>(
      () => _i562.TranslationConsent(gh<_i852.AuthLocalDataSource>()),
    );
    gh.lazySingleton<_i1015.MusicRemoteDataSource>(
      () => _i1015.MusicRemoteDataSourceImpl(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i220.VideoCallRepository>(
      () => _i786.LivekitVideoCallRepositoryImpl(
        gh<_i5.VideoCallRemoteDataSource>(),
        gh<_i91.CallAudioSessionService>(),
      ),
    );
    gh.lazySingleton<_i483.StatusRemoteDataSource>(
      () => _i483.StatusRemoteDataSourceImpl(
        gh<_i917.SocketService>(),
        gh<_i667.DioClient>(),
      ),
    );
    gh.factory<_i907.TranslationSocketDataSource>(
      () => _i907.TranslationSocketDataSource(gh<_i917.SocketService>()),
    );
    gh.factory<_i3.PumpReader>(
      () => _i244.PumpReaderService(
        gh<_i438.ScanCamera>(),
        gh<_i846.OcrEngineFactory>(),
      ),
    );
    gh.lazySingleton<_i560.FuelLocalDataSource>(
      () => _i560.FuelLocalDataSource(gh<_i830.FuelEvidenceCacheManager>()),
    );
    gh.lazySingleton<_i692.BiometricGateService>(
      () => _i692.BiometricGateService(gh<_i152.LocalAuthentication>()),
    );
    gh.factory<_i569.SmartCameraLabCubit>(
      () => _i569.SmartCameraLabCubit(
        gh<_i438.ScanCamera>(),
        gh<_i846.OcrEngineFactory>(),
        gh<_i213.CarTagReader>(),
      ),
    );
    gh.lazySingleton<_i876.ReelsRemoteDataSource>(
      () => _i876.ReelsRemoteDataSourceImpl(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i122.MinutesRemoteDataSource>(
      () => _i122.MinutesRemoteDataSource(
        gh<_i667.DioClient>(),
        gh<_i536.FuelApi>(),
        gh<_i81.IdempotencyKeyService>(),
      ),
    );
    gh.lazySingleton<_i652.TalkTranslateRepository>(
      () => _i919.TalkTranslateRepositoryImpl(gh<_i917.SocketService>()),
    );
    gh.lazySingleton<_i894.ProfileRepository>(
      () => _i334.ProfileRepositoryImpl(
        gh<_i847.ProfileRemoteDataSource>(),
        gh<_i852.AuthLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i70.MinutesRepository>(
      () => _i524.MinutesRepositoryImpl(
        gh<_i122.MinutesRemoteDataSource>(),
        gh<_i332.AppStore>(),
      ),
    );
    gh.lazySingleton<_i107.AuthRemoteDataSource>(
      () => _i107.AuthRemoteDataSourceImpl(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i460.CarsRemoteDataSource>(
      () => _i460.CarsRemoteDataSource(gh<_i536.FuelApi>()),
    );
    gh.lazySingleton<_i1058.DriversRemoteDataSource>(
      () => _i1058.DriversRemoteDataSource(gh<_i536.FuelApi>()),
    );
    gh.lazySingleton<_i13.SessionRemoteDataSource>(
      () => _i13.SessionRemoteDataSource(gh<_i536.FuelApi>()),
    );
    gh.lazySingleton<_i253.StationsRemoteDataSource>(
      () => _i253.StationsRemoteDataSource(gh<_i536.FuelApi>()),
    );
    gh.lazySingleton<_i255.TransactionsRemoteDataSource>(
      () => _i255.TransactionsRemoteDataSource(gh<_i536.FuelApi>()),
    );
    gh.lazySingleton<_i341.MapRemoteDataSource>(
      () => _i341.MapRemoteDataSourceImpl(
        gh<_i667.DioClient>(),
        gh<_i917.SocketService>(),
      ),
    );
    gh.factory<_i929.DashboardReader>(
      () => _i622.DashboardReaderService(
        gh<_i438.ScanCamera>(),
        gh<_i846.OcrEngineFactory>(),
        gh<_i175.QrImageReader>(),
      ),
    );
    gh.lazySingleton<_i47.AllowanceDevRemoteDataSource>(
      () => _i47.AllowanceDevRemoteDataSource(gh<_i494.AllowanceApi>()),
    );
    gh.lazySingleton<_i282.AllowanceRemoteDataSource>(
      () => _i282.AllowanceRemoteDataSource(gh<_i494.AllowanceApi>()),
    );
    gh.lazySingleton<_i1050.AllowanceRequestsRemoteDataSource>(
      () => _i1050.AllowanceRequestsRemoteDataSource(gh<_i494.AllowanceApi>()),
    );
    gh.lazySingleton<_i45.FamilyRemoteDataSource>(
      () => _i45.FamilyRemoteDataSource(gh<_i494.AllowanceApi>()),
    );
    gh.lazySingleton<_i980.ChatRemoteDataSource>(
      () => _i980.ChatRemoteDataSourceImpl(
        gh<_i667.DioClient>(),
        gh<_i852.AuthLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i106.ModerationRepository>(
      () => _i378.ModerationRepositoryImpl(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i1018.StationsRepository>(
      () => _i787.StationsRepositoryImpl(
        gh<_i253.StationsRemoteDataSource>(),
        gh<_i560.FuelLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i683.TranslationRepository>(
      () => _i645.TranslationRepositoryImpl(
        gh<_i934.TranslationDataChannelDataSource>(),
        gh<_i907.TranslationSocketDataSource>(),
        gh<_i440.TranslationRemoteDataSource>(),
        gh<_i664.TranslationVoiceDataSource>(),
      ),
    );
    gh.lazySingleton<_i384.AccountDeletionRepository>(
      () => _i379.AccountDeletionRepositoryImpl(gh<_i667.DioClient>()),
    );
    gh.lazySingleton<_i750.RecordingsLocalDataSource>(
      () => _i750.RecordingsLocalDataSourceImpl(gh<_i94.ChatLocalDataSource>()),
    );
    gh.lazySingleton<_i695.ReelsRepository>(
      () => _i1070.ReelsRepositoryImpl(gh<_i876.ReelsRemoteDataSource>()),
    );
    gh.factory<_i467.DeleteAccountCubit>(
      () => _i467.DeleteAccountCubit(gh<_i384.AccountDeletionRepository>()),
    );
    gh.lazySingleton<_i881.FamilyRepository>(
      () => _i1056.FamilyRepositoryImpl(
        gh<_i45.FamilyRemoteDataSource>(),
        gh<_i755.AllowanceLocalDataSource>(),
        gh<_i93.AllowanceEventBus>(),
      ),
    );
    gh.lazySingleton<_i1036.FuelSessionRepository>(
      () => _i132.FuelSessionRepositoryImpl(
        gh<_i13.SessionRemoteDataSource>(),
        gh<_i253.StationsRemoteDataSource>(),
        gh<_i460.CarsRemoteDataSource>(),
        gh<_i560.FuelLocalDataSource>(),
        gh<_i255.TransactionsRemoteDataSource>(),
      ),
    );
    gh.lazySingleton<_i788.AuthRepository>(
      () => _i153.AuthRepositoryImpl(
        gh<_i107.AuthRemoteDataSource>(),
        gh<_i852.AuthLocalDataSource>(),
      ),
    );
    gh.factory<_i670.StationsCubit>(
      () => _i670.StationsCubit(
        gh<_i1018.StationsRepository>(),
        gh<_i900.CurrentPositionReader>(),
      ),
    );
    gh.lazySingleton<_i59.RecordingsRepository>(
      () =>
          _i771.RecordingsRepositoryImpl(gh<_i750.RecordingsLocalDataSource>()),
    );
    gh.lazySingleton<_i292.TopUpRepository>(
      () => _i933.TopUpRepositoryImpl(gh<_i408.TopUpRemoteDataSource>()),
    );
    gh.lazySingleton<_i52.AuthCubit>(
      () => _i52.AuthCubit(
        gh<_i788.AuthRepository>(),
        gh<_i852.AuthLocalDataSource>(),
        gh<_i560.FuelLocalDataSource>(),
      ),
    );
    gh.factory<_i176.FuelPricesCubit>(
      () => _i176.FuelPricesCubit(gh<_i1018.StationsRepository>()),
    );
    gh.factory<_i34.FuelToAskCubit>(
      () => _i34.FuelToAskCubit(gh<_i1018.StationsRepository>()),
    );
    gh.factory<_i525.CallHistoryCubit>(
      () => _i525.CallHistoryCubit(gh<_i454.CallHistoryRepository>()),
    );
    gh.factoryParam<
      _i637.DashboardCaptureCubit,
      _i637.DashboardCaptureMode,
      String
    >(
      (mode, sessionId) => _i637.DashboardCaptureCubit(
        gh<_i438.ScanCamera>(),
        gh<_i929.DashboardReader>(),
        gh<_i543.ReadingLockFeedback>(),
        gh<_i1036.FuelSessionRepository>(),
        mode,
        sessionId,
      ),
    );
    gh.factory<_i528.CiroIdLookupCubit>(
      () => _i528.CiroIdLookupCubit(gh<_i894.ProfileRepository>()),
    );
    gh.factory<_i903.NotificationSettingsCubit>(
      () => _i903.NotificationSettingsCubit(gh<_i894.ProfileRepository>()),
    );
    gh.factory<_i809.PrivacyCubit>(
      () => _i809.PrivacyCubit(gh<_i894.ProfileRepository>()),
    );
    gh.lazySingleton<_i800.ProfileCubit>(
      () => _i800.ProfileCubit(gh<_i894.ProfileRepository>()),
    );
    gh.lazySingleton<_i973.MapRepository>(
      () => _i457.MapRepositoryImpl(gh<_i341.MapRemoteDataSource>()),
    );
    gh.factory<_i600.FuelResultCubit>(
      () => _i600.FuelResultCubit(gh<_i1036.FuelSessionRepository>()),
    );
    gh.factory<_i22.FuelSessionCubit>(
      () => _i22.FuelSessionCubit(gh<_i1036.FuelSessionRepository>()),
    );
    gh.lazySingleton<_i171.StatusRepository>(
      () => _i539.StatusRepositoryImpl(
        localDataSource: gh<_i137.StatusLocalDataSource>(),
        remoteDataSource: gh<_i483.StatusRemoteDataSource>(),
        authLocalDataSource: gh<_i852.AuthLocalDataSource>(),
        socketService: gh<_i917.SocketService>(),
        chatLocalDataSource: gh<_i94.ChatLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i659.CarsRepository>(
      () => _i882.CarsRepositoryImpl(
        gh<_i460.CarsRemoteDataSource>(),
        gh<_i560.FuelLocalDataSource>(),
        gh<_i852.AuthLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i1046.AllowanceDevRepository>(
      () => _i851.AllowanceDevRepositoryImpl(
        gh<_i47.AllowanceDevRemoteDataSource>(),
        gh<_i755.AllowanceLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i864.FuelPreferencesRepository>(
      () =>
          _i1068.FuelPreferencesRepositoryImpl(gh<_i560.FuelLocalDataSource>()),
    );
    gh.factory<_i804.VideoCallCubit>(
      () => _i804.VideoCallCubit(gh<_i220.VideoCallRepository>()),
    );
    gh.lazySingleton<_i289.MusicRepository>(
      () => _i95.MusicRepositoryImpl(gh<_i1015.MusicRemoteDataSource>()),
    );
    gh.lazySingleton<_i420.ChatRepository>(
      () => _i505.ChatRepositoryImpl(gh<_i980.ChatRemoteDataSource>()),
    );
    gh.lazySingleton<_i287.MinutesShop>(
      () => _i287.MinutesShop(gh<_i70.MinutesRepository>()),
    );
    gh.lazySingleton<_i104.CallCubit>(
      () => _i104.CallCubit(
        gh<_i917.SocketService>(),
        gh<_i220.VideoCallRepository>(),
        gh<_i527.CallKitService>(),
        gh<_i454.CallHistoryRepository>(),
      ),
    );
    gh.factory<_i208.MusicCubit>(
      () => _i208.MusicCubit(gh<_i289.MusicRepository>()),
    );
    gh.lazySingleton<_i301.MapCubit>(
      () => _i301.MapCubit(
        gh<_i973.MapRepository>(),
        gh<_i248.MapLocationService>(),
        gh<_i548.MarkerIconFactory>(),
        gh<_i850.ContactsService>(),
        gh<_i852.AuthLocalDataSource>(),
      ),
    );
    gh.factory<_i962.ChangePhoneCubit>(
      () => _i962.ChangePhoneCubit(
        gh<_i788.AuthRepository>(),
        gh<_i52.AuthCubit>(),
        gh<_i64.PushNotificationService>(),
      ),
    );
    gh.factory<_i451.StatusCreationCubit>(
      () => _i451.StatusCreationCubit(
        statusRepository: gh<_i171.StatusRepository>(),
        authCubit: gh<_i52.AuthCubit>(),
        locationService: gh<_i248.MapLocationService>(),
      ),
    );
    gh.lazySingleton<_i1022.AllowanceRequestsRepository>(
      () => _i956.AllowanceRequestsRepositoryImpl(
        gh<_i1050.AllowanceRequestsRemoteDataSource>(),
        gh<_i282.AllowanceRemoteDataSource>(),
        gh<_i755.AllowanceLocalDataSource>(),
      ),
    );
    gh.lazySingleton<_i189.CallRecordingCubit>(
      () => _i189.CallRecordingCubit(
        gh<_i59.RecordingsRepository>(),
        gh<_i917.SocketService>(),
        gh<_i832.RecordingCaptureService>(),
        gh<_i772.GallerySaverService>(),
        gh<_i420.ChatRepository>(),
      ),
    );
    gh.lazySingleton<_i681.AllowanceRepository>(
      () => _i474.AllowanceRepositoryImpl(
        gh<_i282.AllowanceRemoteDataSource>(),
        gh<_i755.AllowanceLocalDataSource>(),
      ),
    );
    gh.factory<_i484.StatusCubit>(
      () => _i484.StatusCubit(gh<_i171.StatusRepository>()),
    );
    gh.lazySingleton<_i754.FuelTransactionsRepository>(
      () => _i36.FuelTransactionsRepositoryImpl(
        gh<_i255.TransactionsRemoteDataSource>(),
        gh<_i560.FuelLocalDataSource>(),
        gh<_i852.AuthLocalDataSource>(),
        gh<_i1018.StationsRepository>(),
      ),
    );
    gh.factory<_i789.FuelTopUpCubit>(
      () => _i789.FuelTopUpCubit(
        gh<_i292.TopUpRepository>(),
        gh<_i681.AllowanceRepository>(),
      ),
    );
    gh.lazySingleton<_i853.ReelsInteractionCubit>(
      () => _i853.ReelsInteractionCubit(gh<_i695.ReelsRepository>()),
    );
    gh.factory<_i586.MentionSuggestionsCubit>(
      () => _i586.MentionSuggestionsCubit(gh<_i695.ReelsRepository>()),
    );
    gh.factory<_i981.SearchCubit>(
      () => _i981.SearchCubit(gh<_i695.ReelsRepository>()),
    );
    gh.factory<_i646.UploadCubit>(
      () => _i646.UploadCubit(gh<_i695.ReelsRepository>()),
    );
    gh.factory<_i867.FuelStartCubit>(
      () => _i867.FuelStartCubit(
        gh<_i213.CarTagReader>(),
        gh<_i900.CurrentPositionReader>(),
        gh<_i1036.FuelSessionRepository>(),
        gh<_i1018.StationsRepository>(),
        gh<_i659.CarsRepository>(),
      ),
    );
    gh.factory<_i143.TalkTranslateCubit>(
      () => _i143.TalkTranslateCubit(
        gh<_i652.TalkTranslateRepository>(),
        gh<_i235.TalkRecorder>(),
        gh<_i235.TalkPlayer>(),
        gh<_i683.TranslationRepository>(),
        gh<_i104.CallCubit>(),
        gh<_i562.TranslationConsent>(),
      ),
    );
    gh.factory<_i601.TranslationCubit>(
      () => _i601.TranslationCubit(
        gh<_i683.TranslationRepository>(),
        gh<_i562.TranslationConsent>(),
      ),
    );
    gh.factory<_i697.ChildrenListCubit>(
      () => _i697.ChildrenListCubit(gh<_i881.FamilyRepository>()),
    );
    gh.factory<_i424.LinkChildCubit>(
      () => _i424.LinkChildCubit(gh<_i881.FamilyRepository>()),
    );
    gh.factory<_i623.LinkToParentCubit>(
      () => _i623.LinkToParentCubit(gh<_i881.FamilyRepository>()),
    );
    gh.lazySingleton<_i629.FamilyRoleCubit>(
      () => _i629.FamilyRoleCubit(gh<_i881.FamilyRepository>()),
    );
    gh.factory<_i300.FuelTransactionDetailCubit>(
      () => _i300.FuelTransactionDetailCubit(
        gh<_i754.FuelTransactionsRepository>(),
      ),
    );
    gh.factory<_i574.FuelTransactionsCubit>(
      () => _i574.FuelTransactionsCubit(gh<_i754.FuelTransactionsRepository>()),
    );
    gh.factoryParam<_i930.PumpCaptureCubit, String, _i252.FuelType>(
      (sessionId, carFuelType) => _i930.PumpCaptureCubit(
        gh<_i438.ScanCamera>(),
        gh<_i3.PumpReader>(),
        gh<_i543.ReadingLockFeedback>(),
        gh<_i1036.FuelSessionRepository>(),
        gh<_i1018.StationsRepository>(),
        sessionId,
        carFuelType,
      ),
    );
    gh.lazySingleton<_i607.NotificationActionService>(
      () => _i607.NotificationActionService(
        gh<_i1022.AllowanceRequestsRepository>(),
      ),
    );
    gh.factory<_i700.AllowanceSimulatorCubit>(
      () => _i700.AllowanceSimulatorCubit(
        gh<_i1046.AllowanceDevRepository>(),
        gh<_i881.FamilyRepository>(),
        gh<_i81.IdempotencyKeyService>(),
      ),
    );
    gh.factory<_i357.RequestMoneyCubit>(
      () => _i357.RequestMoneyCubit(
        gh<_i1022.AllowanceRequestsRepository>(),
        gh<_i681.AllowanceRepository>(),
      ),
    );
    gh.factory<_i826.ChildDetailCubit>(
      () => _i826.ChildDetailCubit(
        gh<_i681.AllowanceRepository>(),
        gh<_i881.FamilyRepository>(),
        gh<_i692.BiometricGateService>(),
        gh<_i81.IdempotencyKeyService>(),
      ),
    );
    gh.lazySingleton<_i309.AllowanceRealtimeSync>(
      () => _i309.AllowanceRealtimeSync(
        gh<_i917.SocketService>(),
        gh<_i755.AllowanceLocalDataSource>(),
        gh<_i881.FamilyRepository>(),
        gh<_i681.AllowanceRepository>(),
        gh<_i93.AllowanceEventBus>(),
        gh<_i710.WatchSessionService>(),
      ),
    );
    gh.factory<_i688.ProfileFormCubit>(
      () => _i688.ProfileFormCubit(gh<_i800.ProfileCubit>()),
    );
    gh.factory<_i506.RequestsInboxCubit>(
      () => _i506.RequestsInboxCubit(
        gh<_i1022.AllowanceRequestsRepository>(),
        gh<_i692.BiometricGateService>(),
      ),
    );
    gh.lazySingleton<_i598.ApplePurchases>(
      () => _i598.ApplePurchases(
        gh<_i332.AppStore>(),
        gh<_i70.MinutesRepository>(),
        gh<_i52.AuthCubit>(),
      ),
      dispose: (i) => i.dispose(),
    );
    gh.factory<_i677.CarFormCubit>(
      () => _i677.CarFormCubit(
        gh<_i659.CarsRepository>(),
        gh<_i213.CarTagReader>(),
      ),
    );
    gh.factory<_i356.BuyMinutesCubit>(
      () => _i356.BuyMinutesCubit(
        gh<_i70.MinutesRepository>(),
        gh<_i287.MinutesShop>(),
        gh<_i683.TranslationRepository>(),
        gh<_i598.ApplePurchases>(),
      ),
    );
    gh.lazySingleton<_i1020.ReelsFeedBloc>(
      () => _i1020.ReelsFeedBloc(
        gh<_i695.ReelsRepository>(),
        gh<_i210.ReelsPlayerPool>(),
        gh<_i192.ReelsPrefetchService>(),
        gh<_i853.ReelsInteractionCubit>(),
      ),
    );
    gh.lazySingleton<_i708.ChatCubit>(
      () => _i708.ChatCubit(
        gh<_i94.ChatLocalDataSource>(),
        gh<_i917.SocketService>(),
        gh<_i852.AuthLocalDataSource>(),
        gh<_i420.ChatRepository>(),
        gh<_i850.ContactsService>(),
      ),
    );
    gh.lazySingleton<_i428.DriversRepository>(
      () => _i257.DriversRepositoryImpl(
        gh<_i1058.DriversRemoteDataSource>(),
        gh<_i560.FuelLocalDataSource>(),
        gh<_i659.CarsRepository>(),
      ),
    );
    gh.factory<_i675.RejectionDetailCubit>(
      () => _i675.RejectionDetailCubit(
        gh<_i1036.FuelSessionRepository>(),
        gh<_i659.CarsRepository>(),
        gh<_i1018.StationsRepository>(),
        gh<_i428.DriversRepository>(),
      ),
    );
    gh.factory<_i1028.InvitationsCubit>(
      () => _i1028.InvitationsCubit(gh<_i428.DriversRepository>()),
    );
    gh.factory<_i1033.FuelHomeCubit>(
      () => _i1033.FuelHomeCubit(
        gh<_i1036.FuelSessionRepository>(),
        gh<_i659.CarsRepository>(),
        gh<_i428.DriversRepository>(),
        gh<_i754.FuelTransactionsRepository>(),
        gh<_i112.FuelEventBus>(),
        gh<_i864.FuelPreferencesRepository>(),
      ),
    );
    gh.factory<_i790.CarDetailCubit>(
      () => _i790.CarDetailCubit(
        gh<_i659.CarsRepository>(),
        gh<_i428.DriversRepository>(),
        gh<_i754.FuelTransactionsRepository>(),
      ),
    );
    gh.factory<_i205.ChildSettingsCubit>(
      () => _i205.ChildSettingsCubit(
        gh<_i681.AllowanceRepository>(),
        gh<_i692.BiometricGateService>(),
      ),
    );
    gh.factory<_i791.InviteDriverCubit>(
      () => _i791.InviteDriverCubit(
        gh<_i850.ContactsService>(),
        gh<_i428.DriversRepository>(),
        gh<_i659.CarsRepository>(),
      ),
    );
    gh.factory<_i904.ParentWalletCubit>(
      () => _i904.ParentWalletCubit(gh<_i681.AllowanceRepository>()),
    );
    gh.factory<_i1035.CommentsCubit>(
      () => _i1035.CommentsCubit(
        gh<_i695.ReelsRepository>(),
        gh<_i853.ReelsInteractionCubit>(),
      ),
    );
    gh.factory<_i1037.CreatorProfileCubit>(
      () => _i1037.CreatorProfileCubit(
        gh<_i695.ReelsRepository>(),
        gh<_i853.ReelsInteractionCubit>(),
      ),
    );
    gh.factory<_i848.ChildAllowanceCubit>(
      () => _i848.ChildAllowanceCubit(
        gh<_i681.AllowanceRepository>(),
        gh<_i881.FamilyRepository>(),
      ),
    );
    return this;
  }
}

class _$AppModule extends _i667.AppModule {}

class _$StorageModule extends _i667.StorageModule {}

class _$LocalAuthModule extends _i692.LocalAuthModule {}
