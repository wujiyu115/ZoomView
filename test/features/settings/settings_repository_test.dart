import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zoomview/core/database/database_helper.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';
import 'package:zoomview/features/settings/repositories/settings_repository.dart';

void main() {
  late DatabaseHelper dbHelper;
  late SettingsRepository repo;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dbHelper = DatabaseHelper.forTesting();
    repo = SettingsRepository(dbHelper);
  });

  tearDown(() async {
    await dbHelper.close();
  });

  test('loadAll returns defaults when DB is empty', () async {
    final settings = await repo.loadAll();
    expect(settings.uaMode, UaMode.desktop);
    expect(settings.searchEngine, 'Google');
    expect(settings.homeUrl, isEmpty);
    expect(settings.viewportWidth, 1920);
    expect(settings.defaultZoom, 1.0);
    expect(settings.minZoom, 0.5);
    expect(settings.showRecentVisits, isTrue);
    expect(settings.themeMode, ThemeMode.system);
    expect(settings.sessionRestore, true);
  });

  test('save and load round-trips correctly', () async {
    await repo.set('ua_mode', 'mobile');
    await repo.set('search_engine', 'Bing');
    final settings = await repo.loadAll();
    expect(settings.uaMode, UaMode.mobile);
    expect(settings.searchEngine, 'Bing');
  });

  test('set overwrites existing key', () async {
    await repo.set('home_url', 'https://example.com');
    await repo.set('home_url', 'https://changed.com');
    final settings = await repo.loadAll();
    expect(settings.homeUrl, 'https://changed.com');
  });

  test('recent visits preference survives settings updates', () async {
    await repo.set('show_recent_visits', 'false');
    final settings = await repo.loadAll();
    expect(settings.copyWith(themeMode: ThemeMode.light).showRecentVisits, isFalse);
  });

  test('session_restore false round-trips', () async {
    await repo.set('session_restore', 'false');
    final settings = await repo.loadAll();
    expect(settings.sessionRestore, false);
  });

  test('legacy dark_mode values migrate on load', () async {
    await repo.set('dark_mode', 'true');
    expect((await repo.loadAll()).themeMode, ThemeMode.dark);
    await repo.set('dark_mode', 'false');
    expect((await repo.loadAll()).themeMode, ThemeMode.light);
  });

  test('theme_mode round-trips and overrides legacy dark_mode', () async {
    await repo.set('dark_mode', 'true');
    await repo.set('theme_mode', 'light');
    expect((await repo.loadAll()).themeMode, ThemeMode.light);
  });

  test('site zoom levels round-trip via settings key-value storage', () async {
    await repo.set(
      SettingsModel.siteZoomLevelsKey,
      jsonEncode({'example.com': 1.5, 'b.org': 2.0}),
    );
    final settings = await repo.loadAll();
    expect(settings.siteZoomLevels, {'example.com': 1.5, 'b.org': 2.0});
  });

  test('corrupted site zoom data loads as empty map', () async {
    await repo.set(SettingsModel.siteZoomLevelsKey, '{broken');
    final settings = await repo.loadAll();
    expect(settings.siteZoomLevels, isEmpty);
  });
}
