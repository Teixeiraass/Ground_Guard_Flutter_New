/// URLs that come from outside the app (the API, content managed by
/// someone else) are only opened when they are what we expect. A link to
/// "the store" must not be able to dial a number, open another app through
/// its custom scheme or load a plain-HTTP page.
library;

const _storeHosts = {'play.google.com', 'apps.apple.com', 'itunes.apple.com'};

/// A link to this app's store page, or null when [url] is anything else.
Uri? storeUri(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return null;

  final host = uri.host.toLowerCase();
  if (uri.scheme == 'https' && _storeHosts.contains(host)) return uri;
  if (uri.scheme == 'itms-apps' && _storeHosts.contains(host)) return uri;
  if (uri.scheme == 'market' && host == 'details') return uri;
  return null;
}

/// An https web link, or null when [url] is anything else.
Uri? httpsUri(String? url) {
  final uri = Uri.tryParse((url ?? '').trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri;
}
