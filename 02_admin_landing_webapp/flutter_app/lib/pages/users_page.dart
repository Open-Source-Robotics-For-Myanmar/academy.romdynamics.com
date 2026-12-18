import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../widgets.dart';
import 'user_detail_page.dart';

class UsersPage extends StatefulWidget {
  final AdminApiService api;
  final String initialStatus;

  const UsersPage({super.key, required this.api, this.initialStatus = 'all'});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final _search = TextEditingController();
  late String _status = widget.initialStatus;
  List<AdminUser> _users = <AdminUser>[];
  bool _busy = true;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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
      final users = await widget.api.users(
        query: _search.text.trim(),
        status: _status,
      );
      if (!mounted) return;
      setState(() {
        _users = users;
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

  Future<void> _act(Future<void> Function() action, String message) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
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
    return AdminPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'User accounts',
            subtitle: 'Sign-ups, login history, lock state and approvals.',
            onRefresh: _load,
          ),
          const SizedBox(height: AdminSpace.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow =
                  constraints.maxWidth < 600 * AdminBreakpoints.scale(context);
              final search = SizedBox(
                width: double.infinity,
                child: TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    labelText: 'Name or email',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                ),
              );
              final status = DropdownButtonFormField<String>(
                initialValue: _status,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Status',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  setState(() => _status = value ?? 'all');
                  _load();
                },
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem(value: 'all', child: Text('All')),
                  DropdownMenuItem(value: 'active', child: Text('Active')),
                  DropdownMenuItem(value: 'locked', child: Text('Locked')),
                  DropdownMenuItem(value: 'pending', child: Text('Pending')),
                ],
              );
              final button = FilledButton.tonal(
                onPressed: _load,
                child: const Text('Search'),
              );
              final controls = Row(
                spacing: AdminSpace.sm,
                children: [
                  Expanded(child: status),
                  button,
                ],
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AdminSpace.md,
                  children: [
                    search,
                    if (constraints.maxWidth <
                        260 * AdminBreakpoints.scale(context)) ...[
                      status,
                      button,
                    ] else
                      controls,
                  ],
                );
              }
              return Row(
                spacing: AdminSpace.md,
                children: [
                  Expanded(child: search),
                  SizedBox(
                    width: 280 * AdminBreakpoints.scale(context),
                    child: controls,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AdminSpace.lg),
          StatePane(
            busy: _busy,
            error: _error,
            empty: _users.isEmpty,
            emptyMessage: 'No accounts match this filter.',
            onRetry: _load,
            child: AdminGrid(
              children: [
                for (final user in _users)
                  AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          user.email.isEmpty ? user.id : user.email,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: AdminSpace.sm),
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
                              color: user.locked
                                  ? AdminColors.danger
                                  : AdminColors.success,
                            ),
                            StatusChip(
                              label: user.approved ? 'Approved' : 'Pending',
                              color: user.approved
                                  ? AdminColors.success
                                  : AdminColors.warning,
                            ),
                          ],
                        ),
                        const SizedBox(height: AdminSpace.md),
                        Wrap(
                          spacing: AdminSpace.sm,
                          runSpacing: AdminSpace.sm,
                          children: <Widget>[
                            OutlinedButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => UserDetailPage(
                                    api: widget.api,
                                    userId: user.id,
                                    email: user.email,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.person_search_outlined),
                              label: const Text('Details'),
                            ),
                            OutlinedButton(
                              onPressed: () => _act(
                                () => widget.api.setUserLocked(
                                  user.id,
                                  !user.locked,
                                ),
                                user.locked
                                    ? 'Account unlocked.'
                                    : 'Account locked.',
                              ),
                              child: Text(user.locked ? 'Unlock' : 'Lock'),
                            ),
                            OutlinedButton(
                              onPressed: () => _act(
                                () => widget.api.setUserApproved(
                                  user.id,
                                  !user.approved,
                                ),
                                user.approved
                                    ? 'Approval revoked.'
                                    : 'Account approved.',
                              ),
                              child: Text(
                                user.approved ? 'Revoke approval' : 'Approve',
                              ),
                            ),
                          ],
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
