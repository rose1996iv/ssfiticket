// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/design_system/tokens.dart';

/// Accessible SSFI Lucky Draw Hybrid branding header.
class SsfiBrandHeader extends StatelessWidget {
  const SsfiBrandHeader({
    super.key,
    this.subtitle = 'Official Fundraising Lucky Draw Portal',
  });

  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final semantic = AppSemanticColors.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'SSFI Lucky Draw emblem',
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: semantic.navyHeader,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(
                color: semantic.accent.withValues(alpha: 0.65),
                width: 1.5,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.confirmation_number_outlined,
              color: semantic.onNavyHeader,
              size: 32,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'SSFI Lucky Draw',
          style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          subtitle,
          style: textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
