import 'package:flutter/material.dart';

import '../api_service.dart';
import '../design_system.dart';
import '../models.dart';
import '../widgets.dart';

class OutlinesPage extends StatefulWidget {
  final AdminApiService api;

  const OutlinesPage({super.key, required this.api});

  @override
  State<OutlinesPage> createState() => _OutlinesPageState();
}

class _OutlinesPageState extends State<OutlinesPage> {
  List<AdminCourse> _courses = <AdminCourse>[];
  String? _slug;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses({String? select}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final courses = await widget.api.courses();
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _slug =
            select ??
            (_slug != null && courses.any((course) => course.slug == _slug)
                ? _slug
                : (courses.isEmpty ? null : courses.first.slug));
        _busy = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _busy = false;
      });
    }
  }

  Future<void> _openEditor({required String courseType, String? slug}) async {
    final sourceFile = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _CourseMarkdownEditor(
        api: widget.api,
        courseType: courseType,
        slug: slug,
      ),
    );
    if (!mounted) return;
    if (sourceFile != null) {
      await _loadCourses(select: slug);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Saved $sourceFile and synced MongoDB.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _courses.where((course) => course.slug == _slug).toList();
    final current = selected.isEmpty ? null : selected.first;

    return AdminPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Course Markdown',
            subtitle: 'Each course is stored in its own Markdown file. Saving a file syncs it to MongoDB.',
            action: Wrap(
              spacing: AdminSpace.sm,
              runSpacing: AdminSpace.sm,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _loadCourses(select: _slug),
                  icon: const Icon(Icons.refresh_outlined),
                  label: const Text('Refresh'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openEditor(courseType: 'course'),
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('New course'),
                ),
                FilledButton.icon(
                  onPressed: () => _openEditor(courseType: 'diploma'),
                  icon: const Icon(Icons.school_outlined),
                  label: const Text('New diploma'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AdminSpace.md),
          if (_courses.isNotEmpty)
            AdminCard(
              child: Wrap(
                spacing: AdminSpace.md,
                runSpacing: AdminSpace.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: DropdownButtonFormField<String>(
                      initialValue: _slug,
                      isExpanded: true,
                      itemHeight: null,
                      decoration: const InputDecoration(
                        labelText: 'Course',
                        border: OutlineInputBorder(),
                      ),
                      items: <DropdownMenuItem<String>>[
                        for (final course in _courses)
                          DropdownMenuItem<String>(
                            value: course.slug,
                            child: Text(
                              '${course.courseId} · ${course.title}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _slug = value),
                    ),
                  ),
                  if (current != null)
                    Text(
                      '${current.totalVideos} videos · ${current.sections} sections',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  OutlinedButton.icon(
                    onPressed: current == null
                        ? null
                        : () => _openEditor(
                            courseType: current.courseType,
                            slug: current.slug,
                          ),
                    icon: const Icon(Icons.edit_note_outlined),
                    label: const Text('Edit Markdown'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AdminSpace.md),
          StatePane(
            busy: _busy,
            error: _error,
            empty: _courses.isEmpty,
            emptyMessage: 'No courses found in the catalogue.',
            onRetry: () => _loadCourses(),
            child: current == null
                ? const SizedBox.shrink()
                : AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          current.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: AdminSpace.xs),
                        Text('Slug: ${current.slug}'),
                        Text('Course ID: ${current.courseId}'),
                        const SizedBox(height: AdminSpace.md),
                        const Text(
                          'The Markdown editor includes YAML course details at the top '
                          'and the nested video outline below. Files are saved under '
                          '01_courses/ or 02_diploma_courses/.',
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _CourseMarkdownEditor extends StatefulWidget {
  const _CourseMarkdownEditor({
    required this.api,
    required this.courseType,
    this.slug,
  });

  final AdminApiService api;
  final String courseType;
  final String? slug;

  @override
  State<_CourseMarkdownEditor> createState() => _CourseMarkdownEditorState();
}

class _CourseMarkdownEditorState extends State<_CourseMarkdownEditor> {
  final TextEditingController _markdown = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.slug != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _markdown.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final text = _isEditing
          ? await widget.api.courseMarkdown(widget.slug!)
          : await widget.api.courseTemplate(widget.courseType);
      if (!mounted) return;
      setState(() {
        _markdown.text = text;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = _isEditing
          ? await widget.api.updateCourseMarkdown(widget.slug!, _markdown.text)
          : await widget.api.createCourseMarkdown(
              widget.courseType,
              _markdown.text,
            );
      if (mounted) {
        Navigator.of(context).pop(result['source_file']?.toString());
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 640 || size.height < 500;
    return Dialog(
      insetPadding: EdgeInsets.all(compact ? 8 : 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 900),
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 24),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = AdminBreakpoints.scale(context);
              final short = constraints.maxHeight < 360 * scale;
              final small = constraints.maxWidth < 480 * scale;
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AdminSpace.sm,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Cancel',
                          icon: const Icon(Icons.close),
                          onPressed: _saving
                              ? null
                              : () => Navigator.pop(context),
                        ),
                        Expanded(
                          child: Text(
                            _isEditing
                                ? 'Edit course'
                                : 'New ${widget.courseType}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (small)
                          IconButton.filled(
                            tooltip: 'Save Markdown',
                            onPressed: _loading || _saving ? null : _save,
                            icon: const Icon(Icons.save_outlined),
                          )
                        else
                          FilledButton.icon(
                            onPressed: _loading || _saving ? null : _save,
                            icon: const Icon(Icons.save_outlined),
                            label: Text(_saving ? 'Saving…' : 'Save Markdown'),
                          ),
                      ],
                    ),
                    if (_error != null)
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    SizedBox(
                      height: (constraints.maxHeight - 64 * scale).clamp(
                        short ? 120.0 : 200.0,
                        900.0,
                      ),
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : TextField(
                              controller: _markdown,
                              expands: true,
                              minLines: null,
                              maxLines: null,
                              textAlignVertical: TextAlignVertical.top,
                              keyboardType: TextInputType.multiline,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 13,
                                height: 1.45,
                              ),
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.all(12),
                                hintText: 'Edit the YAML front matter and Markdown outline…',
                              ),
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
