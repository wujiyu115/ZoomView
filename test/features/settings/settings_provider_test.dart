import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zoomview/core/database/database_helper.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';
import 'package:zoomview/features/settings/providers/settings_provider.dart';
import 'package:zoomview/features/settings/repositories/settings_repository.dart';

void main() {
  late DatabaseHelper dbHelper;
  late SettingsRepository repo;
  late ProviderContainer container;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    dbHelper = DatabaseHelper.forTesting();
    repo = SettingsRepository(dbHelper);
    container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
    );
  });

  tearDown(() async {
    container.dispose();
    await dbHelper.close();
  });

  SettingsNotifier notifier() => container.read(settingsProvider.notifier);
  SettingsModel settings() => container.read(settingsProvider);

  test('setThemeMode persists theme_mode and updates state', () async {
    await notifier().setThemeMode(ThemeMode.dark);
    expect(settings().themeMode, ThemeMode.dark);
    expect((await repo.loadAll()).themeMode, ThemeMode.dark);

    await notifier().setThemeMode(ThemeMode.system);
    expect(settings().themeMode, ThemeMode.system);
    expect((await repo.loadAll()).themeMode, ThemeMode.system);
  });

  test('load migrates legacy dark_mode setting', () async {
    await repo.set('dark_mode', 'false');
    await notifier().load();
    expect(settings().themeMode, ThemeMode.light);
  });

  test('setSiteZoom normalizes host and persists', () async {
    await notifier().setSiteZoom(' Example.COM ', 1.5);
    expect(settings().siteZoomLevels, {'example.com': 1.5});
    expect((await repo.loadAll()).siteZoomLevels, {'example.com': 1.5});
  });

  test('setSiteZoom null clears remembered zoom', () async {
    await notifier().setSiteZoom('example.com', 1.5);
    await notifier().setSiteZoom('example.com', null);
    expect(settings().siteZoomLevels, isEmpty);
    expect((await repo.loadAll()).siteZoomLevels, isEmpty);
  });

  test('setSiteZoom clamps to configured zoom range', () async {
    await notifier().setSiteZoom('big.com', 99);
    await notifier().setSiteZoom('small.com', 0.01);
    expect(settings().siteZoomLevels, {'big.com': 3.0, 'small.com': 0.5});
  });

  test('setSiteZoom ignores empty host and non-finite values', () async {
    await notifier().setSiteZoom('  ', 1.5);
    await notifier().setSiteZoom('example.com', double.nan);
    await notifier().setSiteZoom('example.com', double.infinity);
    expect(settings().siteZoomLevels, isEmpty);
    expect((await repo.loadAll()).siteZoomLevels, isEmpty);
  });

  test('same-frame updates keep all sites and persist final state', () async {
    final writes = [
      notifier().setSiteZoom('a.com', 1.5),
      notifier().setSiteZoom('b.com', 2.0),
      notifier().setSiteZoom('A.com', 2.5),
    ];
    await Future.wait(writes);
    const expected = {'a.com': 2.5, 'b.com': 2.0};
    expect(settings().siteZoomLevels, expected);
    expect((await repo.loadAll()).siteZoomLevels, expected);
  });

  test('load reads stored site zoom levels', () async {
    await notifier().setSiteZoom('example.com', 1.5);
    final fresh = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(fresh.dispose);
    await fresh.read(settingsProvider.notifier).load();
    expect(fresh.read(settingsProvider).siteZoomLevels, {'example.com': 1.5});
  });
}
