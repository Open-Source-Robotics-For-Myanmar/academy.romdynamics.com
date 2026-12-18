// First-load "Connecting" screen for the admin portal.

import 'package:flutter/material.dart';

import 'design_system.dart';

/// Shown on a cold start, then hands over to the admin portal.
class ConnectingSplash extends StatefulWidget {
  final VoidCallback onDone;
  final String title;
  final String message;
  final IconData icon;

  const ConnectingSplash({
    super.key,
    required this.onDone,
    this.title = 'ROM Learning Academy',
    this.message = 'Connecting',
    this.icon = Icons.admin_panel_settings_outlined,
  });

  @override
  State<ConnectingSplash> createState() => _ConnectingSplashState();
}

class _ConnectingSplashState extends State<ConnectingSplash>
    with SingleTickerProviderStateMixin {
  static const duration = Duration(milliseconds: 2200);

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: duration)
      ..forward();
    Future<void>.delayed(duration, () {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final scale = reduced
        ? 1.0
        : Tween<double>(begin: 0.92, end: 1.08)
              .animate(
                CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
              )
              .value;
    final dots = reduced ? 3 : (_controller.value * 12).floor() % 4;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF00347F), AdminColors.seed, Color(0xFF4A8CFF)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: _controller,
                  curve: const Interval(0, 0.22, curve: Curves.easeOut),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ScaleTransition(
                      scale: AlwaysStoppedAnimation<double>(scale),
                      child: Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.55),
                            width: 1.5,
                          ),
                        ),
                        child: Icon(widget.icon, size: 44, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: AdminSpace.xl),
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                          ),
                    ),
                    const SizedBox(height: AdminSpace.sm),
                    Text(
                      '${widget.message}${'.' * dots}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.82),
                      ),
                    ),
                    const SizedBox(height: AdminSpace.lg),
                    SizedBox(
                      width: 180,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AdminSpace.xs),
                        child: LinearProgressIndicator(
                          minHeight: 3,
                          backgroundColor: Colors.white.withValues(alpha: 0.2),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
