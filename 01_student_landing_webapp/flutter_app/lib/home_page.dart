// Responsive landing page: hero, catalogue, and account sections.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import 'api_service.dart';
import 'auth_controller.dart';
import 'course_detail_page.dart';
import 'course_art.dart';
import 'design_system.dart';
import 'models.dart';
import 'my_learning_section.dart';
import 'my_wallet_section.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.coursesService});

  /// Injectable for widget tests; production uses the API-backed service.
  final CourseService? coursesService;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final CourseService _coursesService;
  final ScrollController _scrollController = ScrollController();
  final List<Course> _courses = <Course>[];
  final _anchors = {for (final item in _Destination.values) item: GlobalKey()};
  Set<String> _ownedCourseSlugs = <String>{};
  bool _learningLoaded = false;
  bool _learningFailed = false;
  int _refresh = 0;
  String? _balance;

  void _refreshAccount() {
    if (!mounted) return;
    setState(() {
      _refresh++;
      _learningLoaded = false;
      _learningFailed = false;
    });
  }

  bool _sidebarExpanded = true;
  _Destination _selected = _Destination.dashboard;
  final _search = TextEditingController();

  bool _loading = true;
  String? _error;
  String _category = 'All';
  int? _lastUserId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = AuthScope.of(context).user?.id;
    if (userId != _lastUserId) {
      _lastUserId = userId;
      _balance = null;
      _learningFailed = false;
      _selected = _Destination.dashboard;
      _category = 'All';
      _search.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
      _ownedCourseSlugs = <String>{};
      _learningLoaded = userId == null;
    }
  }

  @override
  void initState() {
    super.initState();
    _coursesService = widget.coursesService ?? CourseService();
    _loadCourses();
  }

  @override
  void dispose() {
    _search.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCourses() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final courses = await _coursesService.fetchCourses();
      if (!mounted) return;
      setState(() {
        _courses
          ..clear()
          ..addAll(courses);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is ApiException ? error.message : 'Unable to load courses. Please check your connection and try again.';
        _loading = false;
      });
    }
  }

  List<String> get _categories {
    final categories =
        _courses
            .where((course) => !_ownedCourseSlugs.contains(course.slug))
            .map((course) => course.category)
            .toSet()
          ..remove('All');
    return ['All', ...(categories.toList()..sort())];
  }

  List<Course> get _filteredCourses {
    if (AuthScope.of(context).isAuthenticated && !_learningLoaded) {
      return const <Course>[];
    }
    final query = _search.text.trim().toLowerCase();
    return _courses.where((course) {
      if (_ownedCourseSlugs.contains(course.slug)) return false;
      final matchesCategory =
          _category == 'All' || course.category == _category;
      if (!matchesCategory) return false;
      if (query.isEmpty) return true;
      final haystack = [
        course.title,
        course.summary,
        course.category,
        course.duration,
        ...course.modules,
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  void _clearFilters() {
    setState(() {
      _search.clear();
      _category = 'All';
    });
  }

  void _scrollTo(_Destination item) {
    final target = _anchors[item]!.currentContext;
    if (target == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _selected = item);
    Scrollable.ensureVisible(
      target,
      duration: AppMotion.duration(context, 380),
      curve: Curves.easeOutCubic,
    );
  }

  bool _onScrollEnd(ScrollEndNotification event) {
    if (event.depth != 0) return false;
    final metrics = event.metrics;
    // The final sections can share a scroll position when they fit together.
    // Keep the chosen destination highlighted in that case.
    final offsets = <_Destination, double>{};
    for (final entry in _anchors.entries) {
      final box = entry.value.currentContext?.findRenderObject();
      if (box == null || !box.attached) continue;
      offsets[entry.key] = RenderAbstractViewport.of(box)
          .getOffsetToReveal(box, 0)
          .offset;
    }
    if (metrics.extentAfter <= 1 &&
        (offsets[_selected] ?? -1) >= metrics.pixels - 1) {
      return false;
    }
    final visible = offsets.entries
        .where((entry) => entry.value <= metrics.pixels + 1)
        .toList();
    final active = metrics.extentAfter <= 1
        ? _Destination.support
        : visible.isEmpty
        ? _Destination.dashboard
        : visible.reduce((a, b) => a.value >= b.value ? a : b).key;
    if (active != _selected) setState(() => _selected = active);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    if (auth.restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth / AppBreakpoints.readingScale(context) >=
            AppBreakpoints.sidebar;
        final menu = _StudentMenu(
          selected: _selected,
          onSelect: _scrollTo,
          modal: !wide,
          expanded: !wide || _sidebarExpanded,
          onToggleExpanded: () =>
              setState(() => _sidebarExpanded = !_sidebarExpanded),
        );
        return Scaffold(
          drawer: wide ? null : Drawer(child: SafeArea(child: menu)),
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide) ...[
                  AnimatedContainer(
                    duration: AppMotion.duration(context),
                    curve: Curves.easeInOut,
                    width: _sidebarExpanded
                        ? AppBreakpoints.sidebarWidth(constraints.maxWidth)
                        : 80,
                    child: menu,
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: Column(
                    children: [
                      if (auth.isAuthenticated)
                        _AccountBar(
                          showMenu: !wide,
                          onUpdate: _refreshAccount,
                          balance: _balance,
                          onWallet: () => _scrollTo(_Destination.wallet),
                        )
                      else
                        _BrandRow(showMenu: !wide),
                      const Divider(height: 1),
                      Expanded(child: _pageContent()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _pageContent() {
    final auth = AuthScope.of(context);
    final wallet = KeyedSubtree(
      key: _anchors[_Destination.wallet],
      child: MyWalletSection(
        token: auth.accessToken,
        refresh: _refresh,
        onBalance: (balance) {
          if (_balance != balance) setState(() => _balance = balance);
        },
      ),
    );
    return NotificationListener<ScrollEndNotification>(
      onNotification: _onScrollEnd,
      child: SingleChildScrollView(
        controller: _scrollController,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.contentMaxWidth,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final inset = AppBreakpoints.gutter(constraints.maxWidth);
                final gap = SizedBox(
                  height: constraints.maxWidth < AppBreakpoints.mobile
                      ? AppSpacing.lg
                      : AppSpacing.xl,
                );
                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KeyedSubtree(
                        key: _anchors[_Destination.dashboard],
                        child: Padding(
                          padding: EdgeInsets.only(
                            top: Scaffold.of(context).hasDrawer
                                ? 4
                                : AppSpacing.md,
                          ),
                          child: auth.isAuthenticated
                              ? Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Dashboard',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    TextButton.icon(
                                      onPressed: () =>
                                          _scrollTo(_Destination.courses),
                                      icon: const Icon(
                                        Icons.menu_book_outlined,
                                      ),
                                      label: const Text('Explore courses'),
                                    ),
                                  ],
                                )
                              : _Hero(
                                  onExplore: () =>
                                      _scrollTo(_Destination.courses),
                                ),
                        ),
                      ),
                      if (auth.isAuthenticated) ...[
                        const SizedBox(height: AppSpacing.sm),
                        KeyedSubtree(
                          key: _anchors[_Destination.myLearning],
                          child: MyLearningSection(
                            token: auth.accessToken!,
                            refresh: _refresh,
                            courses: _courses,
                            onOwnedSlugs: (slugs) {
                              setState(() {
                                _ownedCourseSlugs = slugs;
                                if (!_categories.contains(_category)) {
                                  _category = 'All';
                                }
                                _learningFailed = false;
                                _learningLoaded = true;
                              });
                            },
                            onOwnershipError: () => setState(() {
                              _learningLoaded = false;
                              _learningFailed = true;
                            }),
                            onBrowse: () {
                              _clearFilters();
                              _scrollTo(_Destination.courses);
                            },
                            onOpen: (course) => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CourseDetailPage(
                                  course: course,
                                  enrolled: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                        gap,
                        wallet,
                      ],
                      gap,
                      KeyedSubtree(
                        key: _anchors[_Destination.courses],
                        child: _coursesSection(),
                      ),
                      gap,
                      if (!auth.isAuthenticated) ...[
                        wallet,
                        gap,
                        _howItWorks(),
                        gap,
                      ],

                      KeyedSubtree(
                        key: _anchors[_Destination.support],
                        child: _contactFooter(),
                      ),
                      gap,
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _refreshLearning() {
    if (!mounted) return;
    _refreshAccount();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollTo(_Destination.myLearning);
    });
  }

  Widget _coursesSection() {
    final visible = _filteredCourses;
    final categories = _categories;
    final theme = Theme.of(context);
    final checking = AuthScope.of(context).isAuthenticated && !_learningLoaded;
    final allReserved =
        _ownedCourseSlugs.isNotEmpty &&
        _search.text.trim().isEmpty &&
        _category == 'All';
    final search = TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search courses',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () => setState(_search.clear),
                icon: const Icon(Icons.clear),
              ),
      ),
    );
    final heading = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(
          'Course catalogue',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (!_loading && _error == null && !checking)
          Semantics(
            liveRegion: true,
            label: '${visible.length} courses',
            excludeSemantics: true,
            child: Chip(
              backgroundColor: theme.colorScheme.primaryContainer,
              side: BorderSide.none,
              label: Text(
                '${visible.length}',
                style: TextStyle(color: theme.colorScheme.primary),
              ),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width =
                constraints.maxWidth / AppBreakpoints.readingScale(context);
            if (width < AppBreakpoints.mobile) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [heading, const SizedBox(height: 12), search],
              );
            }
            return Row(
              children: [
                Expanded(child: heading),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: search,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        if (!checking && categories.length > 1) ...[
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth / AppBreakpoints.readingScale(context) <
                  AppBreakpoints.mobile;
              String label(String item) => item == 'All' ? 'All courses' : item;
              if (compact) {
                return DropdownButtonFormField<String>(
                  key: ValueKey(_category),
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.tune_rounded),
                  ),
                  items: [
                    for (final item in categories)
                      DropdownMenuItem(
                        value: item,
                        child: Text(
                          label(item),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (item) =>
                      setState(() => _category = item ?? 'All'),
                );
              }
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final item in categories)
                    ChoiceChip(
                      label: Text(label(item)),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      selected: _category == item,
                      selectedColor: theme.colorScheme.primary,
                      labelStyle: TextStyle(
                        color: _category == item
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      shape: const StadiumBorder(),
                      side: BorderSide(
                        color: _category == item
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                      ),
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _category = item),
                    ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (_loading)
          const LoadingState()
        else if (_error != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ErrorBanner(message: _error!),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _loadCourses,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry courses'),
              ),
            ],
          )
        else if (_learningFailed)
          EmptyState(
            title: 'Could not verify your courses',
            message:
                'Refresh My Learning to check which courses you already own.',
            action: FilledButton.tonal(
              onPressed: _refreshAccount,
              child: const Text('Retry'),
            ),
          )
        else if (checking)
          const LoadingState(message: 'Checking your courses…')
        else if (visible.isEmpty && allReserved)
          EmptyState(
            title: 'No more courses available',
            message: 'Your courses and payments in review are in My Learning.',
            action: FilledButton.tonal(
              onPressed: () => _scrollTo(_Destination.myLearning),
              child: const Text('Go to My Learning'),
            ),
          )
        else if (visible.isEmpty)
          EmptyState(
            title: 'No courses match that search',
            message: 'Try a different course, skill, or category, or clear the filters.',
            action: FilledButton.tonal(
              onPressed: _clearFilters,
              child: const Text('Clear filters'),
            ),
          )
        else
          TweenAnimationBuilder<double>(
            key: ValueKey(_category),
            tween: Tween(begin: 0, end: 1),
            duration: AppMotion.duration(context, 240),
            curve: Curves.easeOutCubic,
            builder: (context, progress, child) => Transform.translate(
              offset: Offset(0, 8 * (1 - progress)),
              child: child,
            ),
            child: _CourseGrid(
              courses: visible,
              onLearningChanged: _refreshLearning,
            ),
          ),
      ],
    );
  }

  Widget _howItWorks() {
    final scheme = Theme.of(context).colorScheme;
    const steps = <_Step>[
      _Step(
        number: '01',
        icon: Icons.explore_outlined,
        title: 'Explore',
        description: 'Pick a format and a module path that fits your level.',
      ),
      _Step(
        number: '02',
        icon: Icons.build_outlined,
        title: 'Build',
        description: 'Work through labs, demos, and a practical project.',
      ),
      _Step(
        number: '03',
        icon: Icons.rocket_launch_outlined,
        title: 'Apply',
        description:
            'Use what you built in real robotics, AI, or embedded work.',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LEARNING PATH',
                      style: TextStyle(
                        color: scheme.onPrimary.withValues(alpha: 0.82),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'From fundamentals to a working system.',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            color: scheme.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Icon(
                Icons.architecture_outlined,
                size: 44,
                color: scheme.onPrimary.withValues(alpha: 0.8),
              ),
            ],
          ),
          const SizedBox(height: 26),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth / AppBreakpoints.readingScale(context) >=
                  AppBreakpoints.tablet) {
                return Row(
                  children: [
                    for (var i = 0; i < steps.length; i++) ...[
                      if (i > 0) const SizedBox(width: 14),
                      Expanded(child: _StepCard(step: steps[i])),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _StepCard(step: steps[i]),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _contactFooter() {
    final scheme = Theme.of(context).colorScheme;
    final card = _Section(
      color: scheme.surfaceContainerLow,
      eyebrow: 'Contact',
      title: 'Questions before you enroll?',
      subtitle: 'Reach the ROM Dynamics team for course formats, schedules and enrollment support.',
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          _ContactLine(
            icon: Icons.email_outlined,
            label: 'Email',
            value: 'learn@romdynamics.com',
          ),
          _ContactLine(
            icon: Icons.phone_outlined,
            label: 'Phone',
            value: '09 2500 7400 8',
          ),
          _ContactLine(
            icon: Icons.videocam_outlined,
            label: 'Viber',
            value: '09 2500 7400 8',
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        const SizedBox(height: 20),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              '© 2026 ROM Dynamics. All rights reserved.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => _scrollTo(_Destination.courses),
                  child: const Text('Courses'),
                ),
                if (!AuthScope.of(context).isAuthenticated) ...[
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, '/sign-in'),
                    child: const Text('Sign in'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, '/sign-up'),
                    child: const Text('Create account'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.child,
    this.color,
  });
  final String eyebrow;
  final String title;
  final String subtitle;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final header = SectionHeader(
      eyebrow: eyebrow,
      title: title,
      subtitle: subtitle,
    );
    return Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth / AppBreakpoints.readingScale(context) <
                AppBreakpoints.tablet) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [header, child],
              );
            }
            return Row(
              spacing: AppSpacing.lg,
              children: [
                Expanded(flex: 5, child: header),
                Expanded(
                  flex: 4,
                  child: Align(alignment: Alignment.centerRight, child: child),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Step {
  const _Step({
    required this.number,
    required this.icon,
    required this.title,
    required this.description,
  });

  final String number;
  final IconData icon;
  final String title;
  final String description;
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.step});

  final _Step step;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(step.icon, color: Colors.white, size: 20),
              ),
              const Spacer(),
              Text(
                step.number,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            step.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            step.description,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactLine extends StatelessWidget {
  const _ContactLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 10),
        Text(
          '$label: ',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        Flexible(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _AccountBar extends StatelessWidget {
  const _AccountBar({
    required this.showMenu,
    required this.onUpdate,
    required this.balance,
    required this.onWallet,
  });

  final bool showMenu;
  final VoidCallback onUpdate;
  final String? balance;
  final VoidCallback onWallet;

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    final user = auth.user!;
    final theme = Theme.of(context);
    final width =
        MediaQuery.sizeOf(context).width / AppBreakpoints.readingScale(context);
    final stacked = width < 380;
    final wallet = FilledButton.tonal(
      key: const ValueKey('top-wallet'),
      onPressed: onWallet,
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xffeaf2ff),
        foregroundColor: theme.colorScheme.primary,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 38),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          const Icon(
            Icons.monetization_on_rounded,
            color: Color(0xffb57600),
            size: 20,
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                balance ?? 'My Wallet',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        children: [
          Row(
            children: [
              if (showMenu)
                IconButton(
                  tooltip: 'Open menu',
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: Scaffold.of(context).openDrawer,
                ),
              if (showMenu && width >= 680) ...[
                const BrandMark(size: 34),
                const SizedBox(width: 10),
                const Wordmark(),
              ],
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (!stacked) Flexible(flex: 5, child: wallet),
                    Flexible(
                      flex: 6,
                      child: Tooltip(
                        message: 'Profile: ${user.fullName}',
                        child: TextButton(
                          key: const ValueKey('top-profile'),
                          onPressed: () =>
                              Navigator.pushNamed(context, '/profile'),
                          style: TextButton.styleFrom(
                            foregroundColor: theme.colorScheme.onSurface,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: ProfileIdentity(user: user),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              StudentNotificationsButton(
                token: auth.accessToken!,
                onUpdate: onUpdate,
              ),
            ],
          ),
          if (stacked) wallet,
        ],
      ),
    );
  }
}

class _BrandRow extends StatelessWidget {
  const _BrandRow({required this.showMenu});
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth / AppBreakpoints.readingScale(context);
        final compact = width < AppBreakpoints.compact;
        final brand = Row(
          children: [
            BrandMark(size: compact ? 32 : 38),
            const SizedBox(width: 10),
            if (width >= 300) Flexible(child: Wordmark(compact: compact)),
          ],
        );
        final actions = width < 300
            ? IconButton(
                tooltip: 'Sign in',
                icon: const Icon(Icons.login_rounded),
                onPressed: () => Navigator.pushNamed(context, '/sign-in'),
              )
            : Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, '/sign-in'),
                    child: const Text('Sign in'),
                  ),
                  if (!compact)
                    FilledButton(
                      onPressed: () => Navigator.pushNamed(context, '/sign-up'),
                      child: const Text('Create account'),
                    ),
                ],
              );
        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: compact ? 6 : 10,
          ),
          child: Row(
            children: [
              if (showMenu) ...[
                IconButton(
                  tooltip: 'Open menu',
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: Scaffold.of(context).openDrawer,
                ),
                const SizedBox(width: 4),
                Expanded(child: brand),
              ] else
                const Spacer(),
              actions,
            ],
          ),
        );
      },
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.onExplore});
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final signedIn = AuthScope.of(context).isAuthenticated;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final readable = width / AppBreakpoints.readingScale(context);
        final compact = readable < AppBreakpoints.compact;
        final sideBySide = readable >= 660;
        final short = MediaQuery.sizeOf(context).height < 500;
        final inset = (width * .05).clamp(16.0, 52.0);
        final copy = Padding(
          padding: EdgeInsets.fromLTRB(
            inset,
            short ? 16 : inset * .8,
            sideBySide ? 0 : inset,
            short ? 16 : inset * .8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Learn by building the machines of tomorrow.',
                style: theme.textTheme.displayLarge?.copyWith(
                  fontSize: (readable * (sideBySide ? .039 : .073)).clamp(
                    26,
                    48,
                  ),
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Practical courses and diplomas in robotics, AI and embedded systems. Learn through hands-on projects.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: compact ? 14 : 16,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    onPressed: onExplore,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                    label: const Text('Explore courses'),
                  ),
                  if (compact && !signedIn)
                    TextButton(
                      onPressed: () => Navigator.pushNamed(context, '/sign-up'),
                      child: const Text('Create account'),
                    ),
                ],
              ),
            ],
          ),
        );
        final visual = ConstrainedBox(
          constraints: BoxConstraints(maxHeight: sideBySide ? 322 : 166),
          child: const AspectRatio(aspectRatio: 1.6, child: CourseArt()),
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            gradient: const LinearGradient(
              colors: [Color(0xFFF2F7FF), Color(0xFFD9EAFF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: sideBySide
              ? Row(
                  children: [
                    Expanded(flex: 11, child: copy),
                    Expanded(flex: 10, child: Center(child: visual)),
                  ],
                )
              : Column(
                  children: [
                    copy,
                    if (!short && readable >= 300)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: visual,
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class _CourseGrid extends StatelessWidget {
  const _CourseGrid({required this.courses, required this.onLearningChanged});
  final VoidCallback onLearningChanged;
  final List<Course> courses;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = AppBreakpoints.columns(context, constraints.maxWidth);
        // Only equalize siblings in the same row. Long titles and text zoom
        // determine height independently of the artwork's aspect ratio.
        return Column(
          spacing: AppSpacing.md,
          children: [
            for (int start = 0; start < courses.length; start += count)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.md,
                  children: [
                    for (int index = start; index < start + count; index++)
                      Expanded(
                        child: index < courses.length
                            ? _CourseCard(
                                key: ValueKey(courses[index].slug),
                                course: courses[index],
                                onLearningChanged: onLearningChanged,
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CourseCard extends StatefulWidget {
  const _CourseCard({
    super.key,
    required this.course,
    required this.onLearningChanged,
  });
  final VoidCallback onLearningChanged;
  final Course course;
  @override
  State<_CourseCard> createState() => _CourseCardState();
}

class _CourseCardState extends State<_CourseCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final active = _focused || _hovered;
    final price = course.lowestFee;
    final duration = AppMotion.duration(context);
    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, active ? -3 : 0, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.md),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: active ? .14 : 0),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: BorderSide(
            color: active ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onHover: (value) => setState(() => _hovered = value),
          onFocusChange: (value) => setState(() => _focused = value),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CourseDetailPage(
                course: course,
                onLearningChanged: widget.onLearningChanged,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CourseCover(course: course, aspectRatio: 2.3),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.category,
                        style: text.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        course.title,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      if (course.summary.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          course.summary,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const Spacer(),
                      if (course.duration.isNotEmpty ||
                          course.modules.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 16,
                          runSpacing: 6,
                          children: [
                            if (course.duration.isNotEmpty)
                              _Fact(
                                icon: Icons.schedule_rounded,
                                value: course.duration,
                              ),
                            if (course.modules.isNotEmpty)
                              _Fact(
                                icon: Icons.layers_outlined,
                                value: course.modules.length == 1
                                    ? '1 module'
                                    : '${course.modules.length} modules',
                              ),
                          ],
                        ),
                      ],
                      Divider(height: 24, color: scheme.outlineVariant),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              course.isClosed
                                  ? course.availabilityLabel
                                  : price == null
                                  ? 'Contact to confirm'
                                  : 'From ${money(price.amount)}${price.basis == "month" || price.basis == "module" ? " / ${price.basis}" : ""}',
                              style: text.labelLarge?.copyWith(
                                color: course.isClosed
                                    ? scheme.onSurfaceVariant
                                    : scheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 20,
                            color: scheme.primary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.value});
  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

enum _Destination {
  dashboard('Dashboard', Icons.dashboard_outlined),
  myLearning('My Learning', Icons.school_outlined),
  courses('Courses', Icons.menu_book_outlined),
  wallet('My Wallet', Icons.account_balance_wallet_outlined),
  support('Support', Icons.support_agent_rounded);

  const _Destination(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _StudentMenu extends StatelessWidget {
  const _StudentMenu({
    required this.selected,
    required this.onSelect,
    required this.modal,
    required this.expanded,
    required this.onToggleExpanded,
  });

  final _Destination selected;
  final ValueChanged<_Destination> onSelect;
  final bool modal;
  final bool expanded;
  final VoidCallback onToggleExpanded;

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    final user = auth.user;
    final destinations = [
      _Destination.dashboard,
      if (user != null) ...[_Destination.myLearning, _Destination.wallet],
      _Destination.courses,
      if (user == null) _Destination.wallet,
      _Destination.support,
    ];
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    void close() {
      if (modal) Scaffold.of(context).closeDrawer();
    }

    void open(String route) {
      close();
      Navigator.pushNamed(context, route);
    }

    return Material(
      color: scheme.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // During the rail animation, wait for space before showing labels.
          final expanded = this.expanded && constraints.maxWidth >= 200;
          return SingleChildScrollView(
            primary: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 20,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (expanded)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Row(
                              children: [
                                const BrandMark(size: 36),
                                const SizedBox(width: 10),
                                const Expanded(child: Wordmark()),
                              ],
                            ),
                          ),
                        Align(
                          alignment: expanded
                              ? Alignment.centerRight
                              : Alignment.center,
                          child: modal
                              ? IconButton(
                                  tooltip: 'Close menu',
                                  onPressed: close,
                                  icon: const Icon(Icons.close_rounded),
                                )
                              : IconButton(
                                  key: const ValueKey('toggle-sidebar'),
                                  tooltip: expanded
                                      ? 'Collapse menu'
                                      : 'Expand menu',
                                  onPressed: onToggleExpanded,
                                  icon: Icon(
                                    expanded
                                        ? Icons.chevron_left_rounded
                                        : Icons.chevron_right_rounded,
                                  ),
                                ),
                        ),
                        if (expanded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
                            child: Text(
                              'STUDENT PORTAL',
                              style: theme.textTheme.labelSmall?.copyWith(
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        for (final item in destinations)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: expanded
                                ? ListTile(
                                    key: ValueKey('menu-${item.name}'),
                                    leading: Icon(item.icon, size: 22),
                                    title: Text(item.label),
                                    titleTextStyle: theme.textTheme.labelLarge,
                                    iconColor: scheme.onSurfaceVariant,
                                    minLeadingWidth: 22,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.sm,
                                      ),
                                    ),
                                    selected: selected == item,
                                    selectedColor: scheme.primary,
                                    selectedTileColor: scheme.primaryContainer
                                        .withValues(alpha: .55),
                                    onTap: () {
                                      close();
                                      onSelect(item);
                                    },
                                  )
                                : Material(
                                    color: selected == item
                                        ? scheme.primaryContainer.withValues(
                                            alpha: .55,
                                          )
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.sm,
                                    ),
                                    child: IconButton(
                                      key: ValueKey('menu-${item.name}'),
                                      tooltip: item.label,
                                      onPressed: () => onSelect(item),
                                      icon: Icon(
                                        item.icon,
                                        color: selected == item
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                          ),
                      ],
                    ),
                    if (modal || user != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Divider(height: 36),
                          if (user != null) ...[
                            if (modal)
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                leading: Avatar(user: user, size: 34),
                                title: Text(
                                  user.fullName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: const Text('User profile'),
                                onTap: () => open('/profile'),
                              ),
                            if (expanded)
                              TextButton.icon(
                                onPressed: () {
                                  close();
                                  auth.signOut();
                                },
                                icon: const Icon(Icons.logout_rounded),
                                label: const Text('Sign out'),
                              )
                            else
                              IconButton(
                                tooltip: 'Sign out',
                                onPressed: auth.signOut,
                                icon: const Icon(Icons.logout_rounded),
                              ),
                          ] else ...[
                            FilledButton(
                              onPressed: () => open('/sign-in'),
                              child: const Text('Sign in'),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: () => open('/sign-up'),
                              child: const Text('Create account'),
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
