// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../tokens.dart';

/// Primary CTA button with built-in loading indicator and accessible 48dp target.
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return FilledButton(
        onPressed: null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      );
    }

    if (icon != null) {
      return FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      );
    }
    return FilledButton(
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

/// Secondary outlined button with accessible 48dp minimum target.
class AppSecondaryButton extends StatelessWidget {
  const AppSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (icon != null) {
      return OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

/// Responsive search input + action button + optional filter chip bar.
/// Stacks cleanly on narrow screens or large text scaling to prevent overflow.
class SearchAndFilterBar extends StatelessWidget {
  const SearchAndFilterBar({
    super.key,
    required this.controller,
    required this.labelText,
    required this.actionLabel,
    required this.onSubmit,
    this.fieldKey,
    this.buttonKey,
    this.isLoading = false,
    this.filters = const [],
    this.selectedFilter,
    this.onFilterSelected,
    this.errorText,
  });

  final TextEditingController controller;
  final String labelText;
  final String actionLabel;
  final ValueChanged<String> onSubmit;
  final Key? fieldKey;
  final Key? buttonKey;
  final bool isLoading;
  final List<String> filters;
  final String? selectedFilter;
  final ValueChanged<String>? onFilterSelected;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1.0);
            final stackVertically =
                constraints.maxWidth < 380 || textScale >= 1.5;

            final textField = TextField(
              key: fieldKey,
              controller: controller,
              decoration: InputDecoration(
                labelText: labelText,
                prefixIcon: const Icon(Icons.search),
                isDense: true,
              ),
              onSubmitted: onSubmit,
            );

            final actionButton = FilledButton.tonal(
              key: buttonKey,
              onPressed: isLoading ? null : () => onSubmit(controller.text),
              child: Text(actionLabel),
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stackVertically) ...[
                  textField,
                  const SizedBox(height: AppSpacing.xs),
                  actionButton,
                ] else
                  Row(
                    children: [
                      Expanded(child: textField),
                      const SizedBox(width: AppSpacing.xs),
                      actionButton,
                    ],
                  ),
                if (filters.isNotEmpty && onFilterSelected != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: filters.map((filter) {
                      return ChoiceChip(
                        label: Text(filter),
                        selected: selectedFilter == filter,
                        onSelected: (_) => onFilterSelected!(filter),
                      );
                    }).toList(growable: false),
                  ),
                ],
                if (errorText != null && errorText!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    errorText!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: semantic.error,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
