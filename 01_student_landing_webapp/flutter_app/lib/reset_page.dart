import 'package:flutter/material.dart';

import 'auth_controller.dart';
import 'api_service.dart';
import 'widgets.dart';

class ResetPage extends StatefulWidget {
  const ResetPage({super.key, required this.email});
  final String email;
  @override
  State<ResetPage> createState() => _ResetPageState();
}

class _ResetPageState extends State<ResetPage> {
  late final _email = TextEditingController(text: widget.email);
  final _old = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _old.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthScope.of(context)
          .resetPassword(_email.text, _old.text, _next.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password changed. Sign in again.')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _request(String via) async {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Enter your email first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await const PortalApi('').request(
        '/auth/password-help',
        body: {'email': _email.text.trim(), 'contact_via': via},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'If the account exists, your contact request has been recorded.',
          ),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AuthShell(
    heading: 'Change password',
    subtitle:
        'Use your current password. Changing it signs you out on all devices.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (_error != null) ErrorBanner(message: _error!),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email'),
        ),
        TextField(
          controller: _old,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Current password'),
        ),
        TextField(
          controller: _next,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'New password',
            helperText: 'At least 8 characters',
          ),
        ),
        FilledButton(
          onPressed: _busy ? null : _change,
          child: const Text('Change password'),
        ),
        const Divider(),
        const Text(
          'Forgot your password? Enter your email above and request help from the academy.',
        ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: _busy ? null : () => _request('phone'),
              child: const Text('Call me'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _request('email'),
              child: const Text('Email me'),
            ),
          ],
        ),
      ],
    ),
  );
}
