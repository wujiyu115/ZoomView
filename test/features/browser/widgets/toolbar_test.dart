import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/core/theme.dart';
import 'package:zoomview/features/browser/widgets/toolbar.dart';
import 'package:zoomview/l10n/app_localizations.dart';

List<ToolbarAction>? _hidden;

Widget _toolbar({bool downloading = false}) => MaterialApp(
  theme: AppTheme.light(),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: BrowserToolbar(
      onHome: () {},
      onBookmarks: () {},
      onRefresh: () {},
      onBack: () {},
      onForward: () {},
      onMore: (actions) => _hidden = actions,
      onSettings: () {},
      onTabs: () {},
      onDownloads: () {},
      tabCount: 2,
      isDownloading: downloading,
    ),
  ),
);

void main() {
  testWidgets('moves secondary actions into More on a 320pt screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_toolbar(downloading: true));
    expect(tester.takeException(), isNull);
    expect(find.byType(IconButton), findsNWidgets(6));
    await tester.tap(find.byIcon(Icons.more_horiz));
    expect(_hidden!.map((a) => a.label), [
      'Bookmarks',
      'Downloading...',
      'Settings',
    ]);
  });

  testWidgets(
    'shows all actions on a wide screen and keeps tap targets at least 44pt',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_toolbar());
      expect(tester.takeException(), isNull);
      expect(find.byType(IconButton), findsNWidgets(9));
      for (final element in find.byType(IconButton).evaluate()) {
        expect(
          tester.getSize(find.byWidget(element.widget)).width,
          greaterThanOrEqualTo(44),
        );
      }
      await tester.tap(find.byIcon(Icons.more_horiz));
      expect(_hidden, isEmpty);
    },
  );
}
