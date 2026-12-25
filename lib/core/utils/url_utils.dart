import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/core/utils/auth_token_cache.dart';

class UrlUtils {
  static String resolveMediaUrl(String? url) {
    if (url == null || url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) return url;

    // Use the same base URL as DioClient
    final baseUrl = AppConstants.apiBaseUrl;

    // Ensure baseUrl doesn't end with slash if url starts with one, or vice versa
    final cleanedBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanedUrl = url.startsWith('/') ? url : '/$url';

    return '$cleanedBaseUrl$cleanedUrl';
  }

  /// Whether [target] is our own API server: same scheme, host and port.
  static bool isOurServer(Uri target) {
    final api = Uri.parse(AppConstants.apiBaseUrl);
    return target.scheme == api.scheme &&
        target.host == api.host &&
        target.port == api.port;
  }

  /// Headers for loading the picture at [url] with `NetworkImage` or
  /// `CachedNetworkImage`. Some pictures on our server need a login (e.g.
  /// `/status/media/...`, which is guarded by `JwtAuthGuard` on the backend).
  ///
  /// Null when nobody is logged in, and null for every other website: a
  /// picture address can come from another user, and that website must never
  /// receive the login token.
  static Map<String, String>? authHeadersFor(String url) {
    final token = AuthTokenCache.token;
    if (token == null || token.isEmpty) return null;
    final target = Uri.tryParse(url);
    if (target == null || !isOurServer(target)) return null;
    return {'Authorization': 'Bearer $token'};
  }
}
