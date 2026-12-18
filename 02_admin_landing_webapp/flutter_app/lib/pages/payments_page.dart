import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../time_format.dart';
import '../widgets.dart';

class PaymentsPage extends StatefulWidget {
  final AdminApiService api;
  final String initialStatus;

  const PaymentsPage({
    super.key,
    required this.api,
    this.initialStatus = 'all',
  });

  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  List<PaymentRecord> _payments = <PaymentRecord>[];
  bool _reviewing = false;
  late String _status = widget.initialStatus;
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
    final verb = decision == 'APPROVED' ? 'Approve' : 'Reject';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('$verb payment?'),
        content: Text(
          [
            payment.user.isEmpty ? payment.id : payment.user,
            if (payment.course.isNotEmpty) payment.course,
            '${payment.amount} MMK',
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(verb),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _reviewing = true);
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
    } finally {
      if (mounted) setState(() => _reviewing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _payments.where(
      (p) => _status == 'all' || p.status == _status,
    );
    return AdminPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Payments',
            subtitle: 'Check the student, course and amount before reviewing a payment.',
            onRefresh: _load,
          ),
          const SizedBox(height: AdminSpace.md),
          Wrap(
            spacing: AdminSpace.sm,
            runSpacing: AdminSpace.xs,
            children: [
              for (final entry in const {
                'all': 'All',
                'PENDING': 'Pending',
                'APPROVED': 'Approved',
                'REJECTED': 'Rejected',
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _status == entry.key,
                  onSelected: (_) => setState(() => _status = entry.key),
                ),
            ],
          ),
          const SizedBox(height: AdminSpace.md),
          StatePane(
            busy: _busy,
            error: _error,
            empty: visible.isEmpty,
            emptyMessage: 'No payments match this filter.',
            onRetry: _load,
            child: AdminGrid(
              children: [
                for (final payment in visible)
                  AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          payment.user.isEmpty ? payment.id : payment.user,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: AdminSpace.xs),
                        if (payment.course.isNotEmpty) Text(payment.course),
                        Text(
                          '${payment.amount} MMK',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (payment.submittedAt.isNotEmpty)
                          Text(
                            localDateTime(payment.submittedAt),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        const SizedBox(height: AdminSpace.sm),
                        StatusChip(
                          label: payment.status,
                          color: payment.status == 'APPROVED'
                              ? AdminColors.success
                              : payment.status == 'REJECTED'
                              ? AdminColors.danger
                              : AdminColors.warning,
                        ),
                        if (payment.status == 'PENDING') ...[
                          const Spacer(),
                          const SizedBox(height: AdminSpace.md),
                          Wrap(
                            spacing: AdminSpace.sm,
                            children: <Widget>[
                              FilledButton(
                                onPressed: _reviewing
                                    ? null
                                    : () => _review(payment, 'APPROVED'),
                                child: const Text('Approve'),
                              ),
                              OutlinedButton(
                                onPressed: _reviewing
                                    ? null
                                    : () => _review(payment, 'REJECTED'),
                                child: const Text('Reject'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
