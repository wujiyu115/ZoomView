import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/core/theme.dart';
import 'package:zoomview/features/browser/models/tab_model.dart';
import 'package:zoomview/features/browser/providers/browser_provider.dart';
import 'package:zoomview/features/browser/widgets/tab_manager.dart';
import 'package:zoomview/l10n/app_localizations.dart';

TabModel _tab(String name, {required Duration age}) => TabModel(
      url: 'https://${name.toLowerCase()}.com',
      title: name,
      lastViewedAt: DateTime.now().subtract(age),
    );

Future<ProviderContainer> _openTabManager(
  WidgetTester tester,
  List<TabModel> tabs, {
  int activeIndex = 0,
  Size size = const Size(400, 800),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const TabManager()),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  final container =
      ProviderScope.containerOf(tester.element(find.text('open')));
  container.read(browserProvider.notifier).restoreTabs(tabs, activeIndex);
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return container;
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(TabManager)))!;

Future<void> _tapHeader(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text(title, skipOffstage: false));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('folds tabs older than 14 days by default and expands on tap',
      (tester) async {
    await _openTabManager(tester, [
      _tab('Active', age: Duration.zero),
      _tab('Old', age: const Duration(days: 15)),
      _tab('Recent', age: const Duration(days: 2)),
    ]);
    final l = _l10n(tester);

    expect(find.text(l.inactiveTabs(1)), findsOneWidget);
    expect(find.text(l.inactiveTabsHint), findsOneWidget);
    expect(find.text('Old'), findsNothing);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);
    expect(find.text('3 tabs'), findsNothing);

    await tester.tap(find.text(l.inactiveTabs(1)));
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsOneWidget);

    await tester.tap(find.text(l.inactiveTabs(1)));
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsNothing);
  });

  testWidgets('tapping a recent tab activates its original index', (
    tester,
  ) async {
    final container = await _openTabManager(tester, [
      _tab('Active', age: Duration.zero),
      _tab('Old', age: const Duration(days: 15)),
      _tab('Recent', age: const Duration(days: 1)),
    ]);

    await tester.tap(find.text('Recent'));
    await tester.pumpAndSettle();
    expect(container.read(browserProvider).activeTabIndex, 2);
  });

  testWidgets('expanded inactive tabs activate and close by original index', (
    tester,
  ) async {
    final container = await _openTabManager(tester, [
      _tab('Active', age: Duration.zero),
      _tab('OldA', age: const Duration(days: 15)),
      _tab('Recent', age: const Duration(days: 1)),
      _tab('OldB', age: const Duration(days: 20)),
    ]);
    var l = _l10n(tester);
    expect(find.text(l.inactiveTabs(2)), findsOneWidget);

    await tester.ensureVisible(find.text(l.inactiveTabs(2)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.inactiveTabs(2)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('OldA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OldA'));
    await tester.pumpAndSettle();
    expect(container.read(browserProvider).activeTabIndex, 1);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    l = _l10n(tester);
    expect(find.text(l.inactiveTabs(1)), findsOneWidget);
    await tester.ensureVisible(find.text(l.inactiveTabs(1)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.inactiveTabs(1)));
    await tester.pumpAndSettle();
    expect(find.text('OldB'), findsOneWidget);

    await tester.ensureVisible(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    final state = container.read(browserProvider);
    expect(state.tabs.length, 3);
    expect(state.tabs.any((tab) => tab.title == 'OldB'), isFalse);
  });

  testWidgets('fits 320pt width with large text and landscape', (tester) async {
    final tabs = [
      _tab('Active', age: Duration.zero),
      _tab('Inactive', age: const Duration(days: 30)),
      _tab('Recent', age: const Duration(days: 1)),
    ];

    await _openTabManager(
      tester,
      tabs,
      size: const Size(320, 568),
      textScale: 2.0,
    );
    await _tapHeader(tester, _l10n(tester).inactiveTabs(1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await _openTabManager(
      tester,
      tabs,
      size: const Size(800, 400),
      textScale: 1.0,
    );
    await _tapHeader(tester, _l10n(tester).inactiveTabs(1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab controls are 44pt buttons with screen reader labels',
      (tester) async {
    final handle = tester.ensureSemantics();
    await _openTabManager(tester, [
      _tab('Active', age: Duration.zero),
      _tab('Old', age: const Duration(days: 15)),
    ]);
    final l = _l10n(tester);
    final context = tester.element(find.byType(TabManager));

    final closeTooltip =
        MaterialLocalizations.of(context).closeButtonTooltip;
    final close = find.bySemanticsLabel(closeTooltip);
    expect(close, findsOneWidget);
    expect(tester.getSize(close).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(close).height, greaterThanOrEqualTo(44));
    expect(
      tester.getSemantics(close).getSemanticsData().flagsCollection.isButton,
      isTrue,
    );

    final done = find.bySemanticsLabel(l.done);
    expect(tester.getSize(done).height, greaterThanOrEqualTo(44));

    final toggle =
        find.bySemanticsLabel(RegExp(RegExp.escape(l.inactiveTabsHint)));
    expect(toggle, findsOneWidget);
    expect(
      tester.getSemantics(toggle).getSemanticsData().flagsCollection.isButton,
      isTrue,
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsOneWidget);
    handle.dispose();
  });
}
