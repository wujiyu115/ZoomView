import 'package:zoomview/core/constants.dart';

/// Turns address-bar or search-bar input into a navigable URL, or null when
/// the input is blank and there is nothing to navigate to.
String? resolveUrlInput(String input, String searchEngine) {
  final text = input.trim();
  if (text.isEmpty) return null;
  if (text.startsWith('http://') || text.startsWith('https://')) {
    return text;
  }
  final host = text.split('/').first.split(':').first;
  final isLocal = host == 'localhost' ||
      host == '127.0.0.1' ||
      host == '0.0.0.0' ||
      host.startsWith('192.168.') ||
      host.startsWith('10.') ||
      RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(host);
  final hasPort = RegExp(r':\d').hasMatch(text);
  final looksLikeHost = text.contains('.') && !text.contains(' ');
  if (isLocal || hasPort || looksLikeHost) {
    return '${isLocal ? 'http' : 'https'}://$text';
  }
  final template = AppConstants.searchEngines[searchEngine] ??
      AppConstants.searchEngines['Google']!;
  return template.replaceFirst('%s', Uri.encodeComponent(text));
}
