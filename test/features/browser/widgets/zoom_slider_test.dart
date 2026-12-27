import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/core/theme.dart';
import 'package:zoomview/features/browser/widgets/zoom_slider.dart';
import 'package:zoomview/l10n/app_localizations.dart';

Widget _slider(
  double zoom,
  ValueChanged<double> onChanged, {
  double min = 1.0,
  TextScaler textScaler = TextScaler.noScaling,
}) => MaterialApp(
  theme: AppTheme.light(),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: Scaffold(
        body: ZoomSlider(
          zoomLevel: zoom,
          minZoom: min,
          maxZoom: 3.0,
          onChanged: onChanged,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('displays current zoom percentage', (tester) async {
    await tester.pumpWidget(_slider(1.5, (_) {}));
    expect(find.text('150%'), findsOneWidget);
  });

  testWidgets('percentage resets to 100% when allowed', (tester) async {
    var zoom = 2.0;
    await tester.pumpWidget(_slider(zoom, (v) => zoom = v));
    await tester.tap(find.text('200%'));
    expect(zoom, 1.0);
  });

  testWidgets('controls fit a 320pt screen at large text sizes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _slider(3.0, (_) {}, textScaler: const TextScaler.linear(2.5)),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('300%'), findsOneWidget);
  });

  testWidgets('zoom out button decreases value', (tester) async {
    double zoom = 1.5;
    await tester.pumpWidget(_slider(zoom, (v) => zoom = v));
    await tester.tap(find.byIcon(Icons.zoom_out));
    expect(zoom, 1.4);
  });

  testWidgets('zoom in button increases value', (tester) async {
    double zoom = 1.5;
    await tester.pumpWidget(_slider(zoom, (v) => zoom = v));
    await tester.tap(find.byIcon(Icons.zoom_in));
    expect(zoom, 1.6);
  });

  testWidgets('zoom out clamps at min', (tester) async {
    double zoom = 1.0;
    await tester.pumpWidget(_slider(zoom, (v) => zoom = v));
    await tester.tap(find.byIcon(Icons.zoom_out));
    expect(zoom, 1.0);
  });
}
