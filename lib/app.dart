import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme.dart';
import 'features/settings/providers/settings_provider.dart';
import 'features/browser/widgets/browser_screen.dart';
import 'l10n/app_localizations.dart';

class ZoomViewApp extends ConsumerWidget {
  const ZoomViewApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));

    return MaterialApp(
      title: 'ZoomView',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const BrowserScreen(),
    );
  }
}
