import 'package:flutter/material.dart';

import 'api_service.dart';
import 'design_system.dart';
import 'time_format.dart';
import 'widgets.dart';

class MyWalletSection extends StatefulWidget {
  const MyWalletSection({super.key, required this.token});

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
    if (oldWidget.token != widget.token && widget.token != null) _load();
  }

  Future<void> _load() async {
    final token = widget.token;
    if (token == null || token.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = PortalApi(token);
      final results = await Future.wait([
        api.request('/wallet/'),
        api.request('/pcd/rate'),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0];
        final rate = results[1]['rate'];
        _rate = rate is Map ? Map<String, dynamic>.from(rate) : null;
        _busy = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _busy = false;
      });
    }
  }

  String _pcd(Object? value) {
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed == null) return '0';
    return parsed.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final token = widget.token;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'My Wallet',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh wallet',
              onPressed: _busy || token == null ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (token == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Sign in to see your PCD balance and wallet history.'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pushNamed(context, '/sign-in'),
                    child: const Text('Sign in'),
                  ),
                ],
              ),
            ),
          )
        else if (_busy && _wallet == null)
          const LoadingState(message: 'Loading your wallet…')
        else if (_error != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(child: Text(_error!)),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            ),
          )
        else if (_wallet != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  gradient: LinearGradient(
                    colors: [
                      theme.colorScheme.primary,
                      theme.colorScheme.primary.withValues(alpha: .78),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: AppSpacing.md,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Premium Credit Dingar',
                          style: TextStyle(
                            color: theme.colorScheme.onPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '${_pcd(_wallet!['balance'])} PCD',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: theme.colorScheme.onPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (_rate != null)
                          Text(
                            '1 PCD = ${_pcd(_rate!['mmk_per_pcd'])} MMK',
                            style: TextStyle(color: theme.colorScheme.onPrimary),
                          ),
                      ],
                    ),
                    const Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white, size: 40),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Recent wallet activity',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              ...((_wallet!['transactions'] as List? ?? const [])
                  .take(3)
                  .map((raw) {
                final item = raw is Map
                    ? Map<String, dynamic>.from(raw)
                    : <String, dynamic>{};
                return Card(
                  child: ListTile(
                    leading: Icon(
                      item['status'] == 'APPROVED'
                          ? Icons.check_circle_outline
                          : Icons.hourglass_bottom_rounded,
                      color: item['status'] == 'APPROVED'
                          ? Colors.green
                          : theme.colorScheme.primary,
                    ),
                    title: Text(item['course_title']?.toString() ?? 'Course'),
                    subtitle: Text(
                      '${item['status'] ?? ''} · ${localDateTime(item['submitted_at'])}',
                    ),
                    trailing: item['credited'] == null
                        ? null
                        : Text('+${_pcd(item['credited'])} PCD'),
                  ),
                );
              })),
              if ((_wallet!['transactions'] as List? ?? const []).isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Text('No wallet transactions yet.'),
                ),
            ],
          ),
      ],
    );
  }
}
