import 'package:flutter/material.dart';

import 'design_system.dart';

class PageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? action;

  const PageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AdminSpace.md,
      runSpacing: AdminSpace.sm,
      children: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: AdminSpace.xs),
            Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
        ?action,
      ],
    );
  }
}

class AdminCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const AdminCard({super.key, required this.child, this.padding});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding ?? const EdgeInsets.all(AdminSpace.md),
        child: child,
      ),
    );
  }
}

class StatePane extends StatelessWidget {
  final bool busy;
  final String? error;
  final bool empty;
  final String emptyMessage;
  final VoidCallback onRetry;
  final Widget child;

  const StatePane({
    super.key,
    required this.busy,
    required this.error,
    this.empty = false,
    this.emptyMessage = 'Nothing to show.',
    required this.onRetry,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null) {
      return AdminCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(error!, style: TextStyle(color: AdminColors.danger)),
            const SizedBox(height: AdminSpace.sm),
            FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (empty) {
      return Center(child: Text(emptyMessage));
    }
    return child;
  }
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const StatusChip({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AdminSpace.sm,
        vertical: AdminSpace.xs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AdminSpace.sm),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 12)),
    );
  }
}
