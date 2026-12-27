import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/features/bookmarks/bookmark_url.dart';

void main() {
  group('normalizeBookmarkUrl', () {
    test('keeps absolute http and https urls', () {
      expect(
        normalizeBookmarkUrl('https://example.com/path?q=1'),
        'https://example.com/path?q=1',
      );
      expect(normalizeBookmarkUrl('http://example.com'), 'http://example.com');
    });

    test('adds https to bare domains', () {
      expect(normalizeBookmarkUrl('example.com'), 'https://example.com');
      expect(
        normalizeBookmarkUrl('www.example.com/docs'),
        'https://www.example.com/docs',
      );
      expect(
        normalizeBookmarkUrl('example.com:8080'),
        'https://example.com:8080',
      );
      expect(normalizeBookmarkUrl('  example.com  '), 'https://example.com');
    });

    test('rejects non-http schemes and malformed input', () {
      expect(normalizeBookmarkUrl(''), isNull);
      expect(normalizeBookmarkUrl('   '), isNull);
      expect(normalizeBookmarkUrl('not a url'), isNull);
      expect(normalizeBookmarkUrl('example'), isNull);
      expect(normalizeBookmarkUrl('ftp://example.com'), isNull);
      expect(normalizeBookmarkUrl('javascript:alert(1)'), isNull);
      expect(normalizeBookmarkUrl('https://'), isNull);
      expect(normalizeBookmarkUrl('https://exa mple.com'), isNull);
    });
  });
}
