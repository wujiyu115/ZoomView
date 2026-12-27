import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zoomview/core/database/database_helper.dart';
import 'package:zoomview/core/logger/app_logger.dart';
import '../models/settings_model.dart';
import '../repositories/settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(DatabaseHelper.instance);
});

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsModel>(
  SettingsNotifier.new,
);

class SettingsNotifier extends Notifier<SettingsModel> {
  @override
  SettingsModel build() {
    return const SettingsModel();
  }

  SettingsRepository get _repo => ref.read(settingsRepositoryProvider);

  Future<void> _siteZoomWrite = Future.value();

  Future<void> load() async {
    final loaded = await _repo.loadAll();
    if (!ref.mounted) return;
    state = loaded;
    AppLogger.instance.enabled = state.devLogEnabled;
  }

  Future<void> setUaMode(UaMode mode) async {
    await _repo.set('ua_mode', mode == UaMode.mobile ? 'mobile' : 'desktop');
    if (ref.mounted) state = state.copyWith(uaMode: mode);
  }

  Future<void> setSearchEngine(String engine) async {
    await _repo.set('search_engine', engine);
    if (ref.mounted) state = state.copyWith(searchEngine: engine);
  }

  Future<void> setHomeUrl(String url) async {
    await _repo.set('home_url', url);
    if (ref.mounted) state = state.copyWith(homeUrl: url);
  }

  Future<void> setViewportWidth(int width) async {
    await _repo.set('viewport_width', width.toString());
    if (ref.mounted) state = state.copyWith(viewportWidth: width);
  }

  Future<void> setDefaultZoom(double zoom) async {
    await _repo.set('default_zoom', zoom.toString());
    if (ref.mounted) state = state.copyWith(defaultZoom: zoom);
  }

  Future<void> setMinZoom(double zoom) async {
    await _repo.set('min_zoom', zoom.toString());
    if (ref.mounted) state = state.copyWith(minZoom: zoom);
  }

  Future<void> setMaxZoom(double zoom) async {
    await _repo.set('max_zoom', zoom.toString());
    if (ref.mounted) state = state.copyWith(maxZoom: zoom);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _repo.set('theme_mode', mode.name);
    if (ref.mounted) state = state.copyWith(themeMode: mode);
  }

  Future<void> setDevLogEnabled(bool enabled) async {
    await _repo.set('dev_log_enabled', enabled.toString());
    AppLogger.instance.enabled = enabled;
    if (ref.mounted) state = state.copyWith(devLogEnabled: enabled);
  }

  Future<void> setSessionRestore(bool enabled) async {
    await _repo.set('session_restore', enabled.toString());
    if (ref.mounted) state = state.copyWith(sessionRestore: enabled);
  }

  Future<void> setShowRecentVisits(bool enabled) async {
    await _repo.set('show_recent_visits', enabled.toString());
    if (ref.mounted) state = state.copyWith(showRecentVisits: enabled);
  }

  Future<void> setShowZoomBar(bool enabled) async {
    await _repo.set('show_zoom_bar', enabled.toString());
    if (ref.mounted) state = state.copyWith(showZoomBar: enabled);
  }

  Future<void> setSiteZoom(String host, double? zoom) {
    final key = host.trim().toLowerCase();
    if (key.isEmpty) return Future.value();
    final levels = Map<String, double>.from(state.siteZoomLevels);
    if (zoom == null) {
      if (levels.remove(key) == null) return Future.value();
    } else {
      if (!zoom.isFinite) return Future.value();
      levels[key] = SettingsModel.clampZoom(zoom, state.minZoom, state.maxZoom);
    }
    state = state.copyWith(siteZoomLevels: levels);
    final repo = _repo;
    final write = _siteZoomWrite.then(
      (_) => repo.set(SettingsModel.siteZoomLevelsKey, jsonEncode(levels)),
    );
    _siteZoomWrite = write.catchError((_) {});
    return write;
  }
}
