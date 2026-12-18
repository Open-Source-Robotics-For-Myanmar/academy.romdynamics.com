// Phase 10 — student profile with password-confirmed edits and audit trail.

import 'package:flutter/material.dart';

import 'api_service.dart';
import 'auth_controller.dart';
import 'design_system.dart';
import 'models.dart';
import 'profile_icons.dart';
import 'time_format.dart';
import 'widgets.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _form = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _country = TextEditingController();
  final _career = TextEditingController();
  final _newPassword = TextEditingController();

  String? _icon;
  String _visibility = 'PRIVATE';
  List<ProfileChange> _changes = const <ProfileChange>[];
  bool _busy = true;
  String? _error;

  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _load();
  }

  @override
  void dispose() {
    _fullName.dispose();
    _email.dispose();
    _phone.dispose();
    _country.dispose();
    _career.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final token = AuthScope.of(context).accessToken;
    if (token == null || token.isEmpty) {
      setState(() {
        _busy = false;
        _error = 'Sign in to manage your profile.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = PortalApi(token);
      final user = await api.fetchProfile();
      final changes = await api.fetchProfileChanges();
      if (!mounted) return;
      await AuthScope.of(context).applyProfile(user);
      _fullName.text = user.fullName;
      _email.text = user.email;
      _phone.text = user.phoneNumber ?? '';
      _country.text = user.country ?? '';
      _career.text = user.educationOrCareer ?? '';
      setState(() {
        _icon = user.icon;
        _visibility = user.visibility;
        _changes = changes;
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

  Future<String?> _askPassword() async {
    var passwordInput = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        title: const Text('Confirm with your password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'Enter your current password before any profile change is saved.',
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              onChanged: (value) => passwordInput = value,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Current password',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (passwordInput.isNotEmpty) {
                Navigator.of(context).pop(passwordInput);
              }
            },
            child: const Text('Save changes'),
          ),
        ],
      ),
    );
    return result;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final auth = AuthScope.of(context);
    final token = auth.accessToken;
    if (token == null || token.isEmpty) return;

    final user = auth.user;
    final body = <String, dynamic>{};
    if (_fullName.text.trim() != user?.fullName)
      body['full_name'] = _fullName.text.trim();
    if (_email.text.trim().toLowerCase() != user?.email.toLowerCase()) {
      body['email'] = _email.text.trim();
    }
    if (_phone.text.trim() != (user?.phoneNumber ?? ''))
      body['phone_number'] = _phone.text.trim();
    if (_country.text.trim() != (user?.country ?? ''))
      body['country'] = _country.text.trim();
    if (_career.text.trim() != (user?.educationOrCareer ?? '')) {
      body['education_or_career'] = _career.text.trim();
    }
    if (_icon != user?.icon) body['icon'] = _icon;
    if (_visibility != user?.visibility) {
      body['visibility'] = _visibility;
    }
    if (_newPassword.text.isNotEmpty) body['new_password'] = _newPassword.text;

    if (body.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('No changes to save.')));
      return;
    }

    final password = await _askPassword();
    if (password == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final api = PortalApi(token);
      final updated = await api.updateProfile(<String, dynamic>{
        ...body,
        'password': password,
      });
      await auth.applyProfile(updated);
      _changes = await api.fetchProfileChanges();
      _newPassword.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Profile updated.')));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAccount() async {
    final auth = AuthScope.of(context);
    final token = auth.accessToken;
    if (token == null || token.isEmpty) return;

    var passwordInput = '';
    final password = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        title: const Text('Delete account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Your account access will be removed. Course purchases, wallet '
              'balance, and history will be retained. Contact the academy if '
              'you need help with your account.',
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              onChanged: (value) => passwordInput = value,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Current password',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () {
              if (passwordInput.isNotEmpty) {
                Navigator.pop(context, passwordInput);
              }
            },
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (password == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await PortalApi(token).closeAccount(password);
      if (!mounted) return;
      await auth.signOut();
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil('/sign-in', (route) => false);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthScope.of(context).user;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          user?.fullName.isNotEmpty == true ? user!.fullName : 'User profile',
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Reload',
            onPressed: _load,
            icon: const Icon(Icons.refresh_outlined),
          ),
        ],
      ),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width < 600
                    ? AppSpacing.md
                    : AppSpacing.lg,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (_error != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Text(
                              _error!,
                              style: TextStyle(color: AppColors.seed),
                            ),
                          ),
                        ),
                      Card(
                        child: Padding(
                          padding: EdgeInsets.all(
                            MediaQuery.sizeOf(context).width < 600
                                ? AppSpacing.md
                                : AppSpacing.lg,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  if (user != null)
                                    Avatar(user: user, size: 56),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Text(
                                      user?.fullName ?? 'Student',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Choose your profile icon',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Wrap(
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.sm,
                                children: <Widget>[
                                  for (final name in profileIconNames)
                                    ChoiceChip(
                                      label: Icon(iconForName(name), size: 22),
                                      selected: _icon == name,
                                      showCheckmark: false,
                                      onSelected: (_) =>
                                          setState(() => _icon = name),
                                    ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              Form(
                                key: _form,
                                child: Column(
                                  children: <Widget>[
                                    TextFormField(
                                      controller: _fullName,
                                      decoration: const InputDecoration(
                                        labelText: 'Username',
                                        border: OutlineInputBorder(),
                                      ),
                                      validator: (value) =>
                                          (value == null ||
                                              value.trim().length < 2)
                                          ? 'Name must have at least two characters.'
                                          : null,
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    TextFormField(
                                      controller: _email,
                                      decoration: const InputDecoration(
                                        labelText: 'Email',
                                        border: OutlineInputBorder(),
                                      ),
                                      validator: (value) =>
                                          (value == null ||
                                              !value.contains('@'))
                                          ? 'Enter a valid email address.'
                                          : null,
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    TextFormField(
                                      controller: _phone,
                                      decoration: const InputDecoration(
                                        labelText: 'Phone number',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    TextFormField(
                                      controller: _country,
                                      decoration: const InputDecoration(
                                        labelText: 'Country',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    TextFormField(
                                      controller: _career,
                                      decoration: const InputDecoration(
                                        labelText: 'Education or career',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    TextFormField(
                                      controller: _newPassword,
                                      obscureText: true,
                                      decoration: const InputDecoration(
                                        labelText: 'New password',
                                        helperText: 'Leave blank to keep your password.',
                                        helperMaxLines: 3,
                                        border: OutlineInputBorder(),
                                      ),
                                      validator: (value) {
                                        if (value != null &&
                                            value.isNotEmpty &&
                                            value.length < 8) {
                                          return 'Use at least 8 characters.';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: AppSpacing.lg),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        'Profile visibility',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Wrap(
                                        spacing: AppSpacing.sm,
                                        children: [
                                          ChoiceChip(
                                            label: const Text('Private'),
                                            avatar: const Icon(
                                              Icons.lock_outline,
                                              size: 18,
                                            ),
                                            selected: _visibility == 'PRIVATE',
                                            onSelected: (_) => setState(
                                              () => _visibility = 'PRIVATE',
                                            ),
                                          ),
                                          ChoiceChip(
                                            label: const Text('Public'),
                                            avatar: const Icon(
                                              Icons.public_outlined,
                                              size: 18,
                                            ),
                                            selected: _visibility == 'PUBLIC',
                                            onSelected: (_) => setState(
                                              () => _visibility = 'PUBLIC',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        _visibility == 'PUBLIC'
                                            ? 'Your name, country and profile icon may appear in the student directory.'
                                            : 'Only you and administrators can view your profile.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              FilledButton.icon(
                                onPressed: _save,
                                icon: const Icon(Icons.save_outlined),
                                label: const Text('Save changes'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Delete account',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              const Text(
                                'Your course purchases, wallet balance, and learning history will be kept.',
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _deleteAccount,
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Delete account'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Theme.of(context)
                                      .colorScheme
                                      .error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Recent changes',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              if (_changes.isEmpty)
                                const Text('No profile changes recorded yet.')
                              else
                                for (final change in _changes.take(12))
                                  ListTile(
                                    dense: true,
                                    title: Text(change.field),
                                    contentPadding: EdgeInsets.zero,
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${change.oldValue ?? '—'} → ${change.newValue ?? '—'} · ${change.changedBy}',
                                        ),
                                        Text(
                                          localDateTime(change.changedAt),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
