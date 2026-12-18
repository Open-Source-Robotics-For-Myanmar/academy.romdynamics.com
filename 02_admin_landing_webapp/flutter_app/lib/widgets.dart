import 'package:flutter/material.dart';

import 'design_system.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.child, this.maxWidth = 1360});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final inset = constraints.maxWidth < 600 ? 16.0 : 24.0;
        return SingleChildScrollView(
          padding: EdgeInsets.all(inset),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Keep actions beside their content only when both have room.
class AdminActionRow extends StatelessWidget {
  const AdminActionRow({
    super.key,
    required this.content,
    required this.actions,
    this.breakpoint = 640,
  });
  final Widget content;
  final Widget actions;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <
            breakpoint * AdminBreakpoints.scale(context)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AdminSpace.sm,
            children: [content, actions],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: AdminSpace.md,
          children: [
            Expanded(child: content),
            Flexible(child: actions),
          ],
        );
      },
    );
  }
}

class AdminGrid extends StatelessWidget {
  const AdminGrid({
    super.key,
    required this.children,
    this.maxColumns = 4,
    this.minCardWidth,
  });
  final double? minCardWidth;
  final List<Widget> children;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = AdminBreakpoints.scale(context);
        final columns = minCardWidth != null
            ? ((constraints.maxWidth + AdminSpace.md) /
                      (minCardWidth! * scale + AdminSpace.md))
                  .floor()
                  .clamp(1, maxColumns)
            : AdminBreakpoints.columns(
                constraints.maxWidth,
                scale,
              ).clamp(1, maxColumns);
        return Column(
          spacing: AdminSpace.md,
          children: [
            for (int i = 0; i < children.length; i += columns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AdminSpace.md,
                  children: [
                    for (int j = i; j < i + columns; j++)
                      Expanded(
                        child: j < children.length
                            ? children[j]
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class PageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? action;
  final VoidCallback? onRefresh;

  const PageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.action,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AdminSpace.xs),
        Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
    if (onRefresh != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final narrow =
              constraints.maxWidth < 560 * AdminBreakpoints.scale(context);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AdminSpace.sm,
            children: [
              Expanded(child: copy),
              if (narrow)
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_outlined),
                )
              else
                OutlinedButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_outlined),
                  label: const Text('Refresh'),
                ),
            ],
          );
        },
      );
    }
    if (action == null) return copy;
    return AdminActionRow(content: copy, actions: action!, breakpoint: 560);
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
