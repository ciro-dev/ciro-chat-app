import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart' hide PermissionStatus;
import 'package:injectable/injectable.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/core/utils/phone_number.dart';
import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';

/// The name of each number in [params.contacts], with the numbers written the
/// way the server has them. [params.countryCode] belongs to the user's own
/// number: it completes the numbers that were saved without one.
@visibleForTesting
Map<String, String> namesByPhone(
  ({List<Contact> contacts, String? countryCode}) params,
) => {
  for (final contact in params.contacts)
    for (final phone in contact.phones)
      ?internationalNumber(phone.number, countryCode: params.countryCode):
          contact.displayName ?? '',
};

enum SaveContactResult { saved, noAccess, failed }

enum ContactsAnswer {
  allowed,
  refused,

  /// The phone does not ask again: only its settings can change the answer.
  refusedForGood,
}

/// The user did not allow the app to send their contacts.
class ContactsNotAllowed implements Exception {
  const ContactsNotAllowed();

  @override
  String toString() => 'Contact permission denied';
}

/// Finds the people of the phone's address book who use Ciro. For that the
/// numbers go to the server, so it happens only after the user agreed to it on
/// the page that explains it, and stops when they turn it off.
@lazySingleton
class ContactsService {
  ContactsService(this._dioClient, this._authLocal);

  final DioClient _dioClient;
  final AuthLocalDataSource _authLocal;

  /// The id of the account whose user agreed. Another account on the same
  /// phone is asked again.
  static const _agreedKey = 'contacts_sync_agreed_by';

  /// The server refuses a longer list.
  static const maxNumbers = 5000;

  /// Whether the user agreed and the phone still gives access.
  Future<bool> isAllowed() async =>
      await _hasAgreed() && _canRead(await Permission.contacts.status);

  Future<bool> _hasAgreed() async {
    final userId = await _authLocal.getUserId();
    final prefs = await SharedPreferences.getInstance();
    return userId != null && prefs.getString(_agreedKey) == userId;
  }

  /// iPhone users can share only some of their contacts.
  static bool _canRead(PermissionStatus status) =>
      status.isGranted || status.isLimited;

  /// The user agreed to send the numbers: asks the phone for access.
  Future<ContactsAnswer> allow() async {
    final status = await Permission.contacts.request();
    if (!_canRead(status)) {
      return status.isPermanentlyDenied || status.isRestricted
          ? ContactsAnswer.refusedForGood
          : ContactsAnswer.refused;
    }
    final userId = await _authLocal.getUserId();
    if (userId == null) return ContactsAnswer.refused;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_agreedKey, userId);
    return ContactsAnswer.allowed;
  }

  /// Deletes the numbers from the server and sends no more. Throws when the
  /// server cannot be reached; then nothing has changed.
  Future<void> turnOff() async {
    await _dioClient.dio.delete<void>('/users/me/contacts');
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_agreedKey);
  }

  Future<Map<String, String>> _readPhone() async => compute(namesByPhone, (
    contacts: await FlutterContacts.getAll(properties: {ContactProperty.phone}),
    countryCode: countryCodeOf(await _authLocal.getUserPhone() ?? ''),
  ));

  /// The names of the saved numbers, for example for the map. Nothing leaves
  /// the phone. Empty without access.
  Future<Map<String, String>> getDeviceContactsPhoneToName() async =>
      _canRead(await Permission.contacts.status) ? _readPhone() : {};

  /// Adds a contact to the phone's own address book.
  Future<SaveContactResult> saveContact({
    required String firstName,
    required String lastName,
    required String phone,
  }) async {
    try {
      if (!_canRead(await Permission.contacts.request())) {
        return SaveContactResult.noAccess;
      }
      await FlutterContacts.create(
        Contact(
          name: Name(first: firstName, last: lastName),
          phones: [Phone(number: phone)],
        ),
      );
      return SaveContactResult.saved;
    } catch (e) {
      debugPrint('[ContactsService] saveContact failed: $e');
      return SaveContactResult.failed;
    }
  }

  /// Sends the numbers to the server and returns the people who use Ciro.
  /// Throws [ContactsNotAllowed] unless [isAllowed].
  Future<List<ChatSession>> syncContacts() async {
    if (!await _hasAgreed()) throw const ContactsNotAllowed();
    if (!_canRead(await Permission.contacts.status)) {
      // Taken back in the phone's settings, so the server forgets them too.
      await turnOff();
      throw const ContactsNotAllowed();
    }

    final phoneToName = await _readPhone();
    if (phoneToName.isEmpty) return [];

    final response = await _dioClient.dio.post<dynamic>(
      '/users/sync-contacts',
      data: {'phoneNumbers': phoneToName.keys.take(maxNumbers).toList()},
    );
    final raw = response.data;
    final people = raw is List
        ? raw
        : (raw['data'] ?? raw['users'] ?? []) as List<dynamic>;
    return [for (final person in people) _session(person, phoneToName)];
  }

  static ChatSession _session(dynamic json, Map<String, String> phoneToName) {
    final phone = json['phoneNumber'] as String? ?? '';
    final savedName = phoneToName[phone] ?? '';
    return ChatSession(
      id: json['id'] ?? json['_id'] ?? 'tmp',
      name: savedName.isNotEmpty ? savedName : (json['name'] ?? 'Unknown'),
      lastMessage: 'Tap to start chatting',
      timestamp: DateTime.now(),
      avatarUrl: json['avatarUrl'] ?? json['profilePicture'] ?? '',
      isOnline: json['isOnline'] == true,
      phoneNumber: phone,
    );
  }
}
