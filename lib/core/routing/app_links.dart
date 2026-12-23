/// The domain of the links that open the app: profile links and reels.
/// `AndroidManifest.xml` and `Runner.entitlements` name it too.
const appLinkHost = 'ciro.app';

const _linkPaths = ['/reels/', '/u/'];
const _targetParam = 'redirect';

/// The in-app location of [link] when it is one that people open from outside
/// the app, else `null`. The scheme and host are dropped: an https link keeps
/// them in the router's URI.
String? linkLocation(Uri link) {
  if (!_linkPaths.any(link.path.startsWith)) return null;
  return link.hasQuery ? '${link.path}?${link.query}' : link.path;
}

/// [location], carrying a link to open once the user is signed in.
String withLinkTarget(String location, String? target) => target == null
    ? location
    : '$location?$_targetParam=${Uri.encodeComponent(target)}';

/// The link [withLinkTarget] put on [uri]. Any other target counts as none,
/// so it can't become an open redirect.
String? linkTargetOf(Uri uri) {
  final target = Uri.tryParse(uri.queryParameters[_targetParam] ?? '');
  return target == null ? null : linkLocation(target);
}
