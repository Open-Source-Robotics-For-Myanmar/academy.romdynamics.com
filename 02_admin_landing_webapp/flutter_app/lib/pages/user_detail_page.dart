// Full account view for an administrator: profile, purchases, wallet, audits.

import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../time_format.dart';
import '../widgets.dart';

class UserDetailPage extends StatefulWidget {
  const UserDetailPage({
    super.key,
    required this.api,
    required this.userId,
    required this.email,
  });

  final AdminApiService api;
  final String userId;
  final String email;

  @override
  State<UserDetailPage> createState() => _UserDetailPageState();
}

class _UserDetailPageState extends State<UserDetailPage> {
  UserDetail? _detail;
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
      final detail = await widget.api.userDetail(widget.userId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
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
    final detail = _detail;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.email.isEmpty ? 'User details' : widget.email),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_outlined),
          ),
        ],
      ),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: AdminPage(
                child: StatePane(
                  busy: false,
                  error: _error,
                  onRetry: _load,
                  child: detail == null
                      ? const SizedBox.shrink()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _profile(context, detail),
                            const SizedBox(height: AdminSpace.md),
                            _courses(context, detail),
                            const SizedBox(height: AdminSpace.md),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final width =
                                    constraints.maxWidth >
                                        800 * AdminBreakpoints.scale(context)
                                    ? (constraints.maxWidth - AdminSpace.md) / 2
                                    : constraints.maxWidth;
                                return Wrap(
                                  spacing: AdminSpace.md,
                                  runSpacing: AdminSpace.md,
                                  children: <Widget>[
                                    SizedBox(
                                      width: width,
                                      child: _events(
                                        context,
                                        'Login history',
                                        detail.logins,
                                      ),
                                    ),
                                    SizedBox(
                                      width: width,
                                      child: _events(
                                        context,
                                        'Profile changes',
                                        detail.changes,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                ),
              ),
            ),
    );
  }

  Widget _profile(BuildContext context, UserDetail user) {
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.person_outline,
                size: 40,
                color: AdminColors.seed,
              ),
              const SizedBox(width: AdminSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      user.fullName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(user.email),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AdminSpace.md),
          Wrap(
            spacing: AdminSpace.sm,
            runSpacing: AdminSpace.sm,
            children: <Widget>[
              StatusChip(
                label: user.role,
                color: user.role == 'ADMIN'
                    ? AdminColors.seed
                    : Colors.blueGrey,
              ),
              StatusChip(
                label: user.locked ? 'Locked' : 'Active',
                color: user.locked ? AdminColors.danger : AdminColors.success,
              ),
              StatusChip(
                label: user.approved ? 'Approved' : 'Pending',
                color: user.approved
                    ? AdminColors.success
                    : AdminColors.warning,
              ),
              StatusChip(
                label: '${user.activeSessions} session(s)',
                color: AdminColors.seed,
              ),
            ],
          ),
          const SizedBox(height: AdminSpace.md),
          Text('Phone: ${user.phoneNumber ?? '—'}'),
          Text('Country: ${user.country ?? '—'}'),
          Text('Education / career: ${user.educationOrCareer ?? '—'}'),
          Text('Joined: ${localDateTime(user.createdAt)}'),
          Text(
            'Wallet: ${user.walletBalance.toStringAsFixed(2)} PCD '
            '(${user.walletCredits} credits)',
          ),
        ],
      ),
    );
  }

  Widget _courses(BuildContext context, UserDetail user) {
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Courses and payments (${user.courses.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AdminSpace.sm),
          if (user.courses.isEmpty)
            const Text('No purchased courses yet.')
          else
            for (final course in user.courses)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AdminSpace.sm),
                child: AdminActionRow(
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.title.isEmpty ? course.slug : course.title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(
                        '${course.amountMmk} MMK · ${course.pcd.toStringAsFixed(2)} PCD · ${course.transactionId ?? '—'}',
                      ),
                    ],
                  ),
                  actions: StatusChip(
                    label: course.status,
                    color: course.status == 'APPROVED'
                        ? AdminColors.success
                        : course.status == 'REJECTED'
                        ? AdminColors.danger
                        : AdminColors.warning,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _events(BuildContext context, String title, List<UserEvent> events) {
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AdminSpace.sm),
          if (events.isEmpty)
            const Text('No records yet.')
          else
            for (final event in events.take(25))
              ListTile(
                dense: true,
                title: Text(event.label),
                contentPadding: EdgeInsets.zero,
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.detail),
                    Text(
                      localDateTime(event.at),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
