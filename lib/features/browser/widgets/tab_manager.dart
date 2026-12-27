import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zoomview/core/app_colors.dart';
import 'package:zoomview/core/extensions.dart';
import 'package:zoomview/core/widgets/ios_nav_header.dart';
import 'package:zoomview/features/browser/providers/browser_provider.dart';
import 'package:zoomview/l10n/app_localizations.dart';

const inactiveTabThreshold = Duration(days: 14);

class TabManager extends ConsumerStatefulWidget {
  const TabManager({super.key});

  @override
  ConsumerState<TabManager> createState() => _TabManagerState();
}

class _TabManagerState extends ConsumerState<TabManager> {
  bool _showInactive = false;

  @override
  Widget build(BuildContext context) {
    final browserState = ref.watch(browserProvider);
    final colors = context.appColors;
    final l = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final activeIndex = browserState.activeTabIndex;
    final recentIndices = <int>[];
    final inactiveIndices = <int>[];
    for (var i = 0; i < browserState.tabs.length; i++) {
      final isStale = i != activeIndex &&
          now.difference(browserState.tabs[i].lastViewedAt) >=
              inactiveTabThreshold;
      (isStale ? inactiveIndices : recentIndices).add(i);
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            IosNavHeader(
              title: l.tabsCount(browserState.tabs.length),
              showBack: false,
              largeTitle: true,
              trailing: MergeSemantics(
                child: Semantics(
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.pop(context),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          l.done,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final textScale = MediaQuery.textScalerOf(context)
                      .scale(1)
                      .clamp(1.0, 3.0)
                      .toDouble();
                  final columns = constraints.maxWidth >= 600 ? 3 : 2;
                  const horizontal = 16.0;
                  const spacing = 14.0;
                  final cardWidth = (constraints.maxWidth -
                          horizontal * 2 -
                          spacing * (columns - 1)) /
                      columns;
                  final gridDelegate =
                      SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: spacing,
                    crossAxisSpacing: spacing,
                    mainAxisExtent: cardWidth * 0.75 + 76 * textScale,
                  );

                  return CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: horizontal),
                        sliver: _grid(
                          recentIndices,
                          browserState,
                          gridDelegate,
                        ),
                      ),
                      if (inactiveIndices.isNotEmpty)
                        SliverToBoxAdapter(
                          child: _inactiveHeader(
                            inactiveIndices.length,
                            colors,
                            l,
                          ),
                        ),
                      if (inactiveIndices.isNotEmpty && _showInactive)
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: horizontal),
                          sliver: _grid(
                            inactiveIndices,
                            browserState,
                            gridDelegate,
                          ),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 12)),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    ref.read(browserProvider.notifier).addTab(
                      '',
                      showStartPage: true,
                    );
                    Navigator.pop(context);
                  },
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.add, size: 20),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          l.newTab,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(
    List<int> indices,
    BrowserState browserState,
    SliverGridDelegate gridDelegate,
  ) {
    return SliverGrid(
      gridDelegate: gridDelegate,
      delegate: SliverChildBuilderDelegate(
        (context, position) {
          final index = indices[position];
          return _tabCard(context, browserState, index);
        },
        childCount: indices.length,
      ),
    );
  }

  Widget _inactiveHeader(
    int count,
    AppColors colors,
    AppLocalizations l,
  ) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _showInactive = !_showInactive),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.inactiveTabs(count),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colors.fg,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l.inactiveTabsHint,
                        style: TextStyle(fontSize: 12, color: colors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  _showInactive ? Icons.expand_less : Icons.expand_more,
                  size: 22,
                  color: colors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabCard(BuildContext context, BrowserState browserState, int index) {
    final colors = context.appColors;
    final l = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tab = browserState.tabs[index];
    final isActive = index == browserState.activeTabIndex;
    final domain = Uri.tryParse(tab.url)?.host ?? tab.url;

    return GestureDetector(
      onTap: () {
        ref.read(browserProvider.notifier).switchTab(index);
        Navigator.pop(context);
      },
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? colors.accent : Colors.transparent,
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.06),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Container(
                    color: colors.urlBg,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.language, size: 28, color: colors.muted),
                        const SizedBox(height: 4),
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            domain,
                            style: TextStyle(fontSize: 10, color: colors.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tab.title.isEmpty ? l.newTab : tab.title,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: colors.fg,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          domain,
                          style: TextStyle(fontSize: 11, color: colors.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Positioned(
              top: 0,
              right: 0,
              child: Semantics(
                button: true,
                label: MaterialLocalizations.of(context).closeButtonTooltip,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => ref.read(browserProvider.notifier).closeTab(index),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: Colors.black
                                .withValues(alpha: isDark ? 0.55 : 0.35),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close,
                              size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
