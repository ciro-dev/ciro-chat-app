import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/caption.dart';
import '../../domain/entities/translation_subscription.dart';
import '../../domain/repositories/translation_repository.dart';
import '../datasources/translation_data_channel_datasource.dart';
import '../datasources/translation_remote_datasource.dart';
import '../datasources/translation_socket_datasource.dart';
import '../datasources/translation_voice_datasource.dart';

@LazySingleton(as: TranslationRepository)
class TranslationRepositoryImpl implements TranslationRepository {
  final TranslationDataChannelDataSource _dataChannelDataSource;
  final TranslationSocketDataSource _socketDataSource;
  final TranslationRemoteDataSource _remoteDataSource;
  final TranslationVoiceDataSource _voiceDataSource;

  TranslationRepositoryImpl(
    this._dataChannelDataSource,
    this._socketDataSource,
    this._remoteDataSource,
    this._voiceDataSource,
  );

  @override
  Stream<Caption> attachRoom(Room room) {
    _voiceDataSource.attach(room);
    return _dataChannelDataSource.attach(room);
  }

  @override
  void setTranslatedVoice(String speakerId, String? voiceIdentity) =>
      _voiceDataSource.setVoice(speakerId, voiceIdentity);

  @override
  Either<Failure, Unit> subscribe({
    required String roomId,
    required String speakerId,
    required String targetLanguage,
    required TranslationMode mode,
  }) {
    if (!_socketDataSource.isConnected) return Left(const SocketFailure());
    _socketDataSource.subscribe(
      roomId: roomId,
      speakerId: speakerId,
      targetLanguage: targetLanguage,
      mode: mode,
    );
    return Right(unit);
  }

  @override
  Either<Failure, Unit> unsubscribe({
    required String roomId,
    required String speakerId,
  }) {
    if (!_socketDataSource.isConnected) return Left(const SocketFailure());
    _socketDataSource.unsubscribe(roomId: roomId, speakerId: speakerId);
    return Right(unit);
  }

  @override
  Either<Failure, Unit> changeLanguage({
    required String roomId,
    required String speakerId,
    required String targetLanguage,
    required TranslationMode mode,
  }) {
    if (!_socketDataSource.isConnected) return Left(const SocketFailure());
    _socketDataSource.changeLanguage(
      roomId: roomId,
      speakerId: speakerId,
      targetLanguage: targetLanguage,
      mode: mode,
    );
    return Right(unit);
  }

  @override
  set onSubscribed(
    void Function(
      String speakerId,
      String targetLanguage,
      int remainingSeconds, {
      TranslationMode mode,
      String? voiceIdentity,
      String? model,
    })?
    cb,
  ) {
    _socketDataSource.onSubscribed = cb;
  }

  @override
  set onUnsubscribed(void Function(String speakerId)? cb) {
    _socketDataSource.onUnsubscribed = cb;
  }

  @override
  set onDenied(void Function(String speakerId, String reason)? cb) {
    _socketDataSource.onDenied = cb;
  }

  @override
  set onUnavailable(
    void Function(String speakerId, String reason, bool transient)? cb,
  ) {
    _socketDataSource.onUnavailable = cb;
  }

  @override
  set onCreditsLow(void Function(String speakerId, int remainingSeconds)? cb) {
    _socketDataSource.onCreditsLow = cb;
  }

  @override
  set onCreditsExhausted(void Function(String speakerId)? cb) {
    _socketDataSource.onCreditsExhausted = cb;
  }

  @override
  ValueListenable<Set<String>> get translatedRooms =>
      _socketDataSource.translatedRooms;

  @override
  Future<Either<Failure, int>> remainingSeconds() async {
    try {
      return Right(await _remoteDataSource.remainingSeconds());
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      debugPrint('[TranslationRepository] balance failed: $e');
      return Left(ServerFailure('$e'));
    }
  }

  @override
  void addReconnectListener(void Function() cb) {
    _socketDataSource.addReconnectListener(cb);
  }

  @override
  void removeReconnectListener(void Function() cb) {
    _socketDataSource.removeReconnectListener(cb);
  }
}
