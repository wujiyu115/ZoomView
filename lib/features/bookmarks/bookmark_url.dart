/// Accepts absolute http/https URLs or a bare domain, returning a normalized
/// URL, or null when the input is not a usable web address.
String? normalizeBookmarkUrl(String input) {
  final text = input.trim();
  if (text.isEmpty || RegExp(r'\s').hasMatch(text)) return null;
  // A colon followed by a digit is a port, not a scheme.
  final scheme = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*):(?!\d)').firstMatch(text);
  if (scheme != null) {
    final name = scheme.group(1)!.toLowerCase();
    if (name != 'http' && name != 'https') return null;
  }
  final uri = Uri.tryParse(scheme == null ? 'https://$text' : text);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  final host = uri.host;
  final validHost =
      host == 'localhost' ||
      RegExp(
        r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$',
      ).hasMatch(host);
  if (!validHost) return null;
  return uri.toString();
}
