import 'dart:async';

import 'package:flutter/material.dart';

import 'api_service.dart';
import 'design_system.dart';
import 'models.dart';
import 'time_format.dart';

class MyLearningSection extends StatefulWidget {
  const MyLearningSection({
    super.key,
    required this.token,
    required this.courses,
    required this.onOpen,
    required this.onOwnedSlugs,
    required this.onOwnershipError,
    required this.onBrowse,
  });

  final String token;
  final List<Course> courses;
  final ValueChanged<Course> onOpen;
  final ValueChanged<Set<String>> onOwnedSlugs;
  final VoidCallback onOwnershipError;
  final VoidCallback onBrowse;

  @override
  State<MyLearningSection> createState() => _MyLearningSectionState();
}

class _MyLearningSectionState extends State<MyLearningSection> {
  bool _busy = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _pending = const [];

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
      final response = await PortalApi(widget.token)
          .request('/wallet/learning');
      final raw = response['items'];
      final rawPending = response['pending'];
      final items = raw is List
          ? raw.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : <Map<String, dynamic>>[];
      final pending = rawPending is List
          ? rawPending.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _items = items;
        _pending = pending;
        _busy = false;
      });
      widget.onOwnedSlugs(
        {
          ...items.map((item) => item['slug']?.toString() ?? ''),
          ...pending.map((item) => item['slug']?.toString() ?? ''),
        }..remove(''),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _busy = false;
      });
      widget.onOwnershipError();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.school_rounded,
                  color: theme.colorScheme.primary,
                  size: 30,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'My Learning',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_items.isNotEmpty)
                  Chip(
                    label: Text('${_items.length}'),
                    visualDensity: VisualDensity.compact,
                  ),
                IconButton(
                  tooltip: 'Refresh My Learning',
                  onPressed: _busy ? null : _load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (_busy)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: CircularProgressIndicator(),
            ),
          )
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
        else if (_items.isEmpty && _pending.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'You haven’t purchased a course yet.',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Browse the catalogue and choose a course to get started.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  FilledButton.icon(
                    onPressed: widget.onBrowse,
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text('Browse courses'),
                  ),
                ],
              ),
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_items.isNotEmpty)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth / 2;
                    return Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.md,
                      children: [
                        for (final item in _items)
                          SizedBox(
                            width: constraints.maxWidth < 620
                                ? constraints.maxWidth
                                : width - AppSpacing.sm,
                            child: Card(
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      theme.colorScheme.primaryContainer,
                                  child: Icon(
                                    Icons.play_lesson_outlined,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                                title: Text(
                                  item['title']?.toString() ?? 'Course',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Text(
                                    '${item['total_videos'] ?? 0} lessons · Approved'
                                    '${item['approved_at'] == null ? '' : ' · ${localDateTime(item['approved_at'])}'}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () {
                                  final slug = item['slug']?.toString();
                                  if (slug == null) return;
                                  for (final course in widget.courses) {
                                    if (course.slug == slug) {
                                      widget.onOpen(course);
                                      break;
                                    }
                                  }
                                },
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              if (_pending.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text('Payment in review', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                for (final item in _pending)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.hourglass_top_rounded),
                      title: Text(item['title']?.toString() ?? 'Course'),
                      subtitle: const Text(
                        'Your payment is awaiting approval. This course is hidden from the catalogue while it is in review.',
                      ),
                    ),
                  ),
              ],
            ],
          ),
      ],
    );
  }
}

class StudentNotificationsButton extends StatefulWidget {
  const StudentNotificationsButton({super.key, required this.token});

  final String token;

  @override
  State<StudentNotificationsButton> createState() =>
      _StudentNotificationsButtonState();
}

class _StudentNotificationsButtonState
    extends State<StudentNotificationsButton> {
  Timer? _timer;
  List<Map<String, dynamic>> _items = const [];
  int _unread = 0;
  bool _firstLoad = true;
  bool _popupOpen = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
  }

  @override
  void didUpdateWidget(covariant StudentNotificationsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _firstLoad = true;
      _items = const [];
      _refresh();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final data = await PortalApi(widget.token)
          .request('/wallet/notifications');
      final raw = data['items'];
      final items = raw is List
          ? raw.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : <Map<String, dynamic>>[];
      final unread = items.where((item) => item['read_at'] == null).toList();
      final previousIds = _items.map((item) => item['id']?.toString()).toSet();
      Map<String, dynamic>? newNotice;
      if (!_firstLoad) {
        for (final item in unread) {
          if (!previousIds.contains(item['id']?.toString())) {
            newNotice = item;
            break;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _items = items;
        _unread = data['unread'] is num
            ? (data['unread'] as num).toInt()
            : unread.length;
        _firstLoad = false;
      });
      if (newNotice != null) _showPopup(newNotice);
    } on ApiException {
      // Notification polling is best-effort; do not interrupt course browsing.
    }
  }

  Future<void> _showPopup(Map<String, dynamic> item) async {
    if (!mounted || _popupOpen) return;
    _popupOpen = true;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.notifications_active_outlined),
        title: Text(item['title']?.toString() ?? 'Payment update'),
        content: Text(item['message']?.toString() ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () async {
              await _markRead(item['id']?.toString() ?? '');
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Got it'),
          ),
        ],
      ),
    );
    _popupOpen = false;
  }

  Future<void> _markRead(String id) async {
    if (id.isEmpty) return;
    try {
      await PortalApi(widget.token).request(
        '/wallet/notifications/${Uri.encodeComponent(id)}/read',
        method: 'POST',
        body: const {},
      );
      await _refresh();
    } on ApiException {
      // Leave the notification unread if the update cannot be confirmed.
    }
  }

  Future<void> _openInbox() async {
    await _refresh();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Expanded(child: Text('Notifications')),
            if (_unread > 0)
              TextButton(
                onPressed: () async {
                  try {
                    await PortalApi(widget.token).request(
                      '/wallet/notifications/read-all',
                      method: 'POST',
                      body: const {},
                    );
                    await _refresh();
                  } on ApiException {
                    // Keep the existing unread count.
                  }
                },
                child: const Text('Mark all read'),
              ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: _items.isEmpty
              ? const Text('No notifications yet.')
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final item in _items)
                      ListTile(
                        leading: Icon(
                          item['read_at'] == null
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_none_outlined,
                        ),
                        title: Text(item['title']?.toString() ?? ''),
                        subtitle: Text(
                          '${item['message'] ?? ''}\n${localDateTime(item['created_at'])}',
                        ),
                        isThreeLine: true,
                        onTap: item['read_at'] == null
                            ? () => _markRead(item['id']?.toString() ?? '')
                            : null,
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _unread == 0 ? 'Notifications' : '$_unread unread notifications',
      onPressed: _openInbox,
      icon: Badge(
        isLabelVisible: _unread > 0,
        label: Text(_unread > 99 ? '99+' : '$_unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}
