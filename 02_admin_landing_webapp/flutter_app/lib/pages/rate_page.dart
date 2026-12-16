import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../widgets.dart';

class RatePage extends StatefulWidget {
  final AdminApiService api;

  const RatePage({super.key, required this.api});

  @override
  State<RatePage> createState() => _RatePageState();
}

class _RatePageState extends State<RatePage> {
  final _value = TextEditingController();
  RateInfo? _rate;
  bool _busy = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _value.dispose();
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
      final rate = await widget.api.rate();
      if (!mounted) return;
      setState(() {
        _rate = rate;
        _value.text = rate.mmkPerPcd.toStringAsFixed(2);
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

  Future<void> _save() async {
    final parsed = double.tryParse(_value.text.trim());
    if (parsed == null || parsed <= 0) {
      setState(() => _error = 'Enter a positive MMK amount.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.setRate(parsed);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Rate updated.')));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AdminSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Premium Credit Dingar rate',
            subtitle: 'Set how many MMK one PCD is worth.',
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
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AdminCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      _rate == null
                          ? 'Current rate unavailable'
                          : 'Current: 1 PCD = ${_rate!.mmkPerPcd.toStringAsFixed(2)} MMK',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AdminSpace.md),
                    TextField(
                      controller: _value,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,4}')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'MMK per PCD',
                        prefixText: 'MMK ',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: AdminSpace.md),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving…' : 'Save rate'),
                    ),
                    const SizedBox(height: AdminSpace.sm),
                    const Text(
                      'Saving requires the dedicated admin authentication '
                      'service (11_admin_authentication), which is part of '
                      'the next backend milestone.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
