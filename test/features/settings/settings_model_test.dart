import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';

void main() {
  test('siteZoomLevels defaults to empty map', () {
    expect(const SettingsModel().siteZoomLevels, isEmpty);
  });

  test('copyWith preserves and overrides siteZoomLevels', () {
    const settings = SettingsModel();
    final updated = settings.copyWith(
      themeMode: ThemeMode.light,
      siteZoomLevels: {'example.com': 1.5},
    );
    expect(updated.siteZoomLevels, {'example.com': 1.5});
    expect(updated.themeMode, ThemeMode.light);
    expect(settings.siteZoomLevels, isEmpty);
  });

  test('themeMode defaults to system when nothing is stored', () {
    expect(const SettingsModel().themeMode, ThemeMode.system);
    expect(SettingsModel.fromMap({}).themeMode, ThemeMode.system);
  });

  test('fromMap parses stored theme mode', () {
    for (final mode in ThemeMode.values) {
      expect(
        SettingsModel.fromMap({'theme_mode': mode.name}).themeMode,
        mode,
        reason: mode.name,
      );
    }
  });

  test('fromMap migrates legacy dark_mode true/false', () {
    expect(
      SettingsModel.fromMap({'dark_mode': 'true'}).themeMode,
      ThemeMode.dark,
    );
    expect(
      SettingsModel.fromMap({'dark_mode': 'false'}).themeMode,
      ThemeMode.light,
    );
  });

  test('stored theme mode wins over legacy dark_mode', () {
    expect(
      SettingsModel.fromMap({
        'theme_mode': 'system',
        'dark_mode': 'true',
      }).themeMode,
      ThemeMode.system,
    );
    expect(
      SettingsModel.fromMap({
        'theme_mode': 'bogus',
        'dark_mode': 'true',
      }).themeMode,
      ThemeMode.dark,
    );
  });

  test('fromMap parses site zoom levels and normalizes hosts', () {
    final settings = SettingsModel.fromMap({
      SettingsModel.siteZoomLevelsKey: jsonEncode({
        ' Example.COM ': 1.25,
        'b.org': 2,
      }),
    });
    expect(settings.siteZoomLevels, {'example.com': 1.25, 'b.org': 2.0});
  });

  test('fromMap drops invalid entries and clamps out-of-range zoom', () {
    final settings = SettingsModel.fromMap({
      'min_zoom': '0.5',
      'max_zoom': '3.0',
      SettingsModel.siteZoomLevelsKey: jsonEncode({
        'ok.com': 1.5,
        'too-big.com': 99,
        'too-small.com': 0.1,
        'text.com': 'large',
        'null.com': null,
        '': 1.5,
        'list.com': [1.5],
      }),
    });
    expect(settings.siteZoomLevels, {
      'ok.com': 1.5,
      'too-big.com': 3.0,
      'too-small.com': 0.5,
    });
  });

  test('fromMap tolerates corrupted site zoom data', () {
    expect(
      SettingsModel.fromMap({
        SettingsModel.siteZoomLevelsKey: '{not json',
      }).siteZoomLevels,
      isEmpty,
    );
    expect(
      SettingsModel.fromMap({
        SettingsModel.siteZoomLevelsKey: '[]',
      }).siteZoomLevels,
      isEmpty,
    );
    expect(
      SettingsModel.fromMap({
        SettingsModel.siteZoomLevelsKey: '',
      }).siteZoomLevels,
      isEmpty,
    );
  });

  test('clampZoom handles inverted bounds without throwing', () {
    expect(SettingsModel.clampZoom(2.0, 3.0, 0.5), 2.0);
  });
}
