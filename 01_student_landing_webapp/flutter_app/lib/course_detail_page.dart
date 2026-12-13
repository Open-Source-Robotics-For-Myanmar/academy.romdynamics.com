/** Detailed course view with fees, modules, and enrollment guidance. */

import 'package:flutter/material.dart';

import 'auth_controller.dart';
import 'models.dart';
import 'widgets.dart';

class CourseDetailPage extends StatelessWidget {
  const CourseDetailPage({super.key, required this.course});

  final Course course;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final auth = AuthScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Course details'),
        leading: IconButton(
          tooltip: 'Back to courses',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CourseCover(course: course, height: 248),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 900;
                    final details = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Chip(
                              label: Text(course.category),
                              avatar: Icon(
                                _iconForCategory(course.category),
                                size: 18,
                              ),
                            ),
                            Chip(
                              avatar: const Icon(Icons.schedule_outlined, size: 18),
                              label: Text(course.duration),
                            ),
                            Chip(
                              avatar: Icon(
                                course.isClosed
                                    ? Icons.lock_outline
                                    : Icons.info_outline,
                                size: 18,
                              ),
                              label: Text(course.availabilityLabel),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          course.title,
                          style: text.headlineLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          course.summary,
                          style: text.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        if (course.modules.isNotEmpty) ...[
                          const SizedBox(height: 28),
                          Text(
                            'What you will learn',
                            style: text.titleLarge,
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < course.modules.length; i++) ...[
                            _ModuleRow(number: i + 1, title: course.modules[i]),
                            if (i != course.modules.length - 1) const SizedBox(height: 4),
                          ],
                        ] else ...[
                          const SizedBox(height: 24),
                          Text(
                            'Module outline coming soon',
                            style: text.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'The detailed module plan is being prepared by the academy team.',
                            style: text.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 28),
                        Text(
                          'Enrollment',
                          style: text.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Enrollment is handled by the academy team. Sign in to start your request, or contact us directly if you need help with format, schedule, or fees.',
                          style: text.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );

                    final sidebar = Card(
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                        side: BorderSide(color: scheme.outlineVariant),
                      ),
                      color: scheme.surfaceContainerLowest,
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Course fee',
                              style: text.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            if (course.fees.isEmpty)
                              Text(
                                'Contact to confirm',
                                style: text.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              )
                            else
                              for (final fee in course.fees)
                                _FeeRow(fee: fee),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                Icon(
                                  course.isClosed
                                      ? Icons.lock_outline
                                      : Icons.check_circle_outline,
                                  color: course.isClosed
                                      ? scheme.error
                                      : scheme.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    course.availabilityLabel,
                                    style: text.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            if (course.isClosed)
                              OutlinedButton(
                                onPressed: () => _showEnrollmentNote(context),
                                child: const Text('Contact admissions'),
                              )
                            else if (auth.isAuthenticated && auth.user != null)
                              FilledButton.icon(
                                onPressed: () => _showEnrollmentNote(context),
                                icon: const Icon(Icons.send_outlined),
                                label: const Text('Start enrollment request'),
                              )
                            else
                              Column(
                                children: [
                                  FilledButton.icon(
                                    onPressed: () =>
                                        Navigator.of(context).pushNamed('/sign-in'),
                                    icon: const Icon(Icons.login_outlined),
                                    label: const Text('Sign in to enroll'),
                                  ),
                                  const SizedBox(height: 10),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pushNamed('/sign-up'),
                                    child: const Text('Create a free account'),
                                  ),
                                ],
                              ),
                            const SizedBox(height: 14),
                            Text(
                              'Need a different format or schedule? Email learn@romdynamics.com.',
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );

                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: details),
                          const SizedBox(width: 28),
                          SizedBox(width: 360, child: sidebar),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        details,
                        const SizedBox(height: 24),
                        sidebar,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEnrollmentNote(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(
            'Enrollment is handled by the academy team. Please email learn@romdynamics.com for the next step.',
          ),
          backgroundColor: scheme.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  static IconData _iconForCategory(String category) {
    final value = category.toLowerCase();
    if (value.contains('artificial') || value.contains(' ai')) {
      return Icons.psychology_outlined;
    }
    if (value.contains('robot')) return Icons.smart_toy_outlined;
    if (value.contains('embedded')) return Icons.memory_outlined;
    return Icons.engineering_outlined;
  }
}

class _ModuleRow extends StatelessWidget {
  const _ModuleRow({required this.number, required this.title});

  final int number;
  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '$number',
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(
              title,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      ],
    );
  }
}

class _FeeRow extends StatelessWidget {
  const _FeeRow({required this.fee});

  final CourseFee fee;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(fee.mode, style: Theme.of(context).textTheme.bodyMedium),
                if (fee.basis.isNotEmpty)
                  Text(
                    'per ${fee.basis}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            money(fee.amount),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
