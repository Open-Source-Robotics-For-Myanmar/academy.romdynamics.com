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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AdminSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Telegram notifications',
            subtitle: 'Audit log delivery to the admin group and reviewers.',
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
            onRetry: _load,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1.0);
                final columns = AdminBreakpoints.columns(constraints.maxWidth, scale);
                final width =
                    (constraints.maxWidth - AdminSpace.md * (columns - 1)) / columns;
                return Wrap(
                  spacing: AdminSpace.md,
                  runSpacing: AdminSpace.md,
                  children: <Widget>[
                    SizedBox(
                      width: width.clamp(260.0, 480.0),
                      child: AdminCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text('Delivery',
                                style: Theme.of(context).textTheme.titleMedium),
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
                    ),
                    SizedBox(
                      width: width.clamp(260.0, 480.0),
                      child: AdminCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text('Destinations',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: AdminSpace.sm),
                            Text('Group chat: ${status?.groupChatId ?? '—'}'),
                            const SizedBox(height: AdminSpace.xs),
                            Text('Reviewers: ${status == null || status.adminChatIds.isEmpty ? '—' : status.adminChatIds.join(', ')}'),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      width: width.clamp(260.0, 640.0),
                      child: const AdminCard(
                        child: Text(
                          'Configuration lives in .env on the server: '
                          'TELEGRAM_BOT_TOKEN, TELEGRAM_GROUP_CHAT_ID and '
                          'comma-separated TELEGRAM_ADMIN_USER_CHAT_ID. '
                          'See 08_telegram_bot_monitoring_api_logs/README.md.',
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
