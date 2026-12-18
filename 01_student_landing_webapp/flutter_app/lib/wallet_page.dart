import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'api_service.dart';
import 'auth_controller.dart';
import 'design_system.dart';
import 'time_format.dart';
import 'widgets.dart';

class WalletPage extends StatelessWidget {
  const WalletPage({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: SafeArea(
        child: auth.restoring
            ? const Center(child: CircularProgressIndicator())
            : auth.isAuthenticated
            ? _Wallet(
                key: ValueKey(auth.user!.id),
                api: PortalApi(auth.accessToken!),
                admin: auth.user!.role == 'ADMIN',
              )
            : Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 20,
                    children: [
                      const _Coin(),
                      Text(
                        'Premium Credit Dingar (PCD)',
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const Text(
                        'Sign in to see your balance and payment history.',
                        textAlign: TextAlign.center,
                      ),
                      FilledButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, '/sign-in'),
                        child: const Text('Sign in'),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _Coin extends StatelessWidget {
  const _Coin();
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: AppMotion.duration(context, 950),
    curve: Curves.easeOutCubic,
    tween: Tween(begin: 0, end: 1),
    builder: (context, value, child) => Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, .001)
        ..rotateY((1 - value) * 2 * math.pi),
      child: child,
    ),
    child: Container(
      width: 90,
      height: 90,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfffff1ac), AppColors.amber, Color(0xffe99222)],
        ),
        border: Border.all(color: const Color(0xffffdf83), width: 5),
        boxShadow: const [
          BoxShadow(color: Color(0xffb87310), offset: Offset(0, 5)),
        ],
      ),
      child: const Text(
        'PCD',
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w900,
          color: Color(0xff6e4005),
        ),
      ),
    ),
  );
}

class _Wallet extends StatefulWidget {
  const _Wallet({super.key, required this.api, required this.admin});
  final PortalApi api;
  final bool admin;
  @override
  State<_Wallet> createState() => _WalletState();
}

typedef _WalletData = List<Map<String, dynamic>>;

class _WalletState extends State<_Wallet> {
  late Future<_WalletData> _data = _load();
  final _rate = TextEditingController();
  bool _busy = false;
  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  Future<_WalletData> _load() => Future.wait([
    widget.api.request('/wallet/'),
    widget.api.request('/pcd/rate'),
    if (widget.admin) widget.api.request('/payments/pending'),
  ]);

  Future<void> _refresh() async {
    setState(() => _data = _load());
    try {
      await _data;
    } catch (_) {
      /* FutureBuilder displays the error. */
    }
  }

  Future<void> _action(
    String path,
    Map<String, dynamic> body, {
    String method = 'POST',
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.request(path, body: body, method: method);
      if (mounted) {
        _rate.clear();
        await _refresh();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(Map<String, dynamic> item) async {
    final image = widget.api.image('/payments/${item["id"]}/receipt');
    final answer = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Verify transfer'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 460,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(item['course_title']),
                Text(
                  'Student #${item["user_id"]} · ${money(item["amount_mmk"])} · ${pcdValue(item["pcd"])} PCD',
                ),
                SelectableText('Transaction ${item["transaction_id"]}'),
                FutureBuilder<Uint8List>(
                  future: image,
                  builder: (context, snap) => snap.hasData
                      ? Image.memory(snap.data!)
                      : Text(
                          snap.hasError
                              ? 'Receipt unavailable'
                              : 'Loading receipt…',
                        ),
                ),
                const Text(
                  'Check the transaction in your bank records before approving.',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, 'REJECTED'),
            child: const Text('Reject'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'APPROVED'),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (answer != null && mounted) {
      await _action('/wallet/reviews/${item["id"]}', {'decision': answer});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FutureBuilder<_WalletData>(
                future: _data,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Column(
                      spacing: 12,
                      children: [
                        ErrorBanner(message: snapshot.error.toString()),
                        OutlinedButton(
                          onPressed: _refresh,
                          child: const Text('Retry'),
                        ),
                        if (snapshot.error is ApiException &&
                            (snapshot.error as ApiException).statusCode == 401)
                          TextButton(
                            onPressed: AuthScope.of(context).signOut,
                            child: const Text('Sign out'),
                          ),
                      ],
                    );
                  }
                  if (!snapshot.hasData) {
                    return const LoadingState(message: 'Loading wallet…');
                  }
                  final data = snapshot.data!;
                  final wallet = data.first;
                  final rate = data[1]['rate'];
                  final history = wallet['transactions'] as List;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadii.lg),
                          gradient: const LinearGradient(
                            colors: [Color(0xff102c5b), AppColors.seed],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 20,
                            spacing: 16,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 10,
                                children: [
                                  const Text(
                                    'Premium Credit Dingar',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${pcdValue(wallet["balance"])} PCD',
                                    style: theme.textTheme.headlineLarge
                                        ?.copyWith(color: Colors.white),
                                  ),
                                  if (rate != null)
                                    Text(
                                      '1 PCD = ${pcdValue(rate["mmk_per_pcd"])} MMK',
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                ],
                              ),
                              const _Coin(),
                            ],
                          ),
                        ),
                      ),
                      if (widget.admin) ...[
                        Text(
                          'Payment reviews',
                          style: theme.textTheme.titleLarge,
                        ),
                        for (final item in data[2]['items'])
                          Card(
                            child: ListTile(
                              title: Text(item['course_title']),
                              subtitle: Text(
                                '${item["transaction_id"]} · ${money(item["amount_mmk"])}',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: _busy ? null : () => _review(item),
                            ),
                          ),
                        if (data[2]['items'].isEmpty)
                          const Text('No payments awaiting approval.'),
                        TextField(
                          controller: _rate,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'New MMK rate for 1 PCD',
                          ),
                        ),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _action('/pcd/rate', {
                                  'mmk_per_pcd': _rate.text.trim(),
                                }, method: 'PUT'),
                          child: const Text('Set rate for new purchases'),
                        ),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Payment history',
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Refresh wallet',
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                      if (history.isEmpty)
                        const EmptyState(
                          title: 'No payments yet',
                          message: 'Choose a course to get started. Approved transfers add PCD to your balance.',
                        ),
                      for (final row in history)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Text(
                                  row['course_title'],
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  '${localDateTime(row["submitted_at"])} · ${money(row["amount_mmk"])}',
                                ),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      row['status'],
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: switch (row['status']) {
                                              'APPROVED' => AppColors.mint,
                                              'REJECTED' =>
                                                theme.colorScheme.error,
                                              _ => theme.colorScheme.primary,
                                            },
                                          ),
                                    ),
                                    if (row['credited'] != null)
                                      Text('+${pcdValue(row["credited"])} PCD'),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
