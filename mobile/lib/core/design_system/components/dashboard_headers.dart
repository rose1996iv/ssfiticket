// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../features/auth/domain/auth_identity.dart';
import '../tokens.dart';
import 'data_display_cards.dart';

/// Compact page-level dashboard header bar.
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: textTheme.headlineSmall),
              if (subtitle != null) ...[
                const SizedBox(height: AppSpacing.xxs),
                Text(subtitle!, style: textTheme.bodySmall),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}

/// Premium navy-accented hero welcome header displaying verified role identity,
/// live campaign/status badge, and server-authorized workspace switcher.
class WelcomeHeader extends StatelessWidget {
  const WelcomeHeader({
    super.key,
    required this.workspaceTitle,
    required this.subtitle,
    required this.roleLabel,
    this.identityEmail,
    this.statusBadge,
    this.metaLine,
    this.currentWorkspace,
    this.allowedWorkspaces = const [],
    this.onSwitchWorkspace,
  });

  final String workspaceTitle;
  final String subtitle;
  final String roleLabel;
  final String? identityEmail;
  final Widget? statusBadge;
  final String? metaLine;
  final AppWorkspace? currentWorkspace;
  final List<AppWorkspace> allowedWorkspaces;
  final ValueChanged<AppWorkspace>? onSwitchWorkspace;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: semantic.navyHeader,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(
                label: roleLabel,
                tone: StatusTone.accent,
                inverted: true,
              ),
              ?statusBadge,
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            workspaceTitle,
            style: textTheme.titleLarge?.copyWith(
              color: semantic.onNavyHeader,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            subtitle,
            style: textTheme.bodySmall?.copyWith(
              color: semantic.onNavyHeader.withValues(alpha: 0.85),
            ),
          ),
          if (metaLine != null && metaLine!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              metaLine!,
              style: textTheme.bodySmall?.copyWith(
                color: semantic.onNavyHeader.withValues(alpha: 0.92),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (identityEmail != null && identityEmail!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: AppIconSizes.sm,
                  color: semantic.onNavyHeader.withValues(alpha: 0.78),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Signed in as: $identityEmail',
                    style: textTheme.bodySmall?.copyWith(
                      color: semantic.onNavyHeader.withValues(alpha: 0.78),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (allowedWorkspaces.length > 1 && onSwitchWorkspace != null) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: allowedWorkspaces.map((ws) {
                final selected = ws == currentWorkspace;
                return ChoiceChip(
                  label: Text(ws.label),
                  selected: selected,
                  onSelected: selected ? null : (_) => onSwitchWorkspace!(ws),
                );
              }).toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }
}

/// Consistent section heading with optional subtitle and trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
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
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.xs),
          trailing!,
        ],
      ],
    );
  }
}
