// Email/password sign-up.

import 'package:flutter/material.dart';

import 'auth_controller.dart';
import 'models.dart';
import 'widgets.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _country = TextEditingController();
  final _career = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  bool _redirected = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _country.dispose();
    _career.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = AuthScope.of(context);
    if (auth.isAuthenticated && !_submitting && !_redirected) {
      _redirected = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        _finish();
      });
    }
  }

  void _finish() {
    _redirected = true;
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.popUntil(
        (route) =>
            route.isFirst ||
            (route.settings.name != '/sign-in' &&
                route.settings.name != '/sign-up'),
      );
    } else {
      nav.pushReplacementNamed('/');
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final auth = AuthScope.of(context);
    setState(() => _submitting = true);
    await auth.signUp(
      fullName: _name.text.trim(),
      phone: _phone.text.trim(),
      country: _country.text.trim(),
      career: _career.text.trim(),
      email: _email.text.trim(),
      password: _password.text,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (auth.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Welcome, ${auth.user?.fullName ?? 'student'}')),
      );
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    final busy = _submitting || auth.busy;
    final scheme = Theme.of(context).colorScheme;

    return AuthShell(
      heading: 'Create account',
      subtitle:
          'Create a free student account and start exploring the catalogue.',
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (auth.error != null) ...[
              ErrorBanner(message: auth.error!),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _name,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: const InputDecoration(
                labelText: 'Username',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (value) {
                final name = value?.trim() ?? '';
                if (name.isEmpty) return 'Name is required.';
                if (User.isEmailName(name)) {
                  return 'Choose a username instead of an email address.';
                }
                if (name.length < 2) return 'Enter at least 2 characters.';
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newUsername],
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return 'Email is required.';
                if (!email.contains('@') || !email.contains('.')) {
                  return 'Enter a valid email address.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            for (final (controller, label, icon, limit) in [
              (_phone, 'Phone number', Icons.phone_outlined, 24),
              (_country, 'Country', Icons.public, 100),
              (
                _career,
                'Current education or career',
                Icons.school_outlined,
                200,
              ),
            ]) ...[
              TextFormField(
                controller: controller,
                keyboardType: controller == _phone
                    ? TextInputType.phone
                    : TextInputType.text,
                textInputAction: TextInputAction.next,
                maxLength: limit,
                decoration: InputDecoration(
                  labelText: label,
                  prefixIcon: Icon(icon),
                  counterText: '',
                ),
                validator: (value) {
                  final input = value?.trim() ?? '';
                  if (input.length < 2) return '$label is required.';
                  if (controller == _phone &&
                      !RegExp(r'^\+?[0-9][0-9 ()-]{5,22}$').hasMatch(input)) {
                    return 'Enter a valid phone number.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _password,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                final password = value ?? '';
                if (password.isEmpty) return 'Password is required.';
                if (password.length < 8) return 'Use at least 8 characters.';
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _confirm,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Confirm password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                if ((value ?? '') != _password.text) {
                  return 'Passwords do not match.';
                }
                return null;
              },
              onFieldSubmitted: (_) {
                if (!busy) _submit();
              },
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: busy ? null : _submit,
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.person_add_alt_1_outlined),
              label: Text(busy ? 'Creating account…' : 'Create account'),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 2,
              runSpacing: 4,
              children: [
                Text(
                  'Already have an account?',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => Navigator.of(context).pushNamed('/sign-in'),
                  child: const Text('Sign in'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
