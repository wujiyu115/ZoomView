import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/features/browser/providers/browser_provider.dart';
import 'package:zoomview/features/browser/models/tab_model.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() => container.dispose());

  test('initial state has one tab', () {
    final state = container.read(browserProvider);
    expect(state.tabs.length, 1);
    expect(state.activeTabIndex, 0);
  });

  test('addTab creates new tab and switches to it', () {
    container.read(browserProvider.notifier).addTab('https://example.com');
    final state = container.read(browserProvider);
    expect(state.tabs.length, 2);
    expect(state.activeTabIndex, 1);
    expect(state.tabs[1].url, 'https://example.com');
  });

  test('closeTab removes tab and adjusts index', () {
    container.read(browserProvider.notifier).addTab('https://example.com');
    container.read(browserProvider.notifier).closeTab(0);
    final state = container.read(browserProvider);
    expect(state.tabs.length, 1);
    expect(state.activeTabIndex, 0);
    expect(state.tabs[0].url, 'https://example.com');
  });

  test('closeTab on last tab creates new empty tab', () {
    container.read(browserProvider.notifier).closeTab(0);
    final state = container.read(browserProvider);
    expect(state.tabs.length, 1);
  });

  test('switchTab updates activeTabIndex', () {
    container.read(browserProvider.notifier).addTab('https://example.com');
    container.read(browserProvider.notifier).switchTab(0);
    expect(container.read(browserProvider).activeTabIndex, 0);
  });

  test('background loads keep separate progress across tab switches', () {
    final browser = container.read(browserProvider.notifier);
    browser.hideStartPage(0);
    browser.setLoading(0, true);
    browser.setProgress(0, 0.2);
    browser.addTab('https://example.com');
    expect(container.read(browserProvider).isLoading, isFalse);
    expect(container.read(browserProvider).progress, 0);

    browser.setLoading(1, true);
    browser.setProgress(1, 0.7);
    browser.setProgress(0, 1);
    browser.setLoading(0, false);
    expect(container.read(browserProvider).isLoading, isTrue);
    expect(container.read(browserProvider).progress, 0.7);
    browser.switchTab(0);
    expect(container.read(browserProvider).isLoading, isFalse);
    browser.setLoading(0, true);
    expect(container.read(browserProvider).progress, 0);
    browser.switchTab(1);
    expect(container.read(browserProvider).progress, 0.7);
  });

  test('page callbacks follow tab IDs across index changes and closure', () {
    final browser = container.read(browserProvider.notifier);
    browser.addTab('https://a.com');
    final a = container.read(browserProvider).activeTab.id;
    browser.addTab('https://b.com');
    final b = container.read(browserProvider).activeTab.id;
    browser.switchTab(1);
    browser.closeTab(1);
    final state = container.read(browserProvider);
    expect(state.pageIndex(a), isNull);
    expect(state.pageIndex(b), 1);
  });

  test('home clears page state and ignores blank navigation', () {
    final browser = container.read(browserProvider.notifier);
    browser.addTab('https://example.com');
    browser.updateTitle(1, 'Example');
    browser.setLoading(1, true);
    browser.setProgress(1, 0.5);
    browser.showStartPageAt(1);
    browser.updateUrl(1, 'about:blank');
    final state = container.read(browserProvider);
    expect(state.activeTab.showStartPage, isTrue);
    expect(state.pageIndex(state.activeTab.id), isNull);
    expect(state.activeTab.url, isEmpty);
    expect(state.activeTab.title, isEmpty);
    expect(state.isLoading, isFalse);
    expect(state.progress, 0);
  });

  test('updateZoom clamps to range', () {
    container.read(browserProvider.notifier).updateZoom(0, 5.0);
    expect(container.read(browserProvider).tabs[0].zoomLevel, 3.0);
    container.read(browserProvider.notifier).updateZoom(0, 0.1);
    expect(container.read(browserProvider).tabs[0].zoomLevel, 0.5);
  });

  test('updateUrl changes tab URL', () {
    container.read(browserProvider.notifier).updateUrl(0, 'https://changed.com');
    expect(container.read(browserProvider).tabs[0].url, 'https://changed.com');
  });

  test('updateTitle changes tab title', () {
    container.read(browserProvider.notifier).updateTitle(0, 'New Title');
    expect(container.read(browserProvider).tabs[0].title, 'New Title');
  });

  test('restoreTabs replaces state with given tabs and index', () {
    container.read(browserProvider.notifier).restoreTabs([
      TabModel(url: 'https://a.com'),
      TabModel(url: 'https://b.com'),
    ], 1);
    final state = container.read(browserProvider);
    expect(state.tabs.length, 2);
    expect(state.activeTabIndex, 1);
    expect(state.tabs[1].url, 'https://b.com');
  });

  test('restoreTabs clamps out-of-range activeIndex', () {
    container.read(browserProvider.notifier)
        .restoreTabs([TabModel(url: 'https://a.com')], 5);
    expect(container.read(browserProvider).activeTabIndex, 0);
  });

  test('restoreTabs ignores empty list', () {
    container.read(browserProvider.notifier).restoreTabs([], 0);
    expect(container.read(browserProvider).tabs.length, 1);
  });

  test('restoreTabs refreshes lastViewedAt on the active tab only', () {
    final old = DateTime.utc(2020, 1, 1);
    container.read(browserProvider.notifier).restoreTabs([
      TabModel(url: 'https://a.com', lastViewedAt: old),
      TabModel(url: 'https://b.com', lastViewedAt: old),
    ], 1);
    final tabs = container.read(browserProvider).tabs;
    expect(tabs[0].lastViewedAt, old);
    expect(tabs[1].lastViewedAt.isAfter(old), isTrue);
  });

  test('switchTab refreshes lastViewedAt of the activated tab', () {
    final old = DateTime.utc(2020, 1, 1);
    final browser = container.read(browserProvider.notifier);
    browser.restoreTabs([
      TabModel(url: 'https://a.com', lastViewedAt: old),
      TabModel(url: 'https://b.com', lastViewedAt: old),
    ], 0);
    browser.switchTab(1);
    expect(container.read(browserProvider).tabs[1].lastViewedAt.isAfter(old),
        isTrue);
  });

  test('closeTab refreshes lastViewedAt when another tab becomes active', () {
    final old = DateTime.utc(2020, 1, 1);
    container.read(browserProvider.notifier).restoreTabs([
      TabModel(url: 'https://a.com', lastViewedAt: old),
      TabModel(url: 'https://b.com', lastViewedAt: old),
    ], 0);
    container.read(browserProvider.notifier).closeTab(0);
    final state = container.read(browserProvider);
    expect(state.activeTabIndex, 0);
    expect(state.tabs.single.url, 'https://b.com');
    expect(state.tabs.single.lastViewedAt.isAfter(old), isTrue);
  });
}
