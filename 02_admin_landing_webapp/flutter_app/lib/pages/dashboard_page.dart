import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../widgets.dart';

class DashboardPage extends StatefulWidget {
  final AdminApiService api;
  final void Function(int, String) onNavigate;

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
    return AdminPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Overview',
            subtitle: 'Accounts, payments and platform settings at a glance.',
            onRefresh: _load,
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
      _Metric(
        'Active',
        _summary.activeUsers,
        Icons.verified_user_outlined,
        1,
        'active',
      ),
      _Metric(
        'Signed in now',
        _summary.activeSessions,
        Icons.sensors_outlined,
        1,
      ),
      _Metric('Locked', _summary.lockedUsers, Icons.lock_outline, 1, 'locked'),
      _Metric(
        'Pending payments',
        _summary.pendingPayments,
        Icons.pending_actions_outlined,
        2,
        'PENDING',
      ),
      _Metric(
        'Approved payments',
        _summary.approvedPayments,
        Icons.check_circle_outline,
        2,
        'APPROVED',
      ),
    ];

    final rate = _rate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AdminSpace.lg,
      children: [
        AdminGrid(
          maxColumns: 3,
          minCardWidth: 136,
          children: [
            for (final metric in metrics)
              _MetricCard(
                metric: metric,
                onTap: () => widget.onNavigate(metric.section, metric.filter),
              ),
          ],
        ),
        AdminCard(
          child: AdminActionRow(
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Premium Credit Dingar',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AdminSpace.xs),
                Text(
                  rate == null
                      ? 'Rate unavailable'
                      : '1 PCD = ${rate.mmkPerPcd.toStringAsFixed(2)} MMK',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            actions: TextButton.icon(
              onPressed: () => widget.onNavigate(3, 'all'),
              icon: const Icon(Icons.tune_outlined),
              label: const Text('Manage rate'),
            ),
          ),
        ),
      ],
    );
  }
}

class _Metric {
  final String label;
  final int value;
  final IconData icon;
  final int section;
  final String filter;

  const _Metric(
    this.label,
    this.value,
    this.icon,
    this.section, [
    this.filter = 'all',
  ]);
}

class _MetricCard extends StatelessWidget {
  final _Metric metric;
  final VoidCallback onTap;

  const _MetricCard({required this.metric, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = Text('${metric.value}', style: theme.textTheme.headlineSmall);
    final label = Text(metric.label, style: theme.textTheme.bodyMedium);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AdminSpace.xs,
            children: [
              Row(
                spacing: AdminSpace.sm,
                children: [
                  Icon(metric.icon, color: AdminColors.seed),
                  Expanded(child: value),
                ],
              ),
              label,
            ],
          ),
        ),
      ),
    );
  }
}
