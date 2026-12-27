import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/features/browser/models/tab_model.dart';
import 'package:zoomview/features/browser/providers/browser_provider.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';
import 'package:zoomview/features/settings/providers/settings_provider.dart';

class _RecordingSettings extends SettingsNotifier {
  _RecordingSettings(this.initial, this.defaultZoom);
  final Map<String, double> initial;
  final double defaultZoom;
  final writes = <(String, double?)>[];

  @override
  SettingsModel build() => SettingsModel(
    siteZoomLevels: Map<String, double>.unmodifiable(initial),
    defaultZoom: defaultZoom,
  );

  @override
  Future<void> setSiteZoom(String host, double? zoom) async {
    writes.add((host, zoom));
    final levels = Map<String, double>.from(state.siteZoomLevels);
    if (zoom == null) {
      levels.remove(host);
    } else {
      levels[host] = zoom;
    }
    state = state.copyWith(siteZoomLevels: levels);
  }
}

void main() {
  ProviderContainer make(
    Map<String, double> levels, {
    double defaultZoom = 1.0,
  }) {
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(
          () => _RecordingSettings(levels, defaultZoom),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('new start tabs use the configured default zoom', () {
    final container = make({}, defaultZoom: 1.3);
    final browser = container.read(browserProvider.notifier);
    expect(container.read(browserProvider).activeTab.zoomLevel, 1.3);
    browser.addTab('', showStartPage: true);
    expect(container.read(browserProvider).activeTab.zoomLevel, 1.3);
  });

  test('siteZoomHost normalizes web hosts and rejects blank pages', () {
    expect(siteZoomHost('https://Example.COM/a'), 'example.com');
    expect(siteZoomHost('http://localhost:8080'), 'localhost');
    expect(siteZoomHost('about:blank'), isNull);
    expect(siteZoomHost(''), isNull);
    expect(siteZoomHost('file:///tmp/a'), isNull);
  });

  test('navigating to a remembered host applies its saved zoom', () {
    final container = make({'b.com': 1.6, 'a.com': 1.2});
    final browser = container.read(browserProvider.notifier);
    browser.updateUrl(0, 'https://a.com/start');
    browser.updateUrl(0, 'https://b.com/page');
    expect(container.read(browserProvider).tabs[0].zoomLevel, 1.6);
    browser.updateUrl(0, 'https://b.com/next');
    expect(container.read(browserProvider).tabs[0].zoomLevel, 1.6);
  });

  test(
    'leaving a remembered host without a saved target restores default zoom',
    () {
      final container = make({'a.com': 1.8});
      final browser = container.read(browserProvider.notifier);
      browser.updateUrl(0, 'https://a.com/start');
      browser.updateUrl(0, 'https://other.com/');
      expect(container.read(browserProvider).tabs[0].zoomLevel, 1.0);
    },
  );

  test('navigating between unremembered sites preserves the tab zoom', () {
    final container = make({'a.com': 1.8});
    final browser = container.read(browserProvider.notifier);
    browser.updateZoom(0, 1.4);
    browser.updateUrl(0, 'https://other.com/');
    browser.updateUrl(0, 'https://another.com/');
    expect(container.read(browserProvider).tabs[0].zoomLevel, 1.4);
  });

  test('changing zoom on a remembered site updates its saved value', () {
    final container = make({'a.com': 1.5});
    final browser = container.read(browserProvider.notifier);
    browser.hideStartPage(0);
    browser.updateUrl(0, 'https://a.com/start');
    browser.updateZoom(0, 1.7);
    final notifier =
        container.read(settingsProvider.notifier) as _RecordingSettings;
    expect(notifier.writes.last.$1, 'a.com');
    expect(notifier.writes.last.$2, 1.7);
  });

  test('changing zoom on an unremembered site does not save a preference', () {
    final container = make({'a.com': 1.5});
    final browser = container.read(browserProvider.notifier);
    browser.updateUrl(0, 'https://other.com/');
    browser.updateZoom(0, 1.7);
    final notifier =
        container.read(settingsProvider.notifier) as _RecordingSettings;
    expect(notifier.writes, isEmpty);
  });

  test('going home from a remembered site resets to default zoom', () {
    final container = make({'a.com': 1.5});
    final browser = container.read(browserProvider.notifier);
    browser.updateUrl(0, 'https://a.com/start');
    browser.showStartPageAt(0);
    expect(container.read(browserProvider).tabs[0].zoomLevel, 1.0);
  });

  test('restored session applies site preference on its first URL update', () {
    final container = make({'a.com': 1.6});
    container.read(browserProvider.notifier).restoreTabs([
      TabModel(url: 'https://a.com', zoomLevel: 2.0),
    ], 0);
    // URL already stored from session; updateUrl resolves against the same host.
    expect(container.read(browserProvider).tabs[0].zoomLevel, 2.0);
    container.read(browserProvider.notifier).updateUrl(0, 'https://a.com/page');
    expect(container.read(browserProvider).tabs[0].zoomLevel, 1.6);
  });
}
