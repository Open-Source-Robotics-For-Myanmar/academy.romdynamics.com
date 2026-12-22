import 'dart:async';

import 'package:flutter/material.dart';

import 'api_service.dart';
import 'design_system.dart';
import 'models.dart';
import 'time_format.dart';
import 'widgets.dart';

class MyLearningSection extends StatefulWidget {
  const MyLearningSection({
    super.key,
    required this.token,
    required this.courses,
    required this.onOpen,
    required this.onOwnedSlugs,
    required this.onOwnershipError,
    required this.onBrowse,
    this.refresh = 0,
  });

  final String token;
  final List<Course> courses;
  final int refresh;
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

  @override
  void didUpdateWidget(covariant MyLearningSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token ||
        oldWidget.refresh != widget.refresh) {
      _load();
    }
  }

  Future<void> _load() async {
    final request = widget;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await PortalApi(widget.token)
          .request('/wallet/learning');
      List<Map<String, dynamic>> readCourses(Object? raw) {
        if (raw is! List ||
            raw.any(
              (item) =>
                  item is! Map ||
                  item['slug'] is! String ||
                  (item['slug'] as String).trim().isEmpty,
            )) {
          throw const ApiException(
            'Unable to verify your courses. Please retry.',
          );
        }
        return raw
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
      }

      final items = readCourses(response['items']);
      final pending = readCourses(response['pending'] ?? const []);
      final owned = response['owned_slugs'];
      if (!mounted ||
          request.token != widget.token ||
          request.refresh != widget.refresh) {
        return;
      }
      setState(() {
        _items = items;
        _pending = pending;
        _busy = false;
      });
      widget.onOwnedSlugs(
        {
          if (owned is List) ...owned.whereType<String>(),
          ...items.map((item) => item['slug'] as String),
          ...pending.map((item) => item['slug'] as String),
        }..remove(''),
      );
    } on ApiException catch (error) {
      if (!mounted ||
          request.token != widget.token ||
          request.refresh != widget.refresh) {
        return;
      }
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
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: const Icon(Icons.school_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'My Learning',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: AppColors.ink,
                    height: 1.15,
                    letterSpacing: -.6,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            if (!_busy &&
                _items.isNotEmpty &&
                MediaQuery.sizeOf(context).width /
                        AppBreakpoints.readingScale(context) >=
                    480)
              Text(
                '${_items.length} ${_items.length == 1 ? "course" : "courses"}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            IconButton(
              tooltip: 'Refresh My Learning',
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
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
            color: const Color(0xfff2f7ff),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'You haven’t purchased a course yet.',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Choose a course from the catalogue and buy it to start learning.',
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
                    final columns =
                        ((constraints.maxWidth + 16) /
                                (340 * AppBreakpoints.readingScale(context) +
                                    16))
                            .floor()
                            .clamp(1, 3);
                    return Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.md,
                      children: [
                        for (final item in _items)
                          SizedBox(
                            width:
                                (constraints.maxWidth -
                                    AppSpacing.md * (columns - 1)) /
                                columns,
                            child: _LearningCard(
                              key: ValueKey('learning-${item["slug"]}'),
                              item: item,
                              course: widget.courses
                                  .where(
                                    (course) => course.slug == item['slug'],
                                  )
                                  .firstOrNull,
                              onOpen: widget.onOpen,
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

class _LearningCard extends StatelessWidget {
  const _LearningCard({
    super.key,
    required this.item,
    required this.course,
    required this.onOpen,
  });

  final Map<String, dynamic> item;
  final Course? course;
  final ValueChanged<Course> onOpen;

  @override
  Widget build(BuildContext context) {
    // Approved courses still have an outline if removed from the public catalogue.
    final details =
        course ??
        Course.fromJson({
          ...item,
          'outline': {'sections': item['sections']},
        });
    final lessons =
        item['total_videos'] ??
        details.outline.fold<int>(0, (total, node) => total + node.videoCount);
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(details),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CourseCover(course: details, aspectRatio: 2.8),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: AppColors.mint,
                      ),
                      Text(
                        'Enrolled',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: AppColors.mint,
                        ),
                      ),
                      if (lessons != 0)
                        Text(
                          '$lessons ${lessons == 1 ? "lesson" : "lessons"}',
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(details.title, style: theme.textTheme.titleLarge),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Open course',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_forward_rounded,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                    ],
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

class StudentNotificationsButton extends StatefulWidget {
  const StudentNotificationsButton({
    super.key,
    required this.token,
    required this.onUpdate,
  });
  final VoidCallback onUpdate;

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
  bool _inboxOpen = false;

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
      if (newNotice != null) {
        widget.onUpdate();
        if (!_inboxOpen && ModalRoute.isCurrentOf(context) == true) {
          _showPopup(newNotice);
        }
      }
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
        scrollable: true,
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
    if (_inboxOpen) return;
    _inboxOpen = true;
    await _refresh();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          scrollable: true,
          title: const Text('Notifications'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_unread > 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () async {
                        try {
                          await PortalApi(widget.token).request(
                            '/wallet/notifications/read-all',
                            method: 'POST',
                            body: const {},
                          );
                          if (!mounted) return;
                          await _refresh();
                          if (context.mounted) updateDialog(() {});
                        } on ApiException {
                          // Keep the existing unread count.
                        }
                      },
                      child: const Text('Mark all read'),
                    ),
                  ),
                if (_items.isEmpty) const Text('No notifications yet.'),
                for (final item in _items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      item['read_at'] == null
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_none_outlined,
                    ),
                    title: Text(item['title']?.toString() ?? ''),
                    subtitle: Text(
                      '${item['message'] ?? ''}\n${localDateTime(item['created_at'])}',
                    ),
                    onTap: item['read_at'] == null
                        ? () async {
                            await _markRead(item['id']?.toString() ?? '');
                            if (context.mounted) updateDialog(() {});
                          }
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
      ),
    );
    _inboxOpen = false;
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
