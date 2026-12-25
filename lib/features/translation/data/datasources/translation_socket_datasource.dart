import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/socket_service.dart';
import '../../domain/entities/translation_subscription.dart';

/// Wraps [SocketService] so `TranslationCubit` never touches it directly
/// (Constitution IV — one singleton `SocketService`).
@injectable
class TranslationSocketDataSource {
  final SocketService _socketService;

  TranslationSocketDataSource(this._socketService);

  void subscribe({
    required String roomId,
    required String speakerId,
    required String targetLanguage,
    required TranslationMode mode,
  }) {
    _socketService.emitTranslationSubscribe(
      roomId: roomId,
      speakerId: speakerId,
      targetLanguage: targetLanguage,
      mode: mode.name,
    );
  }

  void unsubscribe({required String roomId, required String speakerId}) {
    _socketService.emitTranslationUnsubscribe(
      roomId: roomId,
      speakerId: speakerId,
    );
  }

  void changeLanguage({
    required String roomId,
    required String speakerId,
    required String targetLanguage,
    required TranslationMode mode,
  }) {
    _socketService.emitTranslationChangeLanguage(
      roomId: roomId,
      speakerId: speakerId,
      targetLanguage: targetLanguage,
      mode: mode.name,
    );
  }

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
    _socketService.onTranslationSubscribed = cb == null
        ? null
        : (data) => cb(
            '${data['speakerId'] ?? ''}',
            '${data['targetLanguage'] ?? ''}',
            data['remainingSeconds'] is int ? data['remainingSeconds'] : 0,
            mode: TranslationMode.fromWire(data['mode']),
            voiceIdentity: data['voiceIdentity']?.toString(),
            model: data['model']?.toString(),
          );
  }

  set onUnsubscribed(void Function(String speakerId)? cb) {
    _socketService.onTranslationUnsubscribed = cb;
  }

  set onDenied(void Function(String speakerId, String reason)? cb) {
    _socketService.onTranslationDenied = cb;
  }

  set onUnavailable(
    void Function(String speakerId, String reason, bool transient)? cb,
  ) {
    _socketService.onTranslationUnavailable = cb;
  }

  set onCreditsLow(void Function(String speakerId, int remainingSeconds)? cb) {
    _socketService.onCreditsLow = cb;
  }

  set onCreditsExhausted(void Function(String speakerId)? cb) {
    _socketService.onCreditsExhausted = cb;
  }

  ValueListenable<Set<String>> get translatedRooms =>
      _socketService.translatedRooms;

  void addReconnectListener(void Function() cb) {
    _socketService.addReconnectListener(cb);
  }

  void removeReconnectListener(void Function() cb) {
    _socketService.removeReconnectListener(cb);
  }

  /// Synchronous connectivity check — used by `TranslationRepositoryImpl` to
  /// determine `Left(SocketFailure)` vs `Right(unit)`.
  bool get isConnected => _socketService.isConnected;
}
