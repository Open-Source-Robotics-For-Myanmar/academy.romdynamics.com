import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../download.dart';
import '../models.dart';
import '../widgets.dart';

class BackupsPage extends StatefulWidget {
  final AdminApiService api;

  const BackupsPage({super.key, required this.api});

  @override
  State<BackupsPage> createState() => _BackupsPageState();
}

class _BackupsPageState extends State<BackupsPage> {
  final List<String> _databases = <String>['student', 'admin', 'all'];
  String _database = 'student';
  List<BackupFile> _files = <BackupFile>[];
  bool _busy = true;
  bool _working = false;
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
      final files = await widget.api.backups();
      if (!mounted) return;
      setState(() {
        _files = files;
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

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final files = await widget.api.createBackups(_database);
      if (!mounted) return;
      await _load();
      if (!mounted) return;

      // The browser saves the .json immediately: no separate download click.
      // `all` exports both databases into one file.
      final download = await widget.api.exportJson(_database);
      downloadBytes(download.bytes, download.name);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Downloaded ${download.name}'
              '${files.length > 1 ? ' (${files.length} databases)' : ''}',
            ),
          ),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _download(BackupFile file) async {
    setState(() => _working = true);
    try {
      final download = await widget.api.downloadBackupJson(file.name);
      downloadBytes(download.bytes, download.name);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Downloaded ${download.name}')));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _restore(BackupFile file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Restore database?'),
        content: Text(
          'This replaces all data in the ${file.database} database with '
          '${file.name}. This cannot be undone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _working = true);
    try {
      await widget.api.restoreBackup(file.name, file.database);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Restored ${file.database} from ${file.name}'),
          ),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Database backups',
            subtitle:
                'Back up and restore both the student and admin databases.',
            onRefresh: _load,
          ),
          const SizedBox(height: AdminSpace.md),
          Wrap(
            spacing: AdminSpace.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              DropdownButton<String>(
                value: _database,
                onChanged: _working
                    ? null
                    : (value) => setState(() => _database = value ?? 'student'),
                items: <DropdownMenuItem<String>>[
                  for (final name in _databases)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
              ),
              FilledButton.icon(
                onPressed: _working ? null : _create,
                icon: const Icon(Icons.backup_outlined),
                label: Text('Back up & download $_database'),
              ),
            ],
          ),
          const SizedBox(height: AdminSpace.sm),
          const Text(
            'Choose “all” to download both databases in one JSON file. '
            'Restoring a backup will replace the selected database.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: AdminSpace.lg),
          StatePane(
            busy: _busy,
            error: _error,
            empty: _files.isEmpty,
            emptyMessage: 'No backups yet. Create the first one above.',
            onRetry: _load,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final file in _files)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                    child: AdminCard(
                      child: AdminActionRow(
                        content: Row(
                          children: <Widget>[
                            Icon(
                              file.database == 'admin'
                                  ? Icons.admin_panel_settings_outlined
                                  : Icons.school_outlined,
                              color: AdminColors.seed,
                            ),
                            const SizedBox(width: AdminSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    file.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyLarge,
                                  ),
                                  Text(
                                    '${file.database} · ${file.size} bytes · ${file.modified}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        actions: Wrap(
                          spacing: AdminSpace.sm,
                          runSpacing: AdminSpace.xs,
                          children: <Widget>[
                            OutlinedButton.icon(
                              onPressed: _working
                                  ? null
                                  : () => _download(file),
                              icon: const Icon(Icons.download_outlined),
                              label: const Text('Download .json'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _working ? null : () => _restore(file),
                              icon: const Icon(Icons.restore_outlined),
                              label: const Text('Restore'),
                            ),
                          ],
                        ),
                      ),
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
