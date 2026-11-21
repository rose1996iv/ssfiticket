// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../tokens.dart';
import 'feedback_widgets.dart';

/// Navigation item shared across mobile bottom bar, tablet rail, and desktop sidebar.
class NavDestinationItem {
  const NavDestinationItem({
    required this.label,
    required this.shortLabel,
    required this.icon,
    required this.selectedIcon,
    this.badgeCount,
  });

  final String label;
  final String shortLabel;
  final IconData icon;
  final IconData selectedIcon;
  final int? badgeCount;
}

/// Adaptive navigation component rendering NavigationBar (compact),
/// NavigationRail (medium), or expanded NavigationRail sidebar (expanded).
class AdaptiveNavigation extends StatelessWidget {
  const AdaptiveNavigation({
    super.key,
    required this.sizeClass,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.leading,
  });

  final ScreenSizeClass sizeClass;
  final List<NavDestinationItem> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);

    if (sizeClass == ScreenSizeClass.compact) {
      return Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: semantic.borderSubtle)),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelected,
          destinations: destinations.map((d) {
            final iconWidget = _withBadge(d.icon, d.badgeCount);
            final selectedWidget = _withBadge(d.selectedIcon, d.badgeCount);
            return NavigationDestination(
              icon: iconWidget,
              selectedIcon: selectedWidget,
              label: d.shortLabel,
              tooltip: d.label,
            );
          }).toList(growable: false),
        ),
      );
    }

    final isExpanded = sizeClass == ScreenSizeClass.expanded;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NavigationRail(
          extended: isExpanded,
          minExtendedWidth: 224,
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelected,
          labelType: isExpanded
              ? NavigationRailLabelType.none
              : NavigationRailLabelType.all,
          leading: leading,
          destinations: destinations.map((d) {
            return NavigationRailDestination(
              icon: _withBadge(d.icon, d.badgeCount),
              selectedIcon: _withBadge(d.selectedIcon, d.badgeCount),
              label: Text(isExpanded ? d.label : d.shortLabel),
            );
          }).toList(growable: false),
        ),
        VerticalDivider(width: 1, thickness: 1, color: semantic.borderSubtle),
      ],
    );
  }

  Widget _withBadge(IconData icon, int? count) {
    if (count == null || count <= 0) {
      return Icon(icon);
    }
    return Badge.count(count: count, child: Icon(icon));
  }
}

/// Unified responsive application shell for all four SSFI workspaces.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
    this.actions = const [],
    this.onRefresh,
    this.offlineMessage,
    this.onRetryOffline,
    this.floatingActionButton,
  });

  final String title;
  final List<NavDestinationItem> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;
  final List<Widget> actions;
  final Future<void> Function()? onRefresh;
  final String? offlineMessage;
  final VoidCallback? onRetryOffline;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final sizeClass = AppBreakpoints.ofWidth(constraints.maxWidth);
        final horizontalPadding = switch (sizeClass) {
          ScreenSizeClass.compact => AppSpacing.md,
          ScreenSizeClass.medium => AppSpacing.lg,
          ScreenSizeClass.expanded => AppSpacing.xl,
        };

        Widget scrollableBody = SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: AppSpacing.lg,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppBreakpoints.maxContentWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (offlineMessage != null) ...[
                    OfflineBanner(
                      message: offlineMessage!,
                      onRetry: onRetryOffline,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  body,
                ],
              ),
            ),
          ),
        );

        if (onRefresh != null) {
          scrollableBody = RefreshIndicator(
            onRefresh: onRefresh!,
            child: scrollableBody,
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(
              title,
              overflow: TextOverflow.ellipsis,
            ),
            actions: actions,
          ),
          floatingActionButton: floatingActionButton,
          bottomNavigationBar: sizeClass == ScreenSizeClass.compact &&
                  destinations.length > 1
              ? AdaptiveNavigation(
                  sizeClass: sizeClass,
                  destinations: destinations,
                  selectedIndex: selectedIndex,
                  onSelected: onDestinationSelected,
                )
              : null,
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (sizeClass != ScreenSizeClass.compact &&
                    destinations.length > 1)
                  AdaptiveNavigation(
                    sizeClass: sizeClass,
                    destinations: destinations,
                    selectedIndex: selectedIndex,
                    onSelected: onDestinationSelected,
                  ),
                Expanded(child: scrollableBody),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Responsive multi-column layout that adapts column counts smoothly without
/// fixed heights, preventing overflow under large text scaling.
class ResponsiveDashboardLayout extends StatelessWidget {
  const ResponsiveDashboardLayout({
    super.key,
    required this.children,
    this.compactColumns = 1,
    this.mediumColumns = 2,
    this.expandedColumns = 4,
    this.spacing = AppSpacing.sm,
  });

  final List<Widget> children;
  final int compactColumns;
  final int mediumColumns;
  final int expandedColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        int cols;
        if (width >= 960) {
          cols = expandedColumns;
        } else if (width >= 540) {
          cols = mediumColumns;
        } else {
          cols = compactColumns;
        }

        // Under large accessibility text scaling, reduce columns to keep cards readable
        if (textScale >= 1.5 && cols > 2) {
          cols = 2;
        }
        if (textScale >= 1.7 && width < 600) {
          cols = 1;
        }
        cols = cols.clamp(1, children.length);

        if (cols == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: spacing),
                children[i],
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          final rowItems = <Widget>[];
          for (var j = 0; j < cols; j++) {
            if (j > 0) rowItems.add(SizedBox(width: spacing));
            final idx = i + j;
            rowItems.add(
              Expanded(
                child: idx < children.length
                    ? children[idx]
                    : const SizedBox.shrink(),
              ),
            );
          }
          if (i > 0) rows.add(SizedBox(height: spacing));
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rowItems,
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}
