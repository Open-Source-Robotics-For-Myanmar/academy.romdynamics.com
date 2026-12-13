/** Responsive landing shell: header, sidebar, catalogue, and account sections. */

import 'package:flutter/material.dart';

import 'api_service.dart';
import 'auth_controller.dart';
import 'course_detail_page.dart';
import 'models.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final CourseService _coursesService = CourseService();
  final ScrollController _scrollController = ScrollController();
  final List<Course> _courses = <Course>[];
  final GlobalKey _coursesKey = GlobalKey();
  final GlobalKey _topKey = GlobalKey();
  final GlobalKey _howKey = GlobalKey();
  final GlobalKey _accountKey = GlobalKey();
  final GlobalKey _contactKey = GlobalKey();

  bool _loading = true;
  String? _error;
  String _query = '';
  String _category = 'All';

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  @override
  void dispose() {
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
        _error = error is ApiException
            ? error.message
            : 'Unable to load courses. Please check your connection and try again.';
        _loading = false;
      });
    }
  }

  List<String> get _categories {
    final values = <String>{'All', ..._courses.map((course) => course.category)};
    return values.toList()..sort();
  }

  List<Course> get _filteredCourses {
    final query = _query.trim().toLowerCase();
    return _courses.where((course) {
      final matchesCategory = _category == 'All' || course.category == _category;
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
      _query = '';
      _category = 'All';
    });
  }

  void _scrollTo(GlobalKey key) {
    final context = key.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeOutCubic,
    );
  }



  VoidCallback _navigationCallback(GlobalKey key, {bool popFirst = false}) {
    return () {
      if (popFirst) {
        final navigator = Navigator.of(context);
        if (navigator.canPop()) navigator.pop();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(key));
    };
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    if (auth.restoring) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return Scaffold(
      drawer: wide
          ? null
          : _MobileDrawer(
              auth: auth,
              onHome: _navigationCallback(_topKey, popFirst: true),
              onCourses: _navigationCallback(_coursesKey, popFirst: true),
              onLearning: _navigationCallback(_howKey, popFirst: true),
              onWallet: _navigationCallback(_accountKey, popFirst: true),
              onSupport: _navigationCallback(_contactKey, popFirst: true),
              onSignIn: () => Navigator.of(context).pushNamed('/sign-in'),
              onSignUp: () => Navigator.of(context).pushNamed('/sign-up'),
              onSignOut: () => auth.signOut(),
            ),
      appBar: _PrimaryHeader(
        auth: auth,
        showMenu: !wide,
        onSignIn: () => Navigator.of(context).pushNamed('/sign-in'),
        onSignUp: () => Navigator.of(context).pushNamed('/sign-up'),
        onSignOut: () => auth.signOut(),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (wide) {
            return Row(
              children: [
                _Sidebar(
                  width: 276,
                  auth: auth,
                  onHome: _navigationCallback(_topKey),
                  onCourses: _navigationCallback(_coursesKey),
                  onLearning: _navigationCallback(_howKey),
                  onWallet: _navigationCallback(_accountKey),
                  onSupport: _navigationCallback(_contactKey),
                  onSignIn: () => Navigator.of(context).pushNamed('/sign-in'),
                  onSignUp: () => Navigator.of(context).pushNamed('/sign-up'),
                  onSignOut: () => auth.signOut(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _pageContent(constraints.maxWidth - 277)),
              ],
            );
          }
          return _pageContent(constraints.maxWidth);
        },
      ),
    );
  }

  Widget _pageContent(double maxWidth) {
    return SingleChildScrollView(
      controller: _scrollController,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: maxWidth > 900 ? 36 : 20,
            vertical: 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KeyedSubtree(
                key: const ValueKey('top'),
                child: _Hero(
                  onExplore: () => _scrollTo(_coursesKey),
                  onSignUp: () => Navigator.of(context).pushNamed('/sign-up'),
                ),
              ),
              const SizedBox(height: 40),
              KeyedSubtree(key: _coursesKey, child: _coursesSection()),
              const SizedBox(height: 48),
              KeyedSubtree(key: _howKey, child: _howItWorks()),
              const SizedBox(height: 48),
              KeyedSubtree(key: _accountKey, child: _accountSection()),
              const SizedBox(height: 48),
              KeyedSubtree(key: _contactKey, child: _contactFooter()),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coursesSection() {
    final visible = _filteredCourses;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          eyebrow: 'Course catalogue',
          title: 'Explore courses',
          subtitle: 'Choose a pathway, compare formats, and see exactly what you will learn.',
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: TextField(
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search courses, modules, or skills',
              prefixIcon: const Icon(Icons.search_outlined),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(() => _query = ''),
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in _categories)
              FilterChip(
                label: Text(category == 'All' ? 'All courses' : category),
                selected: _category == category,
                onSelected: (selected) => setState(() {
                  _category = selected ? category : 'All';
                  if (_category == 'All') {
                    // Keep All selected; categories are exclusive by design.
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 22),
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
          LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth >= 1180
                  ? 3
                  : constraints.maxWidth >= 760
                      ? 2
                      : 1;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  mainAxisSpacing: 20,
                  crossAxisSpacing: 20,
                  mainAxisExtent: 486,
                ),
                itemCount: visible.length,
                itemBuilder: (context, index) => _CourseCard(course: visible[index]),
              );
            },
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
        description: 'Use what you built in real robotics, AI, or embedded work.',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(32),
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
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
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
              if (constraints.maxWidth >= 760) {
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

  Widget _accountSection() {
    final auth = AuthScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'STUDENT PORTAL',
          style: TextStyle(
            color: scheme.primary,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.6,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your learning, your progress.',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          'Sign in to save your learning and see your wallet and course progress in one place.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (!auth.isAuthenticated) ...[
          const SizedBox(height: 22),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton(
                onPressed: () => Navigator.of(context).pushNamed('/sign-in'),
                child: const Text('Sign in'),
              ),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pushNamed('/sign-up'),
                child: const Text('Create account'),
              ),
            ],
          ),
        ],
      ],
    );

    final card = Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      color: scheme.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: auth.isAuthenticated && auth.user != null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Avatar(user: auth.user!, size: 54),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Welcome back',
                              style: TextStyle(
                                color: scheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              auth.user!.fullName,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              auth.user!.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Your wallet and course progress appear here after enrollment.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => auth.signOut(),
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Sign out'),
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lock_outline,
                    color: scheme.primary,
                    size: 30,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Sign in to your account',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create a free account to explore the catalogue and keep your learning.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      FilledButton(
                        onPressed: () => Navigator.of(context).pushNamed('/sign-in'),
                        child: const Text('Sign in'),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pushNamed('/sign-up'),
                        child: const Text('Sign up'),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 820) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              left,
              const SizedBox(height: 22),
              card,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: left),
            const SizedBox(width: 28),
            Expanded(flex: 4, child: card),
          ],
        );
      },
    );
  }

  Widget _contactFooter() {
    final scheme = Theme.of(context).colorScheme;
    final card = Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 820) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CONTACT',
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Questions before you enroll?',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'Reach the ROM Dynamics team for course formats, schedules, and enrollment support.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                _ContactLine(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: 'learn@romdynamics.com',
                ),
                const SizedBox(height: 10),
                _ContactLine(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: '09 2500 7400 8',
                ),
                const SizedBox(height: 10),
                _ContactLine(
                  icon: Icons.videocam_outlined,
                  label: 'Viber',
                  value: '09 2500 7400 8',
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CONTACT',
                      style: TextStyle(
                        color: scheme.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Questions before you enroll?',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Reach the ROM Dynamics team for course formats, schedules, and enrollment support.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 28),
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _ContactLine(
                      icon: Icons.email_outlined,
                      label: 'Email',
                      value: 'learn@romdynamics.com',
                    ),
                    const SizedBox(height: 10),
                    _ContactLine(
                      icon: Icons.phone_outlined,
                      label: 'Phone',
                      value: '09 2500 7400 8',
                    ),
                    const SizedBox(height: 10),
                    _ContactLine(
                      icon: Icons.videocam_outlined,
                      label: 'Viber',
                      value: '09 2500 7400 8',
                    ),
                  ],
                ),
              ),
            ],
          );
        },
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Wrap(
              spacing: 16,
              children: [
                Text('Courses'),
                Text('Sign in'),
                Text('Create account'),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _PrimaryHeader extends StatelessWidget implements PreferredSizeWidget {
  const _PrimaryHeader({
    required this.auth,
    required this.showMenu,
    required this.onSignIn,
    required this.onSignUp,
    required this.onSignOut,
  });

  final AuthController auth;
  final bool showMenu;
  final VoidCallback onSignIn;
  final VoidCallback onSignUp;
  final VoidCallback onSignOut;

  @override
  Size get preferredSize => const Size.fromHeight(74);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final signedIn = auth.isAuthenticated;
    return AppBar(
      leading: showMenu
          ? IconButton(
              tooltip: 'Open menu',
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: const Icon(Icons.menu_rounded),
            )
          : null,
      title: Row(
        children: [
          const BrandMark(size: 38),
          const SizedBox(width: 10),
          const Wordmark(),
        ],
      ),
      actions: [
        if (signedIn && auth.user != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Avatar(user: auth.user!, size: 38),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ] else ...[
          TextButton(
            onPressed: onSignIn,
            child: const Text('Sign in'),
          ),
          if (width >= 430)
            FilledButton(
              onPressed: onSignUp,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              ),
              child: const Text('Create account'),
            ),
        ],
        const SizedBox(width: 4),
      ],
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.width,
    required this.auth,
    required this.onHome,
    required this.onCourses,
    required this.onLearning,
    required this.onWallet,
    required this.onSupport,
    required this.onSignIn,
    required this.onSignUp,
    required this.onSignOut,
  });

  final double width;
  final AuthController auth;
  final VoidCallback onHome;
  final VoidCallback onCourses;
  final VoidCallback onLearning;
  final VoidCallback onWallet;
  final VoidCallback onSupport;
  final VoidCallback onSignIn;
  final VoidCallback onSignUp;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      color: scheme.surfaceContainerLowest,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(22),
              child: Row(
                children: [
                  const BrandMark(size: 40),
                  const SizedBox(width: 10),
                  const Wordmark(),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                'STUDENT PORTAL',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 6),
            _NavItem(
              icon: Icons.dashboard_outlined,
              label: 'Dashboard',
              selected: true,
              onTap: () => onHome,
            ),
            _NavItem(
              icon: Icons.book_online_outlined,
              label: 'Courses',
              onTap: () => onCourses,
            ),
            _NavItem(
              icon: Icons.handyman_outlined,
              label: 'Learning path',
              onTap: () => onLearning,
            ),
            _NavItem(
              icon: Icons.account_balance_wallet_outlined,
              label: 'Wallet',
              onTap: () => onWallet,
            ),
            _NavItem(
              icon: Icons.support_agent_outlined,
              label: 'Support',
              onTap: () => onSupport,
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: scheme.primary.withValues(alpha: 0.18)),
                ),
                child: auth.isAuthenticated && auth.user != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Avatar(user: auth.user!, size: 38),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  auth.user!.fullName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            auth.user!.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: () => onSignOut,
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: const Text('Sign out'),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Student portal',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sign in to see your wallet and saved courses.',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              FilledButton(
                                onPressed: onSignIn,
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                ),
                                child: const Text('Sign in'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: onSignUp,
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                ),
                                child: const Text('Sign up'),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 22),
              child: Text(
                'Need help? Email learn@romdynamics.com',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileDrawer extends StatelessWidget {
  const _MobileDrawer({
    required this.auth,
    required this.onHome,
    required this.onCourses,
    required this.onLearning,
    required this.onWallet,
    required this.onSupport,
    required this.onSignIn,
    required this.onSignUp,
    required this.onSignOut,
  });

  final AuthController auth;
  final VoidCallback onHome;
  final VoidCallback onCourses;
  final VoidCallback onLearning;
  final VoidCallback onWallet;
  final VoidCallback onSupport;
  final VoidCallback onSignIn;
  final VoidCallback onSignUp;
  final VoidCallback onSignOut;

  void _closeAndRun(BuildContext context, VoidCallback action) {
    Scaffold.of(context).closeDrawer();
    WidgetsBinding.instance.addPostFrameCallback((_) => action());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const BrandMark(size: 38),
                  const SizedBox(width: 10),
                  const Wordmark(),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close menu',
                    onPressed: () => _closeAndRun(context, () {}),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _NavItem(
              icon: Icons.dashboard_outlined,
              label: 'Dashboard',
              selected: true,
              onTap: () => _closeAndRun(context, onHome),
            ),
            _NavItem(
              icon: Icons.book_online_outlined,
              label: 'Courses',
              onTap: () => _closeAndRun(context, onCourses),
            ),
            _NavItem(
              icon: Icons.handyman_outlined,
              label: 'Learning path',
              onTap: () => _closeAndRun(context, onLearning),
            ),
            _NavItem(
              icon: Icons.account_balance_wallet_outlined,
              label: 'Wallet',
              onTap: () => _closeAndRun(context, onWallet),
            ),
            _NavItem(
              icon: Icons.support_agent_outlined,
              label: 'Support',
              onTap: () => _closeAndRun(context, onSupport),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: auth.isAuthenticated && auth.user != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Avatar(user: auth.user!, size: 40),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  auth.user!.fullName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            auth.user!.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 6),
                          TextButton.icon(
                            onPressed: () => _closeAndRun(context, onSignOut),
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: const Text('Sign out'),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sign in to your student portal',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Access your wallet and saved courses.',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              FilledButton(
                                onPressed: () => _closeAndRun(context, () => Navigator.of(context).pushNamed('/sign-in')),
                                child: const Text('Sign in'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () => _closeAndRun(context, () => Navigator.of(context).pushNamed('/sign-up')),
                                child: const Text('Sign up'),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Text(
                'learn@romdynamics.com',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer.withValues(alpha: 0.75)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 21,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                color: selected ? scheme.onSurface : scheme.onSurface,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.onExplore, required this.onSignUp});

  final VoidCallback onExplore;
  final VoidCallback onSignUp;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.primaryContainer.withValues(alpha: 0.82),
            scheme.surface,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.9)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 880) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 6, child: _HeroCopy(onExplore: onExplore, onSignUp: onSignUp)),
                const SizedBox(width: 32),
                Expanded(flex: 5, child: _HeroVisual(scheme: scheme)),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HeroCopy(onExplore: onExplore, onSignUp: onSignUp),
              const SizedBox(height: 24),
              _HeroVisual(scheme: scheme),
            ],
          );
        },
      ),
    );
  }
}

