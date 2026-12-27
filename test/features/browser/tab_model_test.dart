import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/features/browser/models/tab_model.dart';

void main() {
  test('toJson serializes persisted fields', () {
    final lastViewed = DateTime.utc(2025, 1, 2, 3, 4, 5);
    final tab = TabModel(
      url: 'https://example.com',
      title: 'Example',
      zoomLevel: 1.5,
      scrollPosition: 240,
      lastViewedAt: lastViewed,
    );
    expect(tab.toJson(), {
      'url': 'https://example.com',
      'title': 'Example',
      'zoomLevel': 1.5,
      'scrollPosition': 240.0,
      'lastViewedAt': lastViewed.toIso8601String(),
    });
  });

  test('fromJson restores persisted fields', () {
    final lastViewed = DateTime.utc(2025, 1, 2, 3, 4, 5);
    final tab = TabModel.fromJson({
      'url': 'https://example.com',
      'title': 'Example',
      'zoomLevel': 1.5,
      'scrollPosition': 240,
      'lastViewedAt': lastViewed.toIso8601String(),
    });
    expect(tab.url, 'https://example.com');
    expect(tab.title, 'Example');
    expect(tab.zoomLevel, 1.5);
    expect(tab.scrollPosition, 240.0);
    expect(tab.lastViewedAt, lastViewed);
    expect(tab.showStartPage, false);
  });

  test('fromJson missing lastViewedAt falls back to now', () {
    final before = DateTime.now();
    final tab = TabModel.fromJson({
      'url': 'https://example.com',
      'title': 'Old session',
    });
    final after = DateTime.now();
    expect(tab.lastViewedAt.isBefore(before), isFalse);
    expect(tab.lastViewedAt.isAfter(after), isFalse);
  });

  test('fromJson ignores wrong-typed fields instead of dropping the tab', () {
    final before = DateTime.now();
    final tab = TabModel.fromJson({
      'url': 'https://example.com',
      'title': 42,
      'zoomLevel': '1.5',
      'scrollPosition': null,
      'lastViewedAt': 1700000000000,
    });
    final after = DateTime.now();
    expect(tab.url, 'https://example.com');
    expect(tab.title, '');
    expect(tab.zoomLevel, 1.0);
    expect(tab.scrollPosition, 0.0);
    expect(tab.lastViewedAt.isBefore(before), isFalse);
    expect(tab.lastViewedAt.isAfter(after), isFalse);
  });

  test('fromJson with empty url derives showStartPage true', () {
    final tab = TabModel.fromJson({'url': ''});
    expect(tab.showStartPage, true);
    expect(tab.zoomLevel, 1.0);
    expect(tab.scrollPosition, 0.0);
  });

  test('restoring a blank start page drops the previous title', () {
    for (final url in ['', 'about:blank']) {
      final tab = TabModel.fromJson({'url': url, 'title': 'Old page'});
      expect(tab.showStartPage, isTrue);
      expect(tab.url, isEmpty);
      expect(tab.title, isEmpty);
    }
  });

  test('loading state follows copies but is not persisted', () {
    final tab = TabModel(url: 'https://example.com')
        .copyWith(isLoading: true, progress: 0.4)
        .copyWith(title: 'Example');
    expect(tab.isLoading, isTrue);
    expect(tab.progress, 0.4);
    expect(tab.toJson().keys, isNot(contains('isLoading')));
    expect(tab.toJson().keys, isNot(contains('progress')));
    final restored = TabModel.fromJson(tab.toJson());
    expect(restored.isLoading, isFalse);
    expect(restored.progress, 0);
  });

  test('copyWith preserves lastViewedAt unless replaced', () {
    final lastViewed = DateTime.utc(2025, 1, 2);
    final tab = TabModel(url: 'https://a.com', lastViewedAt: lastViewed);
    expect(tab.copyWith(title: 'A').lastViewedAt, lastViewed);
    final refreshed = DateTime.utc(2025, 3, 4);
    expect(tab.copyWith(lastViewedAt: refreshed).lastViewedAt, refreshed);
  });

  test('round-trip preserves values', () {
    final original = TabModel(
      url: 'https://a.com',
      title: 'A',
      zoomLevel: 2.0,
      scrollPosition: 10,
      lastViewedAt: DateTime.utc(2025, 1, 2, 3, 4, 5),
    );
    final restored = TabModel.fromJson(original.toJson());
    expect(restored.url, original.url);
    expect(restored.title, original.title);
    expect(restored.zoomLevel, original.zoomLevel);
    expect(restored.scrollPosition, original.scrollPosition);
    expect(restored.lastViewedAt, original.lastViewedAt);
  });

  test('start page tabs persist no scroll position', () {
    final startTab = TabModel(
      url: '',
      scrollPosition: 480,
      showStartPage: true,
    );
    expect(startTab.toJson()['scrollPosition'], 0.0);
    final urlOnly = TabModel(url: '', scrollPosition: 480);
    expect(urlOnly.toJson()['scrollPosition'], 0.0);
    final flagged = TabModel(
      url: 'https://a.com',
      scrollPosition: 480,
      showStartPage: true,
    );
    expect(flagged.toJson()['scrollPosition'], 0.0);
  });

  test('fromJson clears legacy start page scroll position', () {
    for (final url in ['', 'about:blank']) {
      final tab = TabModel.fromJson({
        'url': url,
        'title': 'Old page',
        'scrollPosition': 480,
      });
      expect(tab.showStartPage, isTrue);
      expect(tab.scrollPosition, 0.0);
    }
  });
}
