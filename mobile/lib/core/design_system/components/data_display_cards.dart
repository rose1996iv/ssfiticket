// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../tokens.dart';
import 'app_scaffold.dart';

enum StatusTone { neutral, success, warning, error, accent }

/// Accessible semantic status pill badge for Light and Dark modes.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = StatusTone.neutral,
    this.icon,
    this.inverted = false,
  });

  final String label;
  final StatusTone tone;
  final IconData? icon;
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    final (Color bg, Color fg) = switch (tone) {
      StatusTone.success => (
          semantic.successContainer,
          semantic.onSuccessContainer,
        ),
      StatusTone.warning => (
          semantic.warningContainer,
          semantic.onWarningContainer,
        ),
      StatusTone.error => (
          semantic.errorContainer,
          semantic.onErrorContainer,
        ),
      StatusTone.accent => inverted
          ? (
              Colors.white.withValues(alpha: 0.16),
              Colors.white,
            )
          : (
              semantic.accentContainer,
              semantic.onAccentContainer,
            ),
      StatusTone.neutral => inverted
          ? (
              Colors.white.withValues(alpha: 0.14),
              Colors.white,
            )
          : (
              semantic.surfaceSubtle,
              scheme.onSurfaceVariant,
            ),
    };

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: AppSpacing.xxs),
            ],
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w700,
                    ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fintech-grade KPI statistic card with tabular numerals and semantic icon container.
class KPIStatCard extends StatelessWidget {
  const KPIStatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    this.subtitle,
    this.tone = StatusTone.neutral,
    this.onTap,
  });

  final String title;
  final String value;
  final IconData icon;
  final String? subtitle;
  final StatusTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    final (Color iconBg, Color iconFg) = switch (tone) {
      StatusTone.success => (semantic.successContainer, semantic.success),
      StatusTone.warning => (semantic.warningContainer, semantic.warning),
      StatusTone.error => (semantic.errorContainer, semantic.error),
      StatusTone.accent => (semantic.accentContainer, semantic.accent),
      StatusTone.neutral => (semantic.surfaceSubtle, scheme.primary),
    };

    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: AppIconSizes.md, color: iconFg),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            style: AppTypography.kpiValue(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );

    return Semantics(
      container: true,
      label: '$title: $value${subtitle != null ? ', $subtitle' : ''}',
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(onTap: onTap, child: content)
            : content,
      ),
    );
  }
}

/// Progress & allocation analytics card bound strictly to live API metrics.
class AnalyticsCard extends StatelessWidget {
  const AnalyticsCard({
    super.key,
    required this.title,
    required this.primaryMetric,
    required this.progress,
    required this.progressLabel,
    this.subtitle,
    this.trailingBadge,
    this.footerNote,
  });

  final String title;
  final String primaryMetric;
  final double progress;
  final String progressLabel;
  final String? subtitle;
  final Widget? trailingBadge;
  final String? footerNote;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);
    final clamped = progress.clamp(0.0, 1.0);
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: textTheme.titleMedium),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: textTheme.bodySmall),
                      ],
                    ],
                  ),
                ),
                if (trailingBadge != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  trailingBadge!,
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(primaryMetric, style: AppTypography.kpiValue(context)),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              child: LinearProgressIndicator(
                value: clamped,
                minHeight: 10,
                backgroundColor: semantic.surfaceSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(semantic.accent),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(progressLabel, style: textTheme.bodySmall),
            if (footerNote != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(footerNote!, style: textTheme.labelSmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// Segment for [ChartCard].
class ChartSegment {
  const ChartSegment({
    required this.label,
    required this.value,
    required this.tone,
  });

  final String label;
  final int value;
  final StatusTone tone;
}

/// Clean accessible horizontal distribution chart card.
class ChartCard extends StatelessWidget {
  const ChartCard({
    super.key,
    required this.title,
    required this.segments,
    this.subtitle,
    this.footnote,
  });

  final String title;
  final List<ChartSegment> segments;
  final String? subtitle;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final total = segments.fold<int>(0, (sum, s) => sum + s.value);

    Color colorFor(StatusTone tone) => switch (tone) {
          StatusTone.success => semantic.success,
          StatusTone.warning => semantic.warning,
          StatusTone.error => semantic.error,
          StatusTone.accent => semantic.accent,
          StatusTone.neutral => scheme.outline,
        };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              child: SizedBox(
                height: 12,
                child: total <= 0
                    ? Container(color: semantic.surfaceSubtle)
                    : Row(
                        children: segments
                            .where((s) => s.value > 0)
                            .map(
                              (s) => Expanded(
                                flex: s.value,
                                child: Container(color: colorFor(s.tone)),
                              ),
                            )
                            .toList(growable: false),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              children: segments.map((s) {
                final pct = total > 0 ? ((s.value / total) * 100).round() : 0;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: colorFor(s.tone),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        '${s.label}: ${s.value} ($pct%)',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ],
                );
              }).toList(growable: false),
            ),
            if (footnote != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(footnote!, style: Theme.of(context).textTheme.labelSmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// Recent activity feed container card.
class RecentActivityCard extends StatelessWidget {
  const RecentActivityCard({
    super.key,
    required this.title,
    required this.items,
    this.emptyMessage = 'No recent activity recorded yet.',
    this.trailingAction,
  });

  final String title;
  final List<Widget> items;
  final String emptyMessage;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                ?trailingAction,
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text(
                  emptyMessage,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: AppSpacing.md,
                    color: semantic.borderSubtle,
                  ),
                items[i],
              ],
          ],
        ),
      ),
    );
  }
}

/// Responsive data list displaying 1 column on phones and 2 columns on tablets/desktop.
class ResponsiveDataList extends StatelessWidget {
  const ResponsiveDataList({
    super.key,
    required this.items,
    this.spacing = AppSpacing.sm,
  });

  final List<Widget> items;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return ResponsiveDashboardLayout(
      compactColumns: 1,
      mediumColumns: 2,
      expandedColumns: 2,
      spacing: spacing,
      children: items,
    );
  }
}
