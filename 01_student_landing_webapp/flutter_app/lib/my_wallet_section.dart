import 'package:flutter/material.dart';

import 'api_service.dart';
import 'design_system.dart';
import 'time_format.dart';
import 'widgets.dart';

class MyWalletSection extends StatefulWidget {
  const MyWalletSection({
    super.key,
    required this.token,
    this.onBalance,
    this.refresh = 0,
  });
  final int refresh;
  final ValueChanged<String?>? onBalance;

  final String? token;

  @override
  State<MyWalletSection> createState() => _MyWalletSectionState();
}

class _MyWalletSectionState extends State<MyWalletSection> {
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _wallet;
  Map<String, dynamic>? _rate;

  @override
  void initState() {
    super.initState();
    if (widget.token != null) _load();
  }

  @override
  void didUpdateWidget(covariant MyWalletSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _wallet = null;
      _rate = null;
      _error = null;
      _busy = false;
    }
    if (oldWidget.token != widget.token ||
        oldWidget.refresh != widget.refresh) {
      _load();
    }
  }

  Future<void> _load() async {
    final refresh = widget.refresh;
    final token = widget.token;
    if (token == null || token.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var balanceLoaded = false;
    try {
      final api = PortalApi(token);
      final wallet = await api.request('/wallet/');
      if (!mounted || token != widget.token || refresh != widget.refresh) {
        return;
      }
      if (wallet['balance'] == null) {
        throw const ApiException('Unable to read your balance.');
      }
      setState(() {
        _wallet = wallet;
        _rate = null;
      });
      balanceLoaded = true;
      widget.onBalance?.call('${pcdValue(wallet['balance'])} PCD');
      // A rate outage should never hide a student's available credits.
      final result = await api.request('/pcd/rate');
      if (!mounted || token != widget.token || refresh != widget.refresh) {
        return;
      }
      setState(() {
        final rate = result['rate'];
        _rate = rate is Map ? Map<String, dynamic>.from(rate) : null;
        _busy = false;
      });
    } on ApiException catch (error) {
      if (!mounted || token != widget.token || refresh != widget.refresh) {
        return;
      }
      if (!balanceLoaded) widget.onBalance?.call(null);
      setState(() {
        if (!balanceLoaded) _wallet = null;
        _error = error.message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.token == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('My Wallet', style: theme.textTheme.titleLarge),
                  const Text(
                    'Sign in to see your PCD balance and wallet history.',
                  ),
                ],
              ),
              FilledButton(
                onPressed: () => Navigator.pushNamed(context, '/sign-in'),
                child: const Text('Sign in'),
              ),
            ],
          ),
        ),
      );
    }
    final transactions = (_wallet?['transactions'] as List? ?? const [])
        .whereType<Map>();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xff102c5b), AppColors.seed],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'My Wallet',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh wallet',
                      onPressed: _busy ? null : _load,
                      icon: const Icon(
                        Icons.refresh_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(_error!, style: const TextStyle(color: Colors.white)),
                if (_wallet != null)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.xs,
                    children: [
                      Text(
                        '${pcdValue(_wallet!['balance'] ?? 0)} PCD',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (_rate != null)
                        Text(
                          '1 PCD = ${pcdValue(_rate!['mmk_per_pcd'])} MMK',
                          style: const TextStyle(color: Colors.white),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (_wallet != null)
            ExpansionTile(
              title: const Text('Recent wallet activity'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (transactions.isEmpty)
                  const Text('No wallet transactions yet.'),
                for (final item in transactions) ...[
                  const Divider(),
                  Text(
                    item['course_title']?.toString() ?? 'Course',
                    style: theme.textTheme.titleMedium,
                  ),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(item['status']?.toString() ?? ''),
                      if (item['credited'] != null)
                        Text(
                          '+${pcdValue(item['credited'])} PCD',
                          style: const TextStyle(color: AppColors.mint),
                        ),
                      Text(
                        localDateTime(item['submitted_at']),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
