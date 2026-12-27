import 'package:flutter/material.dart';
import 'package:zoomview/core/extensions.dart';
import 'package:zoomview/core/widgets/frosted_container.dart';
import 'package:zoomview/l10n/app_localizations.dart';

typedef ToolbarAction = ({IconData icon, String label, VoidCallback onTap});

class BrowserToolbar extends StatelessWidget {
  final VoidCallback onHome;
  final VoidCallback onBookmarks;
  final VoidCallback onRefresh;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final ValueChanged<List<ToolbarAction>> onMore;
  final VoidCallback onSettings;
  final VoidCallback onTabs;
  final VoidCallback onDownloads;
  final int tabCount;
  final bool isDownloading;

  const BrowserToolbar({
    super.key,
    required this.onHome,
    required this.onBookmarks,
    required this.onRefresh,
    required this.onBack,
    required this.onForward,
    required this.onMore,
    required this.onSettings,
    required this.onTabs,
    required this.onDownloads,
    required this.tabCount,
    this.isDownloading = false,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = context.appColors;
    final shortcuts = <ToolbarAction>[
      (icon: Icons.bookmark_outline, label: l.bookmarks, onTap: onBookmarks),
      (
        icon: isDownloading
            ? Icons.downloading_rounded
            : Icons.download_outlined,
        label: isDownloading ? l.downloading : l.downloads,
        onTap: onDownloads,
      ),
      (icon: Icons.settings_outlined, label: l.settings, onTap: onSettings),
    ];

    Widget button(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool badge = false,
    }) {
      return Expanded(
        child: IconButton(
          tooltip: label,
          color: icon == Icons.downloading_rounded ? colors.accent : colors.fg2,
          onPressed: onTap,
          icon: Badge(isLabelVisible: badge, child: Icon(icon, size: 22)),
        ),
      );
    }

    return FrostedContainer(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slots = (constraints.maxWidth ~/ 44 - 6).clamp(
                0,
                shortcuts.length,
              );
              return SizedBox(
                height: kMinInteractiveDimension,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    button(Icons.arrow_back_ios_new, l.back, onBack),
                    button(Icons.arrow_forward_ios, l.forward, onForward),
                    button(Icons.home_outlined, l.homePage, onHome),
                    button(Icons.refresh, l.refresh, onRefresh),
                    for (final action in shortcuts.take(slots))
                      button(action.icon, action.label, action.onTap),
                    button(
                      Icons.grid_view_rounded,
                      l.tabsCount(tabCount),
                      onTabs,
                    ),
                    button(
                      Icons.more_horiz,
                      MaterialLocalizations.of(context).moreButtonTooltip,
                      () => onMore(shortcuts.skip(slots).toList()),
                      badge: isDownloading && slots < 2,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
