import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'api_service.dart';
import 'auth_controller.dart';
import 'design_system.dart';
import 'models.dart';
import 'widgets.dart';

// No named payment route. The checkout exists only for a selected course fee.
Future<void> startPayment(
  BuildContext context,
  Course course,
  int index, {
  VoidCallback? onLearningChanged,
}) async {
  final auth = AuthScope.of(context);
  if (!auth.isAuthenticated) await Navigator.pushNamed(context, '/sign-in');
  if (!context.mounted || !auth.isAuthenticated) return;
  bool learningChanged = false;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => _PaymentPage(
        course: course,
        index: index,
        api: PortalApi(auth.accessToken!),
        onLearningChanged: () {
          learningChanged = true;
          onLearningChanged?.call();
        },
      ),
    ),
  );
  if (learningChanged &&
      context.mounted &&
      ModalRoute.isCurrentOf(context) == true) {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}

class _PaymentPage extends StatefulWidget {
  const _PaymentPage({
    required this.course,
    required this.index,
    required this.api,
    required this.onLearningChanged,
  });
  final Course course;
  final int index;
  final PortalApi api;
  final VoidCallback onLearningChanged;
  @override
  State<_PaymentPage> createState() => _PaymentPageState();
}

typedef _Checkout = ({Map<String, dynamic> quote, List<Uint8List> images});

class _PaymentPageState extends State<_PaymentPage> {
  final _transaction = TextEditingController();
  late Future<_Checkout> _data = _load();
  Uint8List? _proof;
  String? _error;
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _transaction.dispose();
    super.dispose();
  }

  Future<_Checkout> _load() async {
    final quote = await widget.api.request(
      '/payments/checkout',
      body: {'course_slug': widget.course.slug, 'fee_index': widget.index},
    );
    final fee = widget.course.fees[widget.index];
    if (quote['amount_mmk'] != fee.amount ||
        quote['fee']['mode'] != fee.mode ||
        quote['fee']['basis'] != fee.basis) {
      throw const ApiException(
        'Course fees changed. Reload the catalogue and choose a fee again.',
      );
    }
    final images = await Future.wait([
      for (int i = 0; i < 2; i++)
        widget.api.image('/payments/${quote["id"]}/info/$i'),
    ]);
    return (quote: quote, images: images);
  }

  Future<void> _choose() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg'],
      );
      if (file == null) return;
      if ((await file.length() ?? 0) > 5 * 1024 * 1024) {
        throw const ApiException('Choose an image up to 5 MB.');
      }
      final bytes = await file.readAsBytes();
      if (mounted) {
        setState(() {
          _proof = bytes;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _submit(String id) async {
    final reference = _transaction.text.trim();
    if (!RegExp(r'^[A-Za-z0-9._/-]{3,100}$').hasMatch(reference) ||
        _proof == null) {
      setState(
        () => _error =
            'Enter the transaction ID and attach a payment screenshot.',
      );
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await widget.api.request(
        '/payments/$id/submit',
        body: {
          'transaction_id': reference,
          'screenshot': base64Encode(_proof!),
        },
      );
      widget.onLearningChanged();
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Course payment')),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FutureBuilder<_Checkout>(
                  future: _data,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Column(
                        spacing: 16,
                        children: [
                          ErrorBanner(message: snapshot.error.toString()),
                          if (snapshot.error case ApiException(statusCode: 409))
                            FilledButton(
                              onPressed: () {
                                widget.onLearningChanged();
                                Navigator.of(context)
                                    .popUntil((route) => route.isFirst);
                              },
                              child: const Text('Return to dashboard'),
                            )
                          else
                            OutlinedButton(
                              onPressed: () => setState(() => _data = _load()),
                              child: const Text('Retry'),
                            ),
                        ],
                      );
                    }
                    if (!snapshot.hasData) {
                      return const LoadingState(
                        message: 'Checking course fee…',
                      );
                    }
                    final info = snapshot.data!;
                    final quote = info.quote;
                    final fee = widget.course.fees[widget.index];
                    if (_sent) {
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            spacing: 16,
                            children: [
                              const Icon(
                                Icons.task_alt_rounded,
                                color: AppColors.mint,
                                size: 56,
                              ),
                              Text(
                                'Waiting for approval',
                                style: theme.textTheme.headlineSmall,
                              ),
                              Text(
                                '${quote["course_title"]} · ${money(fee.amount)}',
                                textAlign: TextAlign.center,
                              ),
                              const Text(
                                'Your receipt is in review. PCD will appear in your wallet after approval.',
                                textAlign: TextAlign.center,
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.of(context)
                                        .popUntil((route) => route.isFirst),
                                child: const Text('Return to dashboard'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final summary = Card(
                      color: const Color(0xffeef5ff),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            Text(
                              widget.course.category,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: AppColors.seed,
                              ),
                            ),
                            Text(
                              quote['course_title'],
                              style: theme.textTheme.titleLarge,
                            ),
                            Text(widget.course.summary),
                            Text(fee.mode),
                            Text(
                              '${money(fee.amount)} per ${fee.basis}',
                              style: theme.textTheme.titleLarge,
                            ),
                            Text(
                              '${pcdValue(quote["pcd"])} PCD after approval · ${pcdValue(quote["mmk_per_pcd"])} MMK per PCD',
                            ),
                          ],
                        ),
                      ),
                    );
                    final receipt = Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 16,
                          children: [
                            Text(
                              'Submit transfer receipt',
                              style: theme.textTheme.titleLarge,
                            ),
                            TextField(
                              controller: _transaction,
                              enabled: !_busy,
                              maxLength: 100,
                              decoration: const InputDecoration(
                                labelText: 'Transaction ID',
                                counterText: '',
                              ),
                            ),
                            if (_proof != null)
                              Image.memory(
                                _proof!,
                                height: 140,
                                errorBuilder: (_, error, stack) =>
                                    const Text('Invalid image'),
                              ),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _choose,
                              icon: const Icon(Icons.attach_file),
                              label: Text(
                                _proof == null
                                    ? 'Upload screenshot'
                                    : 'Replace screenshot',
                              ),
                            ),
                            const Text(
                              'PNG or JPEG up to 5 MB. Your receipt will be shared with the academy administrator for review.',
                            ),
                            if (_error != null) ErrorBanner(message: _error!),
                            FilledButton(
                              onPressed: _busy
                                  ? null
                                  : () => _submit(quote['id']),
                              child: Text(
                                _busy ? 'Submitting…' : 'Submit for approval',
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                    final methods = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Text(
                          'Transfer options',
                          style: theme.textTheme.titleLarge,
                        ),
                        for (final image in info.images)
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: Image.memory(image, fit: BoxFit.contain),
                          ),
                      ],
                    );
                    return LayoutBuilder(
                      builder: (context, box) {
                        if (box.maxWidth /
                                AppBreakpoints.readingScale(context) <
                            720) {
                          return Column(
                            spacing: 20,
                            children: [summary, methods, receipt],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 24,
                          children: [
                            Expanded(child: methods),
                            Expanded(
                              child: Column(
                                spacing: 16,
                                children: [summary, receipt],
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
