import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../widgets.dart';

class DashboardPage extends StatefulWidget {
  final AdminApiService api;
  final ValueChanged<int> onNavigate;

  const DashboardPage({super.key, required this.api, required this.onNavigate});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  AdminSummary _summary = const AdminSummary();
  RateInfo? _rate;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final summary = await widget.api.summary();
      RateInfo? rate;
      try {
        rate = await widget.api.rate();
      } on ApiException {
        // The rate service is optional on the dashboard.
      }
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _rate = rate;
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AdminSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Overview',
            subtitle: 'Accounts, payments and platform settings at a glance.',
            action: OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_outlined),
              label: const Text('Refresh'),
            ),
          ),
          const SizedBox(height: AdminSpace.lg),
          StatePane(
            busy: _busy,
            error: _error,
            emptyMessage: 'No summary available.',
            onRetry: _load,
            child: _content(context),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final metrics = <_Metric>[
      _Metric('Accounts', _summary.users, Icons.people_outline, 1),
      _Metric('Active', _summary.activeUsers, Icons.verified_user_outlined, 1),
      _Metric(
        'Signed in now',
        _summary.activeSessions,
        Icons.sensors_outlined,
        1,
      ),
      _Metric('Locked', _summary.lockedUsers, Icons.lock_outline, 1),
      _Metric(
        'Pending payments',
        _summary.pendingPayments,
        Icons.pending_actions_outlined,
        2,
      ),
      _Metric(
        'Approved',
        _summary.approvedPayments,
        Icons.check_circle_outline,
        2,
      ),
    ];

    final rate = _rate;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1.0);
        final columns = AdminBreakpoints.columns(constraints.maxWidth, scale);
        final cardWidth =
            (constraints.maxWidth - AdminSpace.md * (columns - 1)) / columns;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: AdminSpace.md,
              runSpacing: AdminSpace.md,
              children: <Widget>[
                for (final metric in metrics)
                  SizedBox(
                    width: cardWidth.clamp(0.0, 360.0),
                    child: _MetricCard(
                      metric: metric,
                      onTap: () {
                        widget.onNavigate(metric.section);
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AdminSpace.lg),
            Wrap(
              spacing: AdminSpace.md,
              runSpacing: AdminSpace.md,
              children: <Widget>[
                SizedBox(
                  width: cardWidth.clamp(0.0, 480.0),
                  child: AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Premium Credit Dingar',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: AdminSpace.sm),
                        Text(
                          rate == null
                              ? 'Rate unavailable'
                              : '1 PCD = ${rate.mmkPerPcd.toStringAsFixed(2)} MMK',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: AdminSpace.sm),
                        TextButton.icon(
                          onPressed: () => widget.onNavigate(3),
                          icon: const Icon(Icons.tune_outlined),
                          label: const Text('Manage rate'),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: cardWidth.clamp(0.0, 480.0),
                  child: AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Phase 7 status',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: AdminSpace.sm),
                        const Text(
                          'Admin authentication, management API and the private '
                          'admin database are the next backend milestone. The '
                          'console is ready to consume them under /api/admin/.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Metric {
  final String label;
  final int value;
  final IconData icon;
  final int section;

  const _Metric(this.label, this.value, this.icon, this.section);
}

class _MetricCard extends StatelessWidget {
  final _Metric metric;
  final VoidCallback onTap;

  const _MetricCard({required this.metric, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AdminSpace.radius),
      child: AdminCard(
        child: Row(
          children: <Widget>[
            Icon(metric.icon, color: AdminColors.seed, size: 32),
            const SizedBox(width: AdminSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    metric.label,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text(
                    '${metric.value}',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
