import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zoomview/core/extensions.dart';
import 'package:zoomview/core/widgets/colored_icon_box.dart';
import 'package:zoomview/core/widgets/ios_toggle.dart';
import 'package:zoomview/features/browser/models/tab_model.dart';
import 'package:zoomview/features/browser/providers/browser_provider.dart';
import 'package:zoomview/features/browser/repositories/session_repository.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';
import 'package:zoomview/features/settings/providers/settings_provider.dart';
import 'package:zoomview/features/bookmarks/providers/bookmark_provider.dart';
import 'package:zoomview/features/bookmarks/widgets/bookmark_screen.dart';
import 'package:zoomview/features/history/providers/history_provider.dart';
import 'package:zoomview/features/history/widgets/history_screen.dart';
import 'package:zoomview/features/settings/widgets/settings_screen.dart';
import 'package:zoomview/features/downloads/widgets/download_screen.dart';
import 'package:zoomview/features/downloads/providers/download_provider.dart';
import 'package:zoomview/l10n/app_localizations.dart';
import 'toolbar.dart';
import 'url_bar.dart';
import 'zoom_slider.dart';
import 'tab_manager.dart';
import 'webview_container.dart';
import 'start_page.dart';

class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen>
    with WidgetsBindingObserver {
  final Map<String, TabControllers> _controllers = {};
  bool _isFullscreen = false;
  Offset? _fabOffset;

  InAppWebViewController? get _activeController {
    final state = ref.read(browserProvider);
    return _controllers[state.activeTab.id]?.web;
  }

  void _openUrl(String url) {
    if (!mounted) return;
    final index = ref.read(browserProvider).activeTabIndex;
    final controller = _activeController;
    if (controller == null) return;
    ref.read(browserProvider.notifier).hideStartPage(index);
    controller.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() async {
      await ref.read(settingsProvider.notifier).load();
      if (!mounted) return;
      if (!ref.read(settingsProvider).sessionRestore) return;
      final data = await ref.read(sessionRepositoryProvider).load();
      if (mounted && data != null) {
        ref
            .read(browserProvider.notifier)
            .restoreTabs(data.tabs, data.activeIndex);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.paused ||
        lifecycleState == AppLifecycleState.detached) {
      _saveSession();
    }
  }

  Future<void> _saveSession() async {
    if (!ref.read(settingsProvider).sessionRestore) return;
    final state = ref.read(browserProvider);
    final tabs = <TabModel>[];
    for (final tab in state.tabs) {
      if (tab.showStartPage || tab.url.isEmpty) {
        tabs.add(tab.copyWith(scrollPosition: 0));
        continue;
      }
      final controller = _controllers[tab.id]?.web;
      var scroll = tab.scrollPosition;
      if (controller != null) {
        scroll = (await controller.getScrollY())?.toDouble() ?? scroll;
      }
      tabs.add(tab.copyWith(scrollPosition: scroll));
    }
    await ref.read(sessionRepositoryProvider).save(tabs, state.activeTabIndex);
  }

  @override
  Widget build(BuildContext context) {
    final browserState = ref.watch(browserProvider);
    final settings = ref.watch(settingsProvider);

    if (_controllers.isNotEmpty) {
      final openIds = browserState.tabs.map((tab) => tab.id).toSet();
      _controllers.removeWhere((id, _) => !openIds.contains(id));
    }
    final webViewStack = IndexedStack(
      index: browserState.activeTabIndex,
      children: List.generate(browserState.tabs.length, (i) {
        final tab = browserState.tabs[i];
        return WebViewContainer(
          key: ValueKey(tab.id),
          tabIndex: i,
          initialUrl: tab.url,
          onControllerCreated: (controller) {
            _controllers[tab.id] = controller;
          },
          onPageLoaded: (title, url) {
            ref.read(historyProvider.notifier).addEntry(title, url);
          },
          onDownloadRequested: (request) {
            final fileName =
                request.suggestedFilename ??
                request.url.toString().split('/').last.split('?').first;
            _showDownloadConfirmDialog(
              request.url.toString(),
              fileName.isEmpty ? 'download' : fileName,
            );
          },
          onDownloadUrlDetected: (url, fileName) {
            _showDownloadConfirmDialog(url, fileName);
          },
        );
      }),
    );

    return Scaffold(
      body: Column(
        children: [
          if (!_isFullscreen) ...[
            BrowserToolbar(
              isDownloading: ref.watch(isDownloadingProvider),
              tabCount: browserState.tabs.length,
              onHome: () {
                if (siteZoomHost(settings.homeUrl) != null) {
                  _openUrl(settings.homeUrl);
                  return;
                }
                final state = ref.read(browserProvider);
                ref
                    .read(browserProvider.notifier)
                    .showStartPageAt(state.activeTabIndex);
              },
              onBookmarks: () async {
                final url = await Navigator.push<String>(
                  context,
                  CupertinoPageRoute(builder: (_) => const BookmarkScreen()),
                );
                if (url != null) _openUrl(url);
              },
              onRefresh: () => _activeController?.reload(),
              onBack: () => _activeController?.goBack(),
              onForward: () => _activeController?.goForward(),
              onMore: (actions) => _showMoreMenu(context, actions),
              onSettings: () => Navigator.push(
                context,
                CupertinoPageRoute(builder: (_) => const SettingsScreen()),
              ),
              onTabs: () => Navigator.push(
                context,
                CupertinoPageRoute(builder: (_) => const TabManager()),
              ),
              onDownloads: () => Navigator.push(
                context,
                CupertinoPageRoute(builder: (_) => const DownloadScreen()),
              ),
            ),
            UrlBar(
              url: browserState.activeTab.url,
              progress: browserState.progress,
              isLoading: browserState.isLoading,
              onSubmitted: _openUrl,
            ),
          ],
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                _fabOffset ??= Offset(20, constraints.maxHeight - 60);
                final maxX = (constraints.maxWidth - 44).clamp(
                  0.0,
                  double.infinity,
                );
                final maxY = (constraints.maxHeight - 44).clamp(
                  0.0,
                  double.infinity,
                );
                final fabOffset = Offset(
                  _fabOffset!.dx.clamp(0.0, maxX),
                  _fabOffset!.dy.clamp(0.0, maxY),
                );
                final showStart = browserState.activeTab.showStartPage;
                return Stack(
                  children: [
                    webViewStack,
                    if (showStart)
                      Positioned.fill(
                        child: StartPage(onUrlSelected: _openUrl),
                      ),
                    Positioned(
                      left: fabOffset.dx,
                      top: fabOffset.dy,
                      child: GestureDetector(
                        onPanUpdate: (details) {
                          setState(() {
                            _fabOffset = Offset(
                              (fabOffset.dx + details.delta.dx).clamp(
                                0.0,
                                maxX,
                              ),
                              (fabOffset.dy + details.delta.dy).clamp(
                                0.0,
                                maxY,
                              ),
                            );
                          });
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: context.appColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: context.appColors.border,
                              width: 0.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.06),
                                blurRadius: 12,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            onPressed: () =>
                                setState(() => _isFullscreen = !_isFullscreen),
                            icon: Icon(
                              _isFullscreen
                                  ? Icons.fullscreen_exit
                                  : Icons.fullscreen,
                              size: 18,
                              color: context.appColors.fg2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (!_isFullscreen &&
              settings.showZoomBar &&
              MediaQuery.viewInsetsOf(context).bottom == 0)
            ZoomSlider(
              zoomLevel: browserState.activeTab.zoomLevel,
              minZoom: settings.minZoom,
              maxZoom: settings.maxZoom,
              defaultZoom: settings.defaultZoom,
              onChanged: (zoom) {
                final state = ref.read(browserProvider);
                ref
                    .read(browserProvider.notifier)
                    .updateZoom(state.activeTabIndex, zoom);
                _controllers[state.activeTab.id]?.zoomTo(zoom);
              },
            ),
        ],
      ),
    );
  }

  void _showDownloadConfirmDialog(String url, String fileName) {
    debugPrint(
      '[Download] _showDownloadConfirmDialog: url=$url fileName=$fileName',
    );
    final l = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.downloadConfirmTitle),
        content: Text(fileName),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(downloadProvider.notifier).startDownload(url, fileName);
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(l.downloading)));
            },
            child: Text(l.download),
          ),
        ],
      ),
    );
  }

  void _showMoreMenu(BuildContext context, List<ToolbarAction> hiddenActions) {
    final l = AppLocalizations.of(context)!;
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tab = ref.read(browserProvider).activeTab;
    final host = tab.showStartPage ? null : siteZoomHost(tab.url);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: colors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (host != null)
                Consumer(
                  builder: (context, ref, _) {
                    final remembered = ref.watch(
                      settingsProvider.select(
                        (settings) => settings.siteZoomLevels.containsKey(host),
                      ),
                    );
                    Future<void> change(bool enabled) async {
                      try {
                        await ref
                            .read(settingsProvider.notifier)
                            .setSiteZoom(host, enabled ? tab.zoomLevel : null);
                      } catch (_) {
                        if (!mounted) return;
                        if (ctx.mounted) Navigator.pop(ctx);
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(content: Text(l.siteZoomSaveFailed)),
                        );
                      }
                    }

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      title: Text(l.rememberSiteZoom),
                      subtitle: Text(
                        '$host · ${l.zoomPercent((tab.zoomLevel * 100).round())}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IosToggle(value: remembered, onChanged: change),
                      onTap: () => change(!remembered),
                    );
                  },
                ),
              for (final action in hiddenActions)
                _SheetItem(
                  icon: action.icon,
                  iconColor: colors.fg2,
                  label: action.label,
                  isDark: isDark,
                  onTap: () {
                    Navigator.pop(ctx);
                    action.onTap();
                  },
                ),
              if (hiddenActions.isNotEmpty || host != null) const Divider(),
              if (host != null)
                _SheetItem(
                  icon: Icons.share,
                  iconColor: const Color(0xFF0969DA),
                  label: l.share,
                  isDark: isDark,
                  onTap: () {
                    Navigator.pop(ctx);
                    final url = ref.read(browserProvider).activeTab.url;
                    SharePlus.instance.share(ShareParams(uri: Uri.parse(url)));
                  },
                ),
              if (host != null)
                _SheetItem(
                  icon: Icons.search,
                  iconColor: const Color(0xFF8250DF),
                  label: l.findInPage,
                  isDark: isDark,
                  onTap: () {
                    Navigator.pop(ctx);
                    _showFindInPage();
                  },
                ),
              _SheetItem(
                icon: Icons.desktop_mac,
                iconColor: const Color(0xFF17A34A),
                label: ref.read(settingsProvider).uaMode == UaMode.desktop
                    ? l.switchToMobileMode
                    : l.switchToDesktopMode,
                isDark: isDark,
                onTap: () {
                  Navigator.pop(ctx);
                  final current = ref.read(settingsProvider).uaMode;
                  ref
                      .read(settingsProvider.notifier)
                      .setUaMode(
                        current == UaMode.desktop
                            ? UaMode.mobile
                            : UaMode.desktop,
                      );
                },
              ),
              if (host != null)
                _SheetItem(
                  icon: Icons.bookmark_add,
                  iconColor: const Color(0xFFE8590C),
                  label: l.addBookmark,
                  isDark: isDark,
                  onTap: () {
                    Navigator.pop(ctx);
                    final tab = ref.read(browserProvider).activeTab;
                    ref
                        .read(bookmarkProvider.notifier)
                        .addBookmark(
                          tab.title.isEmpty ? tab.url : tab.title,
                          tab.url,
                        );
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(l.bookmarkAdded)));
                  },
                ),
              _SheetItem(
                icon: Icons.history,
                iconColor: colors.muted,
                label: l.history,
                isDark: isDark,
                onTap: () async {
                  Navigator.pop(ctx);
                  final url = await Navigator.push<String>(
                    context,
                    CupertinoPageRoute(builder: (_) => const HistoryScreen()),
                  );
                  if (url != null) _openUrl(url);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showFindInPage() async {
    final id = ref.read(browserProvider).activeTab.id;
    final find = _controllers[id]?.find;
    if (find == null) return;
    final l = AppLocalizations.of(context)!;
    final colors = context.appColors;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: l.findInPageHint,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: (query) {
                      if (query.isEmpty) find.clearMatches();
                    },
                    onSubmitted: (query) {
                      if (query.isNotEmpty) find.findAll(find: query);
                    },
                  ),
                ),
                IconButton(
                  tooltip: l.previousMatch,
                  icon: Icon(Icons.arrow_upward, color: colors.fg2),
                  onPressed: () => find.findNext(forward: false),
                ),
                IconButton(
                  tooltip: l.nextMatch,
                  icon: Icon(Icons.arrow_downward, color: colors.fg2),
                  onPressed: () => find.findNext(forward: true),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(ctx).closeButtonTooltip,
                  icon: Icon(Icons.close, color: colors.fg2),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (mounted && _controllers[id]?.find == find) await find.clearMatches();
  }
}

class _SheetItem extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final bool isDark;
  final VoidCallback onTap;

  const _SheetItem({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Row(
          children: [
            ColoredIconBox.settings(
              color: isDark ? const Color(0xFF2D333B) : iconColor,
              icon: icon,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 16, color: colors.fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
