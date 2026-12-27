import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/core/database/database_helper.dart';
import 'package:zoomview/core/theme.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';
import 'package:zoomview/features/settings/providers/settings_provider.dart';
import 'package:zoomview/features/settings/repositories/settings_repository.dart';
import 'package:zoomview/features/settings/widgets/settings_screen.dart';
import 'package:zoomview/l10n/app_localizations.dart';

class _MemorySettingsRepository extends SettingsRepository {
  final Map<String, String> values = {};

  _MemorySettingsRepository() : super(DatabaseHelper.forTesting());

  @override
  Future<SettingsModel> loadAll() async => SettingsModel.fromMap(values);

  @override
  Future<void> set(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  late _MemorySettingsRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = _MemorySettingsRepository();
    container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
    );
  });

  tearDown(() => container.dispose());

  Future<void> scrollTo(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
  }

  Widget app({TextScaler textScaler = TextScaler.noScaling}) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: const SettingsScreen(),
          ),
        ),
      ),
    );
  }

  testWidgets('appearance picker follows system by default and persists choice', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await scrollTo(tester, 'Follow System');
    expect(find.text('Follow System'), findsOneWidget);

    await tester.tap(find.text('Appearance').last);
    await tester.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsOneWidget);
    expect(
      find.widgetWithText(RadioListTile<ThemeMode>, 'Follow System'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(RadioListTile<ThemeMode>, 'Light Mode'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(RadioListTile<ThemeMode>, 'Dark Mode'),
      findsOneWidget,
    );

    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsNothing);
    expect(container.read(settingsProvider).themeMode, ThemeMode.dark);
    expect(repo.values['theme_mode'], 'dark');
    expect(find.text('Dark Mode'), findsOneWidget);

    await tester.tap(find.text('Appearance').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light Mode'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).themeMode, ThemeMode.light);
    expect(repo.values['theme_mode'], 'light');
    expect(find.text('Light Mode'), findsOneWidget);
  });

  testWidgets('default zoom dialog previews percent and saves', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Default Zoom'));
    await tester.pumpAndSettle();

    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.min, 0.5);
    expect(slider.max, 3.0);
    slider.onChanged!(1.5);
    await tester.pump();
    expect(find.text('150%'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).defaultZoom, 1.5);
    expect(repo.values['default_zoom'], '1.5');
    expect(find.text('150%'), findsOneWidget);
  });

  testWidgets('default zoom dialog cancel discards changes', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Default Zoom'));
    await tester.pumpAndSettle();
    tester.widget<Slider>(find.byType(Slider)).onChanged!(2.0);
    await tester.pump();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).defaultZoom, 1.0);
    expect(repo.values['default_zoom'], isNull);
  });

  testWidgets('home page accepts bare domains and normalizes them', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Home Page'));
    await tester.pumpAndSettle();
    expect(find.text('Leave blank to use the start page'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  Example.com/Path  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      container.read(settingsProvider).homeUrl,
      'https://example.com/Path',
    );
    expect(repo.values['home_url'], 'https://example.com/Path');
    expect(find.text('https://example.com/Path'), findsOneWidget);
  });

  testWidgets('blank home page resets to the built-in start page', (
    tester,
  ) async {
    await container
        .read(settingsProvider.notifier)
        .setHomeUrl('https://example.com');
    await tester.pumpWidget(app());
    await tester.tap(find.text('Home Page'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(container.read(settingsProvider).homeUrl, '');
    expect(repo.values['home_url'], '');
    expect(find.text('Start Page'), findsOneWidget);
  });

  testWidgets('invalid home page input is rejected with an error', (
    tester,
  ) async {
    await container
        .read(settingsProvider.notifier)
        .setHomeUrl('https://example.com');
    await tester.pumpWidget(app());

    for (final input in ['ftp://example.com', 'not a url', 'https://']) {
      await tester.tap(find.text('Home Page'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), input);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        find.text('Enter a valid HTTP or HTTPS address'),
        findsOneWidget,
        reason: input,
      );
      expect(find.byType(AlertDialog), findsOneWidget, reason: input);
      expect(
        container.read(settingsProvider).homeUrl,
        'https://example.com',
        reason: input,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('long home URL fits a narrow screen with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final longUrl = 'https://example.com/${'a' * 200}';
    await container.read(settingsProvider.notifier).setHomeUrl(longUrl);

    await tester.pumpWidget(app(textScaler: const TextScaler.linear(2.5)));
    expect(tester.takeException(), isNull);

    await scrollTo(tester, 'Home Page');
    await tester.tap(find.text('Home Page'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('default zoom dialog fits a narrow screen with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app(textScaler: const TextScaler.linear(2.5)));
    await scrollTo(tester, 'Default Zoom');
    await tester.tap(find.text('Default Zoom'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(Slider), findsOneWidget);
  });
}
