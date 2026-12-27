import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zoomview/core/constants.dart';
import 'package:zoomview/features/settings/providers/settings_provider.dart';
import '../models/tab_model.dart';

String? siteZoomHost(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  return uri.host.isEmpty ? null : uri.host.toLowerCase();
}

class BrowserState {
  final List<TabModel> tabs;
  final int activeTabIndex;

  const BrowserState({required this.tabs, this.activeTabIndex = 0});

  TabModel get activeTab => tabs[activeTabIndex];

  bool get isLoading => activeTab.isLoading;

  double get progress => activeTab.progress;

  int? pageIndex(String tabId) {
    final index = tabs.indexWhere((tab) => tab.id == tabId);
    return index < 0 || tabs[index].showStartPage ? null : index;
  }

  BrowserState copyWith({List<TabModel>? tabs, int? activeTabIndex}) {
    return BrowserState(
      tabs: tabs ?? this.tabs,
      activeTabIndex: activeTabIndex ?? this.activeTabIndex,
    );
  }
}

final browserProvider = NotifierProvider<BrowserNotifier, BrowserState>(
  BrowserNotifier.new,
);

class BrowserNotifier extends Notifier<BrowserState> {
  @override
  BrowserState build() {
    ref.listen(settingsProvider.select((s) => s.defaultZoom), (prev, zoom) {
      state = state.copyWith(tabs: [
        for (final tab in state.tabs)
          if (tab.showStartPage) tab.copyWith(zoomLevel: zoom) else tab,
      ]);
    });
    return BrowserState(tabs: [_newTab('', true)]);
  }

  TabModel _newTab(String url, bool showStartPage) {
    final settings = ref.read(settingsProvider);
    return TabModel(
      url: url,
      showStartPage: showStartPage,
      zoomLevel: settings.siteZoomLevels[siteZoomHost(url)] ?? settings.defaultZoom,
    );
  }

  void restoreTabs(List<TabModel> tabs, int activeIndex) {
    if (tabs.isEmpty) return;
    final index = activeIndex.clamp(0, tabs.length - 1);
    final newTabs = [...tabs];
    newTabs[index] = newTabs[index].copyWith(lastViewedAt: DateTime.now());
    state = BrowserState(tabs: newTabs, activeTabIndex: index);
  }

  void addTab(String url, {bool showStartPage = false}) {
    final newTab = _newTab(url, showStartPage);
    final newTabs = [...state.tabs, newTab];
    state = state.copyWith(tabs: newTabs, activeTabIndex: newTabs.length - 1);
  }

  void showStartPageAt(int index) {
    final newTabs = [...state.tabs];
    newTabs[index] = newTabs[index].copyWith(
      zoomLevel: _navigationZoom(newTabs[index], ''),
      showStartPage: true,
      url: '',
      title: '',
      isLoading: false,
      progress: 0,
    );
    state = state.copyWith(tabs: newTabs);
  }

  void hideStartPage(int index) {
    final newTabs = [...state.tabs];
    newTabs[index] = newTabs[index].copyWith(showStartPage: false);
    state = state.copyWith(tabs: newTabs);
  }

  void closeTab(int index) {
    if (state.tabs.length <= 1) {
      state = BrowserState(tabs: [_newTab('', true)]);
      return;
    }
    final activeId = state.activeTab.id;
    final newTabs = [...state.tabs]..removeAt(index);
    var newIndex = state.activeTabIndex;
    if (index <= newIndex) {
      newIndex = (newIndex - 1).clamp(0, newTabs.length - 1);
    }
    if (newTabs[newIndex].id != activeId) {
      newTabs[newIndex] = newTabs[newIndex].copyWith(
        lastViewedAt: DateTime.now(),
      );
    }
    state = state.copyWith(tabs: newTabs, activeTabIndex: newIndex);
  }

  void switchTab(int index) {
    if (index >= 0 && index < state.tabs.length) {
      final newTabs = [...state.tabs];
      newTabs[index] = newTabs[index].copyWith(lastViewedAt: DateTime.now());
      state = state.copyWith(tabs: newTabs, activeTabIndex: index);
    }
  }

  void updateZoom(int index, double zoom) {
    if (!zoom.isFinite) return;
    final clamped = zoom.clamp(AppConstants.minZoom, AppConstants.maxZoom);
    final tab = state.tabs[index];
    if (tab.zoomLevel == clamped) return;
    final newTabs = [...state.tabs];
    newTabs[index] = tab.copyWith(zoomLevel: clamped);
    state = state.copyWith(tabs: newTabs);
    if (index != state.activeTabIndex || tab.showStartPage) return;
    final host = siteZoomHost(tab.url);
    if (host != null &&
        ref.read(settingsProvider).siteZoomLevels.containsKey(host)) {
      ref.read(settingsProvider.notifier).setSiteZoom(host, clamped).ignore();
    }
  }

  double _navigationZoom(TabModel tab, String url) {
    final settings = ref.read(settingsProvider);
    final levels = settings.siteZoomLevels;
    if (levels.isEmpty) return tab.zoomLevel;
    final saved = levels[siteZoomHost(url)];
    if (saved != null) return saved;
    // Keep the existing tab zoom unless leaving a site with its own preference.
    return levels.containsKey(siteZoomHost(tab.url))
        ? settings.defaultZoom
        : tab.zoomLevel;
  }

  void updateUrl(int index, String url) {
    if (url == 'about:blank') return;
    final newTabs = [...state.tabs];
    final tab = newTabs[index];
    newTabs[index] = tab.copyWith(
      url: url,
      zoomLevel: _navigationZoom(tab, url),
    );
    state = state.copyWith(tabs: newTabs);
  }

  void updateTitle(int index, String title) {
    final newTabs = [...state.tabs];
    newTabs[index] = newTabs[index].copyWith(title: title);
    state = state.copyWith(tabs: newTabs);
  }

  void updateFavicon(int index, dynamic favicon) {
    final newTabs = [...state.tabs];
    newTabs[index] = newTabs[index].copyWith(favicon: favicon);
    state = state.copyWith(tabs: newTabs);
  }

  void setLoading(int index, bool loading) {
    if (index < 0 || index >= state.tabs.length) return;
    final newTabs = [...state.tabs];
    newTabs[index] = newTabs[index].copyWith(
      isLoading: loading,
      progress: loading ? 0 : null,
    );
    state = state.copyWith(tabs: newTabs);
  }

  void setProgress(int index, double progress) {
    if (index < 0 || index >= state.tabs.length) return;
    final newTabs = [...state.tabs];
    newTabs[index] = newTabs[index].copyWith(progress: progress);
    state = state.copyWith(tabs: newTabs);
  }
}
