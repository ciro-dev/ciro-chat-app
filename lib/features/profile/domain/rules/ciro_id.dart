import '../../../../core/routing/app_links.dart';

const _idPattern = '[A-Za-z0-9_]{3,30}';

/// The server's rule for a Ciro ID: 3 to 30 letters, digits or `_`.
final _ciroId = RegExp('^$_idPattern\$');

bool isValidCiroId(String value) => _ciroId.hasMatch(value);

final _profileLinkPath = RegExp('^/u/($_idPattern)/([0-9a-f]{10})\$');

/// The Ciro ID and code of a profile link, `https://ciro.app/u/<id>/<code>`.
/// Returns `null` for anything else.
({String ciroId, String code})? parseProfileLink(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || !uri.isScheme('https') || uri.host != appLinkHost) {
    return null;
  }
  final match = _profileLinkPath.firstMatch(uri.path);
  if (match == null) return null;
  return (ciroId: match[1]!.toLowerCase(), code: match[2]!);
}
