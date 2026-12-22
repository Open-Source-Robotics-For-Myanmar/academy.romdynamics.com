import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../widgets.dart';

class EmailPage extends StatefulWidget {
  final AdminApiService api;

  const EmailPage({super.key, required this.api});

  @override
  State<EmailPage> createState() => _EmailPageState();
}

class _EmailPageState extends State<EmailPage> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '587');
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _fromEmail = TextEditingController();
  final _fromName = TextEditingController();
  final _replyTo = TextEditingController();
  final _timeout = TextEditingController(text: '15');

  final _to = TextEditingController();
  final _subject = TextEditingController();
  final _message = TextEditingController();

  EmailSettings? _settings;
  String _security = 'starttls';
  bool _busy = true;
  bool _saving = false;
  bool _sending = false;
  bool _obscurePassword = true;
  String? _loadError;
  String? _settingsError;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _username.dispose();
    _password.dispose();
    _fromEmail.dispose();
    _fromName.dispose();
    _replyTo.dispose();
    _timeout.dispose();
    _to.dispose();
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  void _applySettings(EmailSettings settings) {
    _host.text = settings.host;
    _port.text = settings.port.toString();
    _security = const <String>{
      'starttls',
      'ssl',
      'none',
    }.contains(settings.security)
        ? settings.security
        : 'starttls';
    _username.text = settings.username;
    _password.clear();
    _fromEmail.text = settings.fromEmail;
    _fromName.text = settings.fromName;
    _replyTo.text = settings.replyTo;
    _timeout.text = settings.timeoutSeconds.toString();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _loadError = null;
      _settingsError = null;
    });
    try {
      final settings = await widget.api.emailSettings();
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _applySettings(settings);
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _busy = false;
      });
    }
  }

  Future<void> _save() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    final username = _username.text.trim();
    final fromEmail = _fromEmail.text.trim();
    final timeout = int.tryParse(_timeout.text.trim());
    final password = _password.text;
    if (host.isEmpty) {
      setState(() => _settingsError = 'SMTP server host is required.');
      return;
    }
    if (port == null || port < 1 || port > 65535) {
      setState(() => _settingsError = 'Enter a valid SMTP port (1–65535).');
      return;
    }
    if (username.isEmpty) {
      setState(() => _settingsError = 'SMTP username is required.');
      return;
    }
    if (password.isEmpty && _settings?.passwordSet != true) {
      setState(() => _settingsError = 'SMTP password is required.');
      return;
    }
    if (fromEmail.isEmpty || !fromEmail.contains('@')) {
      setState(() => _settingsError = 'Enter a valid sender email address.');
      return;
    }
    if (timeout == null || timeout < 3 || timeout > 120) {
      setState(() => _settingsError = 'Timeout must be between 3 and 120 seconds.');
      return;
    }
    setState(() {
      _saving = true;
      _settingsError = null;
    });
    try {
      final saved = await widget.api.saveEmailSettings(
        host: host,
        port: port,
        security: _security,
        username: username,
        password: password,
        fromEmail: fromEmail,
        fromName: _fromName.text.trim(),
        replyTo: _replyTo.text.trim(),
        timeoutSeconds: timeout,
      );
      if (!mounted) return;
      setState(() {
        _settings = saved;
        _applySettings(saved);
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Email settings saved.')),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _settingsError = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _send() async {
    final to = _to.text.trim();
    final subject = _subject.text.trim();
    final message = _message.text.trim();
    if (to.isEmpty || !to.contains('@')) {
      setState(() => _sendError = 'Enter a valid recipient email address.');
      return;
    }
    if (subject.isEmpty) {
      setState(() => _sendError = 'Subject is required.');
      return;
    }
    if (message.isEmpty) {
      setState(() => _sendError = 'Message is required.');
      return;
    }
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      await widget.api.sendEmail(to: to, subject: subject, message: message);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Email sent to $to.')));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sendError = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _pair(BuildContext context, Widget first, Widget second) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = AdminBreakpoints.scale(context);
        if (constraints.maxWidth < 430 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AdminSpace.md,
            children: <Widget>[first, second],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AdminSpace.md,
          children: <Widget>[
            Expanded(child: first),
            Expanded(child: second),
          ],
        );
      },
    );
  }

  Widget _settingsCard(BuildContext context) {
    final settings = _settings;
    final configured = settings?.configured ?? false;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AdminSpace.md,
        children: <Widget>[
          Row(
            spacing: AdminSpace.sm,
            children: <Widget>[
              Expanded(
                child: Text(
                  'SMTP configuration',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              StatusChip(
                label: configured ? 'Configured' : 'Not configured',
                color: configured ? AdminColors.success : AdminColors.warning,
              ),
            ],
          ),
          Text(
            'MXroute mailbox academy@romdynamics.com. Settings are stored in the private admin database and the password is never returned by the API.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          _pair(
            context,
            TextField(
              controller: _host,
              decoration: const InputDecoration(
                labelText: 'SMTP host',
                hintText: 'MXroute server hostname',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            TextField(
              controller: _port,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'SMTP port',
                hintText: '587 or 465',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
          ),
          DropdownButtonFormField<String>(
            key: ValueKey<String>(_security),
            initialValue: _security,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Encryption',
              border: OutlineInputBorder(),
            ),
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem(
                value: 'starttls',
                child: Text('STARTTLS (usually port 587)'),
              ),
              DropdownMenuItem(
                value: 'ssl',
                child: Text('SSL/TLS (usually port 465)'),
              ),
              DropdownMenuItem(value: 'none', child: Text('None')),
            ],
            onChanged: _saving
                ? null
                : (value) {
                    if (value == null) return;
                    setState(() {
                      _security = value;
                      if (value == 'ssl' && _port.text.trim() == '587') {
                        _port.text = '465';
                      } else if (value == 'starttls' &&
                          _port.text.trim() == '465') {
                        _port.text = '587';
                      }
                    });
                  },
          ),
          _pair(
            context,
            TextField(
              controller: _username,
              decoration: const InputDecoration(
                labelText: 'SMTP username',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            TextField(
              controller: _password,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: 'SMTP password',
                hintText: settings?.passwordSet == true
                    ? 'Leave blank to keep saved password'
                    : 'MXroute mailbox password',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  onPressed: () => setState(
                    () => _obscurePassword = !_obscurePassword,
                  ),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              textInputAction: TextInputAction.next,
            ),
          ),
          _pair(
            context,
            TextField(
              controller: _fromEmail,
              decoration: const InputDecoration(
                labelText: 'From email',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            TextField(
              controller: _fromName,
              decoration: const InputDecoration(
                labelText: 'From name',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
          ),
          _pair(
            context,
            TextField(
              controller: _replyTo,
              decoration: const InputDecoration(
                labelText: 'Reply-to (optional)',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            TextField(
              controller: _timeout,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Timeout (seconds)',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (_settingsError != null)
            Text(
              _settingsError!,
              style: const TextStyle(color: AdminColors.danger),
            ),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_saving ? 'Saving…' : 'Save SMTP settings'),
          ),
        ],
      ),
    );
  }

  Widget _sendCard(BuildContext context) {
    final settings = _settings;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AdminSpace.md,
        children: <Widget>[
          Text(
            'Send email',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            settings == null || settings.fromEmail.isEmpty
                ? 'The sender account is not loaded yet.'
                : 'Send from ${settings.fromName.isEmpty ? settings.fromEmail : '${settings.fromName} <${settings.fromEmail}>'}.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          TextField(
            controller: _to,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'To',
              hintText: 'recipient@example.com',
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
          ),
          TextField(
            controller: _subject,
            decoration: const InputDecoration(
              labelText: 'Subject',
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
          ),
          TextField(
            controller: _message,
            minLines: 8,
            maxLines: 16,
            decoration: const InputDecoration(
              labelText: 'Message',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          if (_sendError != null)
            Text(
              _sendError!,
              style: const TextStyle(color: AdminColors.danger),
            ),
          FilledButton.icon(
            onPressed: _sending ? null : _send,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_outlined),
            label: Text(_sending ? 'Sending…' : 'Send email'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      maxWidth: 1240,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Email',
            subtitle:
                'Configure the MXroute mailbox and send email from the admin console.',
            onRefresh: _busy ? null : _load,
          ),
          const SizedBox(height: AdminSpace.lg),
          StatePane(
            busy: _busy,
            error: _loadError,
            onRetry: _load,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = AdminBreakpoints.scale(context);
                final wide = constraints.maxWidth >= 900 * scale;
                final settings = _settingsCard(context);
                final send = _sendCard(context);
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AdminSpace.lg,
                    children: <Widget>[
                      Expanded(child: settings),
                      Expanded(child: send),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AdminSpace.lg,
                  children: <Widget>[settings, send],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
