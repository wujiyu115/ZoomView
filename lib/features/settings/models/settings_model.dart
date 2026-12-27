import 'dart:convert';

import 'package:flutter/material.dart';

enum UaMode { desktop, mobile }

class SettingsModel {
  static const String siteZoomLevelsKey = 'site_zoom_levels';

  final UaMode uaMode;
  final String searchEngine;
  final String homeUrl;
  final int viewportWidth;
  final double defaultZoom;
  final double minZoom;
  final double maxZoom;
  final ThemeMode themeMode;
  final bool devLogEnabled;
  final bool sessionRestore;
  final bool showZoomBar;
  final bool showRecentVisits;
  final Map<String, double> siteZoomLevels;

  const SettingsModel({
    this.uaMode = UaMode.desktop,
    this.searchEngine = 'Google',
    this.homeUrl = '',
    this.viewportWidth = 1920,
    this.defaultZoom = 1.0,
    this.minZoom = 0.5,
    this.maxZoom = 3.0,
    this.themeMode = ThemeMode.system,
    this.devLogEnabled = false,
    this.sessionRestore = true,
    this.showZoomBar = true,
    this.showRecentVisits = true,
    this.siteZoomLevels = const {},
  });

  SettingsModel copyWith({
    UaMode? uaMode,
    String? searchEngine,
    String? homeUrl,
    int? viewportWidth,
    double? defaultZoom,
    double? minZoom,
    double? maxZoom,
    ThemeMode? themeMode,
    bool? devLogEnabled,
    bool? sessionRestore,
    bool? showZoomBar,
    bool? showRecentVisits,
    Map<String, double>? siteZoomLevels,
  }) {
    return SettingsModel(
      uaMode: uaMode ?? this.uaMode,
      searchEngine: searchEngine ?? this.searchEngine,
      homeUrl: homeUrl ?? this.homeUrl,
      viewportWidth: viewportWidth ?? this.viewportWidth,
      defaultZoom: defaultZoom ?? this.defaultZoom,
      minZoom: minZoom ?? this.minZoom,
      maxZoom: maxZoom ?? this.maxZoom,
      themeMode: themeMode ?? this.themeMode,
      devLogEnabled: devLogEnabled ?? this.devLogEnabled,
      sessionRestore: sessionRestore ?? this.sessionRestore,
      showZoomBar: showZoomBar ?? this.showZoomBar,
      showRecentVisits: showRecentVisits ?? this.showRecentVisits,
      siteZoomLevels: siteZoomLevels ?? this.siteZoomLevels,
    );
  }

  static double clampZoom(double zoom, double minZoom, double maxZoom) {
    if (minZoom > maxZoom) return zoom;
    return zoom.clamp(minZoom, maxZoom).toDouble();
  }

  static SettingsModel fromMap(Map<String, String> map) {
    final minZoom =
        double.tryParse(map['min_zoom'] ?? '') ?? const SettingsModel().minZoom;
    final maxZoom = double.tryParse(map['max_zoom'] ?? '') ?? 3.0;
    return SettingsModel(
      uaMode: map['ua_mode'] == 'mobile' ? UaMode.mobile : UaMode.desktop,
      searchEngine: map['search_engine'] ?? 'Google',
      homeUrl: map['home_url']?.trim() ?? '',
      viewportWidth: int.tryParse(map['viewport_width'] ?? '') ?? 1920,
      defaultZoom: double.tryParse(map['default_zoom'] ?? '') ?? 1.0,
      minZoom: minZoom,
      maxZoom: maxZoom,
      themeMode: _parseThemeMode(map['theme_mode'], map['dark_mode']),
      devLogEnabled: map['dev_log_enabled'] == 'true',
      sessionRestore: map['session_restore'] != 'false',
      showZoomBar: map['show_zoom_bar'] != 'false',
      showRecentVisits: map['show_recent_visits'] != 'false',
      siteZoomLevels: _parseSiteZoomLevels(
        map[siteZoomLevelsKey],
        minZoom,
        maxZoom,
      ),
    );
  }

  static ThemeMode _parseThemeMode(String? raw, String? legacyDarkMode) {
    for (final mode in ThemeMode.values) {
      if (mode.name == raw) return mode;
    }
    // Legacy dark_mode=true/false predates the three-way theme setting.
    if (legacyDarkMode == 'true') return ThemeMode.dark;
    if (legacyDarkMode == 'false') return ThemeMode.light;
    return ThemeMode.system;
  }

  static Map<String, double> _parseSiteZoomLevels(
    String? raw,
    double minZoom,
    double maxZoom,
  ) {
    if (raw == null || raw.isEmpty) return const {};
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const {};
    }
    if (decoded is! Map) return const {};
    final levels = <String, double>{};
    for (final entry in decoded.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || value is! num) continue;
      final host = key.trim().toLowerCase();
      final zoom = value.toDouble();
      if (host.isEmpty || !zoom.isFinite) continue;
      levels[host] = clampZoom(zoom, minZoom, maxZoom);
    }
    return levels;
  }
}
