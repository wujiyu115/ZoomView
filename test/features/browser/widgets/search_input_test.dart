import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/core/theme.dart';
import 'package:zoomview/core/url_resolver.dart';
import 'package:zoomview/core/widgets/search_bar_widget.dart';
import 'package:zoomview/features/browser/widgets/start_page.dart';
import 'package:zoomview/features/browser/widgets/url_bar.dart';
import 'package:zoomview/features/history/providers/history_provider.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';
import 'package:zoomview/features/settings/providers/settings_provider.dart';
import 'package:zoomview/l10n/app_localizations.dart';

class _FixedSettingsNotifier extends SettingsNotifier {
  _FixedSettingsNotifier(this.engine);

  final String engine;

  @override
  SettingsModel build() => SettingsModel(searchEngine: engine);
}

class _NoHistoryNotifier extends HistoryNotifier {
  @override
  Future<void> load() async {}
}

Widget _app({required Widget home, String searchEngine = 'Google'}) {
  return ProviderScope(
    overrides: [
      settingsProvider.overrideWith(() => _FixedSettingsNotifier(searchEngine)),
      historyProvider.overrideWith(_NoHistoryNotifier.new),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );
}

Widget _largeText(Widget child) {
  return Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(2.0)),
      child: child,
    ),
  );
}

void main() {
  group('resolveUrlInput', () {
    test('returns null for blank input', () {
      expect(resolveUrlInput('', 'Google'), isNull);
      expect(resolveUrlInput('   ', 'Google'), isNull);
    });

    test('keeps explicit schemes', () {
      expect(resolveUrlInput('http://example.com', 'Google'),
          'http://example.com');
      expect(resolveUrlInput('https://example.com/a?b=1', 'Bing'),
          'https://example.com/a?b=1');
    });

    test('adds https for host-like input', () {
      expect(resolveUrlInput('example.com', 'Google'), 'https://example.com');
      expect(resolveUrlInput('example.com:8080', 'Google'),
          'https://example.com:8080');
    });

    test('adds http for local hosts', () {
      expect(resolveUrlInput('localhost:3000', 'Google'), 'http://localhost:3000');
      expect(resolveUrlInput('192.168.1.5', 'Google'), 'http://192.168.1.5');
    });

    test('searches with the selected engine', () {
      expect(resolveUrlInput('flutter widgets', 'Google'),
          'https://www.google.com/search?q=flutter%20widgets');
      expect(resolveUrlInput('flutter widgets', 'Bing'),
          'https://www.bing.com/search?q=flutter%20widgets');
      expect(resolveUrlInput('flutter widgets', 'DuckDuckGo'),
          'https://duckduckgo.com/?q=flutter%20widgets');
    });

    test('falls back to Google for an unknown engine', () {
      expect(resolveUrlInput('flutter', 'Startpage'),
          'https://www.google.com/search?q=flutter');
    });
  });

  group('UrlBar', () {
    testWidgets('searches with the engine from settings', (tester) async {
      String? submitted;
      await tester.pumpWidget(_app(
        searchEngine: 'Bing',
        home: Scaffold(
          body: UrlBar(
            url: '',
            progress: 0,
            isLoading: false,
            onSubmitted: (url) => submitted = url,
          ),
        ),
      ));

      await tester.enterText(find.byType(TextField), 'flutter riverpod');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pump();

      expect(submitted, 'https://www.bing.com/search?q=flutter%20riverpod');
    });

    testWidgets('ignores blank input', (tester) async {
      String? submitted;
      await tester.pumpWidget(_app(
        home: Scaffold(
          body: UrlBar(
            url: '',
            progress: 0,
            isLoading: false,
            onSubmitted: (url) => submitted = url,
          ),
        ),
      ));

      await tester.enterText(find.byType(TextField), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pump();

      expect(submitted, isNull);
    });

    testWidgets('only shows a lock for https pages', (tester) async {
      Widget bar(String url) => _app(
            home: Scaffold(
              body: UrlBar(
                url: url,
                progress: 0,
                isLoading: false,
                onSubmitted: (_) {},
              ),
            ),
          );

      await tester.pumpWidget(bar('http://example.com'));
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.byIcon(Icons.lock_open_outlined), findsOneWidget);

      await tester.pumpWidget(bar('https://example.com'));
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);

      await tester.pumpWidget(bar(''));
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.byIcon(Icons.search), findsOneWidget);
    });
  });

  group('StartPage search entry', () {
    testWidgets('focuses the address bar when it is on screen', (tester) async {
      await tester.pumpWidget(_app(
        home: Scaffold(
          body: Column(
            children: [
              UrlBar(
                url: '',
                progress: 0,
                isLoading: false,
                onSubmitted: (_) {},
              ),
              Expanded(child: StartPage(onUrlSelected: (_) {})),
            ],
          ),
        ),
      ));
      await tester.pump();

      await tester.tap(find.byType(SearchBarWidget));
      await tester.pump();

      expect(find.byType(AlertDialog), findsNothing);
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.focusNode.hasFocus, isTrue);
    });

    testWidgets('falls back to the search dialog when the address bar is hidden',
        (tester) async {
      await tester.pumpWidget(const SizedBox());
      String? selected;
      await tester.pumpWidget(_app(
        searchEngine: 'DuckDuckGo',
        home: Scaffold(
          body: StartPage(onUrlSelected: (url) => selected = url),
        ),
      ));
      await tester.pump();

      await tester.tap(find.byType(SearchBarWidget));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'flutter');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();

      expect(selected, 'https://duckduckgo.com/?q=flutter');
    });
  });

  group('small screen and large text', () {
    setUp(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(320, 640);
      view.devicePixelRatio = 1.0;
    });

    tearDown(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });

    testWidgets('start page quick access fits a 320pt screen', (tester) async {
      await tester.pumpWidget(_app(
        home: Scaffold(
          body: _largeText(StartPage(onUrlSelected: (_) {})),
        ),
      ));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Google'), findsOneWidget);
      expect(find.text('Reddit'), findsOneWidget);
    });

    testWidgets('search bars fit a long hint', (tester) async {
      await tester.pumpWidget(_app(
        home: Scaffold(
          body: _largeText(
            const Column(
              children: [
                SizedBox(
                  width: 280,
                  child: SearchBarWidget(
                    hint: 'Search or enter a very long URL hint text',
                    pill: true,
                  ),
                ),
                SizedBox(
                  width: 280,
                  child: SearchBarWidget(
                    hint: 'Search or enter a very long URL hint text',
                  ),
                ),
              ],
            ),
          ),
        ),
      ));

      expect(tester.takeException(), isNull);
      final pillHint = tester.widget<Text>(
        find.text('Search or enter a very long URL hint text').first,
      );
      expect(pillHint.maxLines, 1);
      expect(pillHint.overflow, TextOverflow.ellipsis);
    });
  });
}
