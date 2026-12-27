import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/core/theme.dart';
import 'package:zoomview/features/downloads/models/download_model.dart';
import 'package:zoomview/features/downloads/providers/download_provider.dart';
import 'package:zoomview/features/downloads/widgets/download_screen.dart';
import 'package:zoomview/l10n/app_localizations.dart';

class _FakeDownloadNotifier extends DownloadNotifier {
  _FakeDownloadNotifier(this._initial, {this.retryError});

  final List<DownloadModel> _initial;
  final Object? retryError;
  final retries = <String>[];
  final deleted = <int>[];
  Completer<void>? gate;

  @override
  List<DownloadModel> build() => _initial;

  @override
  Future<void> load() async {}

  @override
  Future<void> startDownload(String url, String fileName) async {
    retries.add('$url|$fileName');
    if (gate != null) await gate!.future;
    if (retryError != null) throw retryError!;
  }

  @override
  Future<void> deleteRecord(int id) async {
    deleted.add(id);
  }
}

DownloadModel download({
  required int id,
  required DownloadStatus status,
  String fileName = 'file.bin',
}) {
  return DownloadModel(
    id: id,
    url: 'https://example.com/$fileName',
    fileName: fileName,
    filePath: '/tmp/$fileName',
    totalBytes: 100,
    downloadedBytes: status == DownloadStatus.downloading ? 50 : 0,
    status: status,
    createdAt: DateTime(2020, 1, 1).add(Duration(seconds: id)),
  );
}

void main() {
  Future<_FakeDownloadNotifier> pumpScreen(
    WidgetTester tester,
    List<DownloadModel> records, {
    Object? retryError,
  }) async {
    final notifier = _FakeDownloadNotifier(records, retryError: retryError);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [downloadProvider.overrideWith(() => notifier)],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const DownloadScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return notifier;
  }

  testWidgets('only failed rows show the retry button', (tester) async {
    await pumpScreen(tester, [
      download(id: 1, status: DownloadStatus.failed, fileName: 'failed.bin'),
      download(id: 2, status: DownloadStatus.downloading, fileName: 'active.bin'),
      download(id: 3, status: DownloadStatus.completed, fileName: 'done.bin'),
      download(id: 4, status: DownloadStatus.paused, fileName: 'paused.bin'),
    ]);

    expect(find.byIcon(Icons.refresh), findsOneWidget);
    // The retry button sits on the failed row, which has no share button.
    final failedRow = find.ancestor(
      of: find.text('failed.bin'),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: failedRow.first, matching: find.byIcon(Icons.refresh)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: failedRow.first,
        matching: find.byIcon(Icons.share_outlined),
      ),
      findsNothing,
    );
  });

  testWidgets('retry starts a new download with the failed url and file name', (
    tester,
  ) async {
    final notifier = await pumpScreen(tester, [
      download(id: 1, status: DownloadStatus.failed, fileName: 'failed.bin'),
    ]);

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    expect(notifier.retries, [
      'https://example.com/failed.bin|failed.bin',
    ]);
    // The old failed record is kept; starting a new task adds another one.
    expect(find.text('failed.bin'), findsOneWidget);
    expect(notifier.deleted, isEmpty);
  });

  testWidgets('retry is disabled while the request is in flight', (
    tester,
  ) async {
    final notifier = await pumpScreen(tester, [
      download(id: 1, status: DownloadStatus.failed, fileName: 'failed.bin'),
    ]);
    notifier.gate = Completer<void>();

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pump();

    final button = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.refresh),
        matching: find.byType(IconButton),
      ),
    );
    expect(button.onPressed, isNull);

    await tester.tap(find.byIcon(Icons.refresh), warnIfMissed: false);
    await tester.pump();
    expect(notifier.retries, hasLength(1));

    notifier.gate!.complete();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.refresh),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('retry failure shows a snack bar and re-enables the button', (
    tester,
  ) async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    await pumpScreen(
      tester,
      [download(id: 1, status: DownloadStatus.failed, fileName: 'failed.bin')],
      retryError: Exception('boom'),
    );

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    expect(find.text(l.downloadRetryFailed), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.refresh),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('delete still removes the failed record', (tester) async {
    final notifier = await pumpScreen(tester, [
      download(id: 7, status: DownloadStatus.failed, fileName: 'failed.bin'),
    ]);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();

    expect(notifier.deleted, [7]);
  });
}
