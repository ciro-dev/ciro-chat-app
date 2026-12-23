import 'package:ciro_chat_app/core/services/callkit_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a hidden photo gives the call screen no avatar', () async {
    expect(await callKitAvatar(null), isNull);
    expect(await callKitAvatar(''), isNull);
  });

  test('a full URL works before .env is loaded', () async {
    expect(dotenv.isInitialized, isFalse);
    expect(await callKitAvatar('https://x.com/a.jpg'), 'https://x.com/a.jpg');
  });

  test('a relative path gets the server address', () async {
    dotenv.loadFromString(envString: 'API_URL=https://api.example.com');
    expect(
      await callKitAvatar('/uploads/avatars/a.jpg'),
      'https://api.example.com/uploads/avatars/a.jpg',
    );
  });
}
