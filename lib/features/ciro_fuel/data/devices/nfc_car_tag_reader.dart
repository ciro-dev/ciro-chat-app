import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';
import 'package:nfc_manager/nfc_manager_ios.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/services/car_tag_reader.dart';
import 'nfc_tag_id.dart';

/// Reads the car tag UID (contracts/nfc-qr.md §1, §4). The only file that
/// imports `nfc_manager`.
@Injectable(as: CarTagReader)
class NfcCarTagReader implements CarTagReader {
  NfcCarTagReader();

  static const _timeout = Duration(seconds: 60);

  Completer<String?>? _pending;

  @override
  Future<TagAvailability> availability() async {
    try {
      return switch (await NfcManager.instance.checkAvailability()) {
        NfcAvailability.enabled => TagAvailability.enabled,
        NfcAvailability.disabled => TagAvailability.disabled,
        NfcAvailability.unsupported => TagAvailability.unsupported,
      };
    } catch (e) {
      debugPrint('[NfcCarTagReader] availability: $e');
      return TagAvailability.unsupported;
    }
  }

  @override
  Future<String?> readTagId() async {
    await stop();
    final done = Completer<String?>();
    _pending = done;
    try {
      await NfcManager.instance.startSession(
        pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693},
        alertMessageIos: 'fuel.start.nfc_alert'.tr(),
        onDiscovered: (tag) async {
          final id = _idOf(tag);
          if (done.isCompleted) return;
          done.complete(id);
          try {
            await NfcManager.instance.stopSession(
              alertMessageIos: id == null ? null : '✓',
            );
          } catch (e) {
            debugPrint('[NfcCarTagReader] stop after read: $e');
          }
        },
        onSessionErrorIos: (_) {
          if (!done.isCompleted) done.complete(null);
        },
      );
    } catch (e) {
      debugPrint('[NfcCarTagReader] start: $e');
      if (!done.isCompleted) done.complete(null);
    }
    final id = await done.future.timeout(_timeout, onTimeout: () => null);
    if (identical(_pending, done)) _pending = null;
    if (!done.isCompleted) done.complete(null);
    await _stopQuietly();
    return id;
  }

  static String? _idOf(NfcTag tag) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = NfcTagAndroid.from(tag);
      return android == null ? null : nfcTagIdFromBytes(android.id);
    }
    final bytes =
        MiFareIos.from(tag)?.identifier ??
        Iso7816Ios.from(tag)?.identifier ??
        Iso15693Ios.from(tag)?.identifier;
    return bytes == null ? null : nfcTagIdFromBytes(bytes);
  }

  @override
  Future<void> stop() async {
    final p = _pending;
    _pending = null;
    if (p != null && !p.isCompleted) p.complete(null);
    await _stopQuietly();
  }

  Future<void> _stopQuietly() async {
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {
      // No open session.
    }
  }
}
