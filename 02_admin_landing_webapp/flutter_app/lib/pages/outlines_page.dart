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
  Map<String, dynamic> _outline = <String, dynamic>{
    'sections': <dynamic>[],
  };
  bool _busy = true;
  bool _saving = false;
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
      final slug = select ?? _slug ?? (courses.isEmpty ? null : courses.first.slug);
      setState(() {
        _courses = courses;
        _slug = slug;
      });
      if (slug != null) await _loadOutline();
      if (!mounted) return;
      setState(() => _busy = false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  Future<void> _loadOutline() async {
    final slug = _slug;
    if (slug == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final outline = await widget.api.courseOutline(slug);
      if (!mounted) return;
      setState(() {
        _outline = outline;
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

  List<dynamic> get _sections {
    final value = _outline['sections'];
    if (value is! List) {
      final empty = <dynamic>[];
      _outline['sections'] = empty;
      return empty;
    }
    return value;
  }

  Future<void> _save() async {
    final slug = _slug;
    if (slug == null) return;
    setState(() => _saving = true);
    try {
      await widget.api.saveCourseOutline(slug, _outline);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Course outline saved.')));
      await _loadCourses(select: slug);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _addSection() {
    setState(() {
      _sections.add(<String, dynamic>{
        'title': 'New section',
        'videos': <String>[],
        'children': <dynamic>[],
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = _courses.where((c) => c.slug == _slug).toList();
    final current = selected.isEmpty ? null : selected.first;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AdminSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(
            title: 'Course outlines',
            subtitle: 'Edit the video list shown on each course detail page.',
            action: OutlinedButton.icon(
              onPressed: _busy ? null : () => _loadCourses(select: _slug),
              icon: const Icon(Icons.refresh_outlined),
              label: const Text('Refresh'),
            ),
          ),
          const SizedBox(height: AdminSpace.md),
          if (_courses.isNotEmpty)
            Wrap(
              spacing: AdminSpace.md,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                DropdownButton<String>(
                  value: _slug,
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _slug = value);
                    _loadOutline();
                  },
                  items: <DropdownMenuItem<String>>[
                    for (final course in _courses)
                      DropdownMenuItem<String>(
                        value: course.slug,
                        child: Text(
                          '${course.courseId} ${course.title}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
                if (current != null)
                  Text(
                    '${current.totalVideos} videos · ${current.sections} sections',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          const SizedBox(height: AdminSpace.sm),
          StatePane(
            busy: _busy,
            error: _error,
            empty: _courses.isEmpty,
            emptyMessage: 'No courses found in the catalogue.',
            onRetry: () => _loadCourses(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final section in _sections.whereType<Map<String, dynamic>>())
                  Padding(
                    padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                    child: _OutlineNodeEditor(
                      node: section,
                      depth: 0,
                      isModule: section['type'] == 'module',
                      onChanged: () => setState(() {}),
                      onDelete: () => setState(() => _sections.remove(section)),
                    ),
                  ),
                const SizedBox(height: AdminSpace.sm),
                Wrap(
                  spacing: AdminSpace.sm,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _addSection,
                      icon: const Icon(Icons.add_outlined),
                      label: const Text('Add section'),
                    ),
                    FilledButton.icon(
                      onPressed: _saving || _slug == null ? null : _save,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(_saving ? 'Saving…' : 'Save outline'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OutlineNodeEditor extends StatefulWidget {
  const _OutlineNodeEditor({
    required this.node,
    required this.depth,
    required this.isModule,
    required this.onChanged,
    required this.onDelete,
  });

  final Map<String, dynamic> node;
  final int depth;
  final bool isModule;
  final VoidCallback onChanged;
  final VoidCallback onDelete;

  @override
  State<_OutlineNodeEditor> createState() => _OutlineNodeEditorState();
}

class _OutlineNodeEditorState extends State<_OutlineNodeEditor> {
  late final TextEditingController _title;
  final TextEditingController _video = TextEditingController();

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.node['title']?.toString() ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _video.dispose();
    super.dispose();
  }

  List<String> get _videos {
    final value = widget.node['videos'];
    if (value is! List) return <String>[];
    return value.map((item) => item.toString()).toList();
  }

  List<dynamic> get _children {
    final value = widget.node['children'];
    if (value is! List) {
      final empty = <dynamic>[];
      widget.node['children'] = empty;
      return empty;
    }
    return value;
  }

  void _setVideos(List<String> videos) {
    setState(() {
      widget.node['videos'] = videos;
      widget.onChanged();
    });
  }

  void _addVideo() {
    final name = _video.text.trim();
    if (name.isEmpty) return;
    _setVideos(<String>[..._videos, name]);
    _video.clear();
  }

  void _addChild() {
    setState(() {
      _children.add(<String, dynamic>{
        'title': 'New sub-section',
        'videos': <String>[],
        'children': <dynamic>[],
      });
      widget.onChanged();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final videos = _videos;
    final children = _children;

    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLowest,
      child: ExpansionTile(
        leading: Icon(
          widget.isModule ? Icons.view_module_outlined : Icons.folder_outlined,
          size: 20,
          color: scheme.primary,
        ),
        title: TextField(
          controller: _title,
          decoration: InputDecoration(
            labelText: widget.isModule ? 'Module name' : 'Section name',
            border: InputBorder.none,
            isDense: true,
          ),
          onChanged: (value) {
            widget.node['title'] = value;
            widget.onChanged();
          },
        ),
        subtitle: Text('${videos.length} videos · ${children.length} sub-sections'),
        trailing: IconButton(
          tooltip: 'Delete section',
          onPressed: widget.onDelete,
          icon: Icon(Icons.delete_outline, color: scheme.error, size: 20),
        ),
        children: <Widget>[
          for (final name in videos)
            ListTile(
              dense: true,
              title: Text(name, style: Theme.of(context).textTheme.bodyMedium),
              trailing: IconButton(
                tooltip: 'Remove video',
                icon: const Icon(Icons.close_outlined, size: 18),
                onPressed: () =>
                    _setVideos(videos.where((item) => item != name).toList()),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _video,
                    decoration: const InputDecoration(
                      labelText: 'Video file name',
                      hintText: '01 Lesson.mp4',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _addVideo(),
                  ),
                ),
                const SizedBox(width: AdminSpace.sm),
                IconButton.filledTonal(
                  tooltip: 'Add video',
                  onPressed: _addVideo,
                  icon: const Icon(Icons.add_outlined),
                ),
              ],
            ),
          ),
          for (final child in children.whereType<Map<String, dynamic>>())
            Padding(
              padding: EdgeInsets.only(
                left: AdminSpace.md + widget.depth * AdminSpace.sm,
                bottom: AdminSpace.xs,
              ),
              child: _OutlineNodeEditor(
                node: child,
                depth: widget.depth + 1,
                isModule: false,
                onChanged: widget.onChanged,
                onDelete: () => setState(() => _children.remove(child)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 8),
            child: TextButton.icon(
              onPressed: _addChild,
              icon: const Icon(Icons.add_outlined),
              label: const Text('Add sub-section'),
            ),
          ),
        ],
      ),
    );
  }
}
