import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../widgets.dart';

class TelegramPage extends StatefulWidget {
  final AdminApiService api;

  const TelegramPage({super.key, required this.api});

  @override
  State<TelegramPage> createState() => _TelegramPageState();
}

class _TelegramPageState extends State<TelegramPage> {
  TelegramStatus? _status;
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
      final status = await widget.api.telegramStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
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
    final status = _status;
    return AdminPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Telegram notifications',
            subtitle: 'Audit log delivery to the admin group and reviewers.',
            onRefresh: _load,
          ),
          const SizedBox(height: AdminSpace.lg),
          StatePane(
            busy: _busy,
            error: _error,
            onRetry: _load,
            child: AdminGrid(
              maxColumns: 2,
              children: [
                AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Delivery',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AdminSpace.sm),
                      StatusChip(
                        label: status == null
                            ? 'Unknown'
                            : status.configured
                            ? 'Configured'
                            : 'Not configured',
                        color: status != null && status.configured
                            ? AdminColors.success
                            : AdminColors.warning,
                      ),
                      const SizedBox(height: AdminSpace.sm),
                      StatusChip(
                        label: status != null && status.reviews
                            ? 'Review buttons enabled'
                            : 'Review buttons disabled',
                        color: status != null && status.reviews
                            ? AdminColors.seed
                            : Colors.blueGrey,
                      ),
                    ],
                  ),
                ),
                AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Destinations',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AdminSpace.sm),
                      Text('Group chat: ${status?.groupChatId ?? '—'}'),
                      const SizedBox(height: AdminSpace.xs),
                      Text(
                        'Reviewers: ${status == null || status.adminChatIds.isEmpty ? '—' : status.adminChatIds.join(', ')}',
                      ),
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
