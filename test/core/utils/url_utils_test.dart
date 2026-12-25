import 'package:ciro_chat_app/core/utils/auth_token_cache.dart';
import 'package:ciro_chat_app/core/utils/url_utils.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    dotenv.loadFromString(envString: 'API_URL=https://api.example.com');
    AuthTokenCache.set('secret-token');
  });
  tearDown(() => AuthTokenCache.set(null));

  group('authHeadersFor', () {
    const loggedIn = {'Authorization': 'Bearer secret-token'};

    test('sends the login token to our own server', () {
      for (final url in [
        'https://api.example.com/status/media/1/a.jpg',
        'https://api.example.com:443/uploads/a.jpg',
        'https://API.example.com/uploads/a.jpg',
      ]) {
        expect(UrlUtils.authHeadersFor(url), loggedIn, reason: url);
      }
      expect(
        UrlUtils.authHeadersFor(UrlUtils.resolveMediaUrl('/uploads/a.jpg')),
        loggedIn,
      );
    });

    test('never sends it to another website', () {
      for (final url in [
        'https://evil.example.org/a.jpg',
        'https://api.example.com.evil.org/a.jpg',
        'https://evil.org/https://api.example.com/a.jpg',
        'https://api.example.com@evil.org/a.jpg',
        'https://sub.api.example.com/a.jpg',
        'http://api.example.com/a.jpg',
        'https://api.example.com:8443/a.jpg',
        '//evil.org/a.jpg',
        '/uploads/a.jpg',
        'https://[',
        '',
      ]) {
        expect(UrlUtils.authHeadersFor(url), isNull, reason: url);
      }
    });

    test('is empty when nobody is logged in', () {
      AuthTokenCache.set(null);

      expect(
        UrlUtils.authHeadersFor('https://api.example.com/uploads/a.jpg'),
        isNull,
      );
    });
  });
}
