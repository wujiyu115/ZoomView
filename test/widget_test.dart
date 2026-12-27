import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/app.dart';
import 'package:zoomview/core/widgets/ios_toggle.dart';
import 'package:zoomview/features/browser/providers/browser_provider.dart';
import 'package:zoomview/features/browser/widgets/zoom_slider.dart';
import 'package:zoomview/features/history/providers/history_provider.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';
import 'package:zoomview/features/settings/providers/settings_provider.dart';
import 'package:zoomview/features/settings/repositories/settings_repository.dart';

class _Settings extends Fake implements SettingsRepository {
  _Settings(this.model);
  final SettingsModel model;
  @override
  Future<SettingsModel> loadAll() async =>
      model.copyWith(sessionRestore: false);
  @override
  Future<void> set(String key, String value) async {}
}

class _History extends HistoryNotifier {
  @override
  Future<void> load() async {}
}

class _Platform extends InAppWebViewPlatform {
  late PlatformInAppWebViewWidgetCreationParams page;
  late _Find search;
  @override
  PlatformFindInteractionController createPlatformFindInteractionController(
    PlatformFindInteractionControllerCreationParams params,
  ) => search = _Find(params);

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) {
    page = params;
    return _View(params);
  }
}

class _Find extends PlatformFindInteractionController {
  _Find(super.params) : super.implementation();
  final calls = <String>[];
  @override
  Future<void> findAll({String? find}) async => calls.add(find!);
  @override
  Future<void> findNext({bool forward = true}) async =>
      calls.add(forward ? 'next' : 'previous');
  @override
  Future<void> clearMatches() async => calls.add('clear');
}

class _View extends PlatformInAppWebViewWidget {
  _View(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      throw UnimplementedError();
  @override
  void dispose() {}
}

class _Controller extends Fake implements InAppWebViewController {
  final factors = <double>[];
  String? loaded;
  WebUri? url;
  @override
  Future<void> loadUrl({
    required URLRequest urlRequest,
    Uri? iosAllowingReadAccessTo,
    WebUri? allowingReadAccessTo,
  }) async {
    loaded = urlRequest.url.toString();
  }

  @override
  Future<void> zoomBy({
    required double zoomFactor,
    bool? iosAnimated,
    bool animated = false,
  }) async => factors.add(zoomFactor);
  @override
  void addJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) {}
  @override
  Future<InAppWebViewSettings?> getSettings() async => InAppWebViewSettings();
  @override
  Future<void> setSettings({required InAppWebViewSettings settings}) async {}
  int reloads = 0;
  @override
  Future<void> reload() async => reloads++;
  @override
  Future<String?> getTitle() async => '';
  @override
  Future<WebUri?> getUrl() async => url;
  final evaluated = <String>[];
  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    evaluated.add(source);
    return null;
  }

  final scripts = <UserScript>[];
  final removedGroups = <String>[];
  @override
  Future<void> removeAllUserScripts() async => scripts.clear();
  @override
  Future<void> removeUserScriptsByGroupName({required String groupName}) async {
    removedGroups.add(groupName);
    scripts.removeWhere((script) => script.groupName == groupName);
  }

  @override
  Future<void> addUserScript({required UserScript userScript}) async =>
      scripts.add(userScript);
}

