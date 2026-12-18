import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../widgets.dart';

class PaymentsPage extends StatefulWidget {
  final AdminApiService api;

  const PaymentsPage({super.key, required this.api});

  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  List<PaymentRecord> _payments = <PaymentRecord>[];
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
      final payments = await widget.api.payments();
      if (!mounted) return;
      setState(() {
        _payments = payments;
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

  Future<void> _review(PaymentRecord payment, String decision) async {
    try {
      await widget.api.reviewPayment(payment.id, decision);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Payment $decision.')));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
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
            title: 'Payments',
            subtitle: 'Review submitted receipts and wallet credits.',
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
            empty: _payments.isEmpty,
            emptyMessage: 'No payments to review.',
            onRetry: _load,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1.0);
                final columns = AdminBreakpoints.columns(
                  constraints.maxWidth,
                  scale,
                );
                final width =
                    (constraints.maxWidth - AdminSpace.md * (columns - 1)) /
                    columns;
                return Wrap(
                  spacing: AdminSpace.md,
                  runSpacing: AdminSpace.md,
                  children: <Widget>[
                    for (final payment in _payments)
                      SizedBox(
                        width: width.clamp(0.0, 520.0),
                        child: AdminCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                payment.user.isEmpty
                                    ? payment.id
                                    : payment.user,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: AdminSpace.xs),
                              Text('${payment.amount} MMK'),
                              const SizedBox(height: AdminSpace.sm),
                              StatusChip(
                                label: payment.status,
                                color: payment.status == 'APPROVED'
                                    ? AdminColors.success
                                    : payment.status == 'REJECTED'
                                    ? AdminColors.danger
                                    : AdminColors.warning,
                              ),
                              const SizedBox(height: AdminSpace.md),
                              if (payment.status == 'PENDING')
                                Wrap(
                                  spacing: AdminSpace.sm,
                                  children: <Widget>[
                                    FilledButton(
                                      onPressed: () =>
                                          _review(payment, 'APPROVED'),
                                      child: const Text('Approve'),
                                    ),
                                    OutlinedButton(
                                      onPressed: () =>
                                          _review(payment, 'REJECTED'),
                                      child: const Text('Reject'),
                                    ),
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
        ],
      ),
    );
  }
}