class _HeroCopy extends StatelessWidget {
  const _HeroCopy({required this.onExplore, required this.onSignUp});

  final VoidCallback onExplore;
  final VoidCallback onSignUp;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF0B7A55),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Robotics · AI · Embedded systems',
                style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Learn by building the machines of tomorrow.',
          style: text.headlineLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            height: 1.12,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Practical diplomas and classes in autonomous robotics, AI, and embedded systems — from first principles to production-ready systems.',
          style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: onExplore,
              icon: const Icon(Icons.grid_view_outlined),
              label: const Text('Explore courses'),
            ),
            OutlinedButton.icon(
              onPressed: onSignUp,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Create account'),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 28,
          runSpacing: 12,
          children: const [
            _Stat(value: '4', label: 'catalogued courses'),
            _Stat(value: '2', label: 'learning areas'),
            _Stat(value: 'Hands-on', label: 'labs and projects'),
          ],
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: scheme.primary,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _HeroVisual extends StatelessWidget {
  const _HeroVisual({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 0.98,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            bottom: 8,
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: scheme.outlineVariant),
              ),
            ),
          ),
          SizedBox(
            width: 330,
            height: 300,
            child: CustomPaint(painter: _RobotPainter(scheme: scheme)),
          ),
          Positioned(
            left: 4,
            top: 18,
            child: _FloatingCard(
              icon: Icons.radio_button_checked,
              title: 'Live lab',
              subtitle: 'ROS 2 · SLAM',
            ),
          ),
          Positioned(
            right: 0,
            bottom: 28,
            child: _FloatingCard(
              icon: Icons.visibility_outlined,
              title: 'Computer vision',
              subtitle: 'Detection · calibration',
            ),
          ),
          Positioned(
            left: 18,
            bottom: 96,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                'Embedded C++',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingCard extends StatelessWidget {
  const _FloatingCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 186,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: scheme.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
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

class _RobotPainter extends CustomPainter {
  const _RobotPainter({required this.scheme});

  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final primary = scheme.primary;
    final secondary = scheme.secondary;
    final surface = scheme.surface;

    final bodyPaint = Paint()..color = primary;
    final darkPaint = Paint()..color = secondary;
    final lightPaint = Paint()..color = surface.withValues(alpha: 0.95);
    final accentPaint = Paint()..color = const Color(0xFFFFD166);

    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.46),
      size.width * 0.34,
      Paint()..color = primary.withValues(alpha: 0.14),
    );

    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.31, size.height * 0.42, size.width * 0.38, size.height * 0.38),
      bodyPaint,
    );
    final headRect = Rect.fromLTWH(
      size.width * 0.35,
      size.height * 0.22,
      size.width * 0.3,
      size.height * 0.24,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(headRect, const Radius.circular(22)),
      darkPaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.16),
      size.width * 0.045,
      accentPaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.44, size.height * 0.32),
      size.width * 0.035,
      lightPaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.56, size.height * 0.32),
      size.width * 0.035,
      lightPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.47, size.height * 0.48, size.width * 0.06, size.height * 0.12),
      lightPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.36,
          size.height * 0.8,
          size.width * 0.28,
          size.height * 0.08,
        ),
        const Radius.circular(12),
      ),
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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

class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.course});

  final Course course;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      color: scheme.surfaceContainerLowest,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CourseDetailPage(course: course),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CourseCover(course: course, height: 166),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Text(
                        course.summary,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(Icons.schedule_outlined, size: 15, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 5),
                        Text(
                          course.duration,
                          style: text.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          Icons.smart_toy_outlined,
                          size: 15,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${course.modules.length} modules',
                          style: text.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          course.isClosed
                              ? 'Temporarily closed'
                              : course.lowestFee == null
                                  ? 'Contact to confirm'
                                  : 'From ${money(course.lowestFee!.amount)}',
                          style: text.labelMedium?.copyWith(
                            color: course.isClosed
                                ? scheme.error
                                : scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 19,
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
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        Flexible(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