void main() {
  late _Platform platform;
  late _Controller web;
  late ProviderContainer container;
  final url = WebUri('https://example.com/page');

  Future<void> open(
    WidgetTester tester, {
    SettingsModel settings = const SettingsModel(),
    bool start = false,
  }) async {
    InAppWebViewPlatform.instance = platform = _Platform();
    web = _Controller();
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    container = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(_Settings(settings)),
        historyProvider.overrideWith(_History.new),
      ],
    );
    addTearDown(container.dispose);
    if (!start) container.read(browserProvider.notifier).hideStartPage(0);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ZoomViewApp(),
      ),
    );
    await tester.pumpAndSettle();
    platform.page.onWebViewCreated!(web);
    await tester.pump();
    if (!start) platform.page.onLoadStart!(web, url);
    await tester.pump();
  }

  testWidgets(
    'ZoomViewApp renders on a narrow screen and opens the configured home page',
    (tester) async {
      await open(
        tester,
        start: true,
        settings: const SettingsModel(
          homeUrl: 'https://home.test/',
          defaultZoom: 1.3,
        ),
      );
      expect(find.byType(ZoomViewApp), findsOneWidget);
      expect(find.text('130%'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.home_outlined));
      await tester.pump();
      expect(web.loaded, 'https://home.test/');
      expect(container.read(browserProvider).activeTab.showStartPage, isFalse);
    },
  );

  testWidgets('More menu remembers the current site zoom and can forget it', (
    tester,
  ) async {
    await open(tester);
    platform.page.onLoadStop!(web, url);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    tester.widget<ZoomSlider>(find.byType(ZoomSlider)).onChanged(1.5);
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    expect(find.text('Remember zoom for this site'), findsOneWidget);
    await tester.tap(find.byType(IosToggle));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).siteZoomLevels['example.com'], 1.5);
    await tester.tap(find.byType(IosToggle));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).siteZoomLevels, isEmpty);
  });

  testWidgets(
    'native viewport fit stays at 100%, then manual and pinch zoom use the same baseline',
    (tester) async {
      await open(tester);
      platform.page.onLoadStop!(web, url);
      await tester.pump();
      platform.page.onZoomScaleChanged!(web, 1.0, .25);
      await tester.pump(const Duration(milliseconds: 550));
      expect(web.factors, isEmpty);
      tester.widget<ZoomSlider>(find.byType(ZoomSlider)).onChanged(1.5);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(web.factors, [1.5]);
      platform.page.onZoomScaleChanged!(web, .25, .375);
      platform.page.onZoomScaleChanged!(web, .375, .5);
      await tester.pump();
      expect(find.text('200%'), findsOneWidget);
      await tester.tap(find.text('200%'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(web.factors.last, .5);
    },
  );

  testWidgets(
    'slider during load replaces pending site zoom and stale loads never apply twice',
    (tester) async {
      await open(
        tester,
        settings: const SettingsModel(siteZoomLevels: {'example.com': 1.4}),
      );
      expect(container.read(browserProvider).activeTab.zoomLevel, 1.4);
      platform.page.onLoadStop!(web, url);
      await tester.pump();
      platform.page.onLoadStart!(web, url);
      platform.page.onLoadStop!(web, url);
      await tester.pump();
      tester.widget<ZoomSlider>(find.byType(ZoomSlider)).onChanged(1.8);
      expect(web.factors, isEmpty);
      await tester.pump(const Duration(milliseconds: 550));
      expect(web.factors, [1.8]);
      platform.page.onZoomScaleChanged!(web, .75, 1.35);
      platform.page.onZoomScaleChanged!(web, 1.35, 1.5);
      expect(
        container.read(settingsProvider).siteZoomLevels['example.com'],
        2.0,
      );
    },
  );

  testWidgets(
    'theme changes replace only the theme script and keep anti-detection',
    (tester) async {
      await open(tester);
      platform.page.onLoadStop!(web, url);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await container
          .read(settingsProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(web.removedGroups, ['zoomview.theme']);
      expect(web.scripts, hasLength(1));
      expect(web.scripts.single.source, contains('dark'));
      expect(web.scripts.single.source, isNot(contains('webdriver')));
    },
  );

  testWidgets(
    'a cancelled download navigation keeps the current page url and stops loading',
    (tester) async {
      await open(tester);
      platform.page.onLoadStop!(web, url);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      final file = WebUri('https://example.com/files/thing.zip');
      platform.page.onLoadStart!(web, file);
      await tester.pump();
      web.url = url; // getUrl() still reports the visible page
      final action = await platform.page.onNavigationResponse!(
        web,
        NavigationResponse(
          isForMainFrame: true,
          canShowMIMEType: false,
          response: URLResponse(
            url: file,
            expectedContentLength: 0,
            mimeType: 'application/zip',
            headers: {'Content-Disposition': 'attachment; filename=thing.zip'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(action, NavigationResponseAction.CANCEL);
      expect(web.loaded, isNull);
      expect(find.text('thing.zip'), findsOneWidget);
      final tab = container.read(browserProvider).activeTab;
      expect(tab.url, url.toString());
      expect(tab.isLoading, isFalse);
      expect(tab.showStartPage, isFalse);
      tester.widget<ZoomSlider>(find.byType(ZoomSlider)).onChanged(1.5);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(web.factors, [1.5]);
    },
  );

  testWidgets(
    'theme switch re-syncs matchMedia listeners on the live page without reloading',
    (tester) async {
      await open(tester);
      platform.page.onLoadStop!(web, url);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      web.evaluated.clear();
      await container
          .read(settingsProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      final script = web.scripts.single.source;
      expect(script, contains('addListener'));
      expect(script, contains('addEventListener'));
      expect(script, contains('removeListener'));
      expect(script, contains('removeEventListener'));
      expect(script, contains('__zoomviewSyncColorScheme'));
      expect(script, contains("scheme = 'dark'"));
      expect(script, isNot(contains('webdriver')));
      expect(web.reloads, 0);
      expect(web.removedGroups, ['zoomview.theme']);
      expect(
        web.evaluated.where((s) => s.contains('__zoomviewSyncColorScheme')),
        isNotEmpty,
      );
    },
  );

  testWidgets('system theme follows OS brightness without reloading', (
    tester,
  ) async {
    await open(tester);
    platform.page.onLoadStop!(web, url);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(web.reloads, 0);
    expect(web.removedGroups, ['zoomview.theme']);
    expect(web.scripts.single.source, contains('dark'));
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(web.reloads, 0);
    expect(web.removedGroups, ['zoomview.theme', 'zoomview.theme']);
    expect(web.scripts.single.source, contains('light'));
    expect(web.scripts.single.source, isNot(contains('webdriver')));
  });

  testWidgets(
    'find in page searches, navigates and clears matches on dismissal',
    (tester) async {
      await open(tester);
      platform.page.onLoadStop!(web, url);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'term');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.tap(find.byIcon(Icons.arrow_downward));
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.tapAt(const Offset(5, 30));
      await tester.pumpAndSettle();
      expect(platform.search.calls, ['term', 'next', 'previous', 'clear']);
    },
  );
}
