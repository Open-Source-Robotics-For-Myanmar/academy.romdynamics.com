import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design_system.dart';

/// Vector artwork uses a single coordinate system so narrow covers never
/// stretch the joints, circuit traces or chips.
class CourseArt extends StatelessWidget {
  const CourseArt({super.key, this.category, this.slug = ''});

  final String? category;
  final String slug;

  @override
  Widget build(BuildContext context) {
    final hero = category == null;
    final (color, icon) = switch (category) {
      'Artificial Intelligence' => (
        const Color(0xFF7542D7),
        Icons.hub_outlined,
      ),
      'Embedded Systems' ||
      'Electronics' => (const Color(0xFF008674), Icons.memory),
      'Linux' ||
      'Programming' ||
      'Software Engineering' => (const Color(0xFF205E96), Icons.terminal),
      'Mathematics' ||
      'Signal Processing' => (const Color(0xFFBE561B), Icons.show_chart),
      _ => (AppColors.seed, Icons.smart_toy_outlined),
    };
    final art = RepaintBoundary(
      child: CustomPaint(
        painter: _EngineeringPainter(color, icon, hero, slug),
        child: const SizedBox.expand(),
      ),
    );
    if (!hero) return art;
    return TweenAnimationBuilder<double>(
      duration: AppMotion.duration(context, 650),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0, end: 1),
      child: art,
      builder: (context, value, child) => Transform.translate(
        offset: Offset(0, 14 * (1 - value)),
        child: Opacity(opacity: value, child: child),
      ),
    );
  }
}

class _EngineeringPainter extends CustomPainter {
  const _EngineeringPainter(this.color, this.icon, this.hero, this.slug);
  final Color color;
  final IconData icon;
  final bool hero;
  final String slug;

  Color tint(double amount) => Color.lerp(Colors.white, color, amount)!;
  Color get dark => Color.lerp(color, const Color(0xFF041537), .55)!;
  Paint fill(Color color) => Paint()..color = color;
  Paint line(Color color, double width) => fill(color)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    if (!hero) {
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            colors: [tint(.08), tint(.22)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(bounds),
      );
    }
    canvas.translate(size.width / 2, size.height / 2);
    final scale = math.min(size.width / 530, size.height / 300);
    canvas.scale(scale);
    final dots = fill(color.withValues(alpha: .19));
    final extent = hero ? 240 : size.width / (2 * scale);
    for (double x = 0; x < extent; x += 20) {
      for (double y = -140; y <= 140; y += 20) {
        canvas.drawCircle(Offset(x, y), 1.2, dots);
        canvas.drawCircle(Offset(-x, y), 1.2, dots);
      }
    }
    for (final direction in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(direction, direction);
      for (int i = 0; i < 3; i++) {
        final y = i * 12.0;
        final path = Path()
          ..moveTo(50, y)
          ..lineTo(143 - y / 2, y)
          ..relativeLineTo(46, -46)
          ..relativeLineTo(58 - y, 0);
        canvas.drawPath(path, line(tint(.38), 1.6));
        canvas.drawCircle(Offset(247 - y * 1.5, y - 46), 4, fill(tint(.62)));
      }
      canvas.restore();
    }
    if (hero ||
        (icon == Icons.smart_toy_outlined &&
            !slug.contains('developer') &&
            !slug.contains('mobile') &&
            !slug.contains('second-year'))) {
      canvas.save();
      _arm(canvas);
      canvas.restore();
    } else {
      _processor(canvas);
    }
    if (hero) {
      _badge(canvas, const Offset(-184, -88), Icons.code_rounded, color);
      _badge(
        canvas,
        const Offset(184, -88),
        Icons.memory_rounded,
        const Color(0xFF008778),
      );
      _badge(
        canvas,
        const Offset(192, 62),
        Icons.hub_outlined,
        const Color(0xFF7244D7),
      );
    }
  }

  void _badge(Canvas canvas, Offset center, IconData symbol, Color ink) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 58, height: 58),
      const Radius.circular(16),
    );
    canvas.drawShadow(
      Path()..addRRect(rect),
      color.withValues(alpha: .32),
      7,
      false,
    );
    canvas.drawRRect(rect, fill(Colors.white));
    _symbol(canvas, center, symbol, 34, ink);
  }

  void _symbol(
    Canvas canvas,
    Offset center,
    IconData symbol,
    double size,
    Color ink,
  ) {
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(symbol.codePoint),
        style: TextStyle(
          fontFamily: symbol.fontFamily,
          fontSize: size,
          color: ink,
        ),
      ),
    )..layout();
    painter.paint(canvas, center - painter.size.center(Offset.zero));
    painter.dispose();
  }

  void _processor(Canvas canvas) {
    for (final y in [58.0, 30.0, 2.0]) {
      final diamond = Path()
        ..moveTo(0, y - 84)
        ..lineTo(147, y - 12)
        ..lineTo(0, y + 60)
        ..lineTo(-147, y - 12)
        ..close();
      canvas.drawPath(
        diamond,
        fill(y == 2 ? color : tint(y == 30 ? .48 : .26)),
      );
      canvas.drawPath(diamond, line(Colors.white, 3));
    }
    canvas.drawCircle(const Offset(0, -30), 75, fill(dark));
    canvas.drawCircle(const Offset(0, -38), 75, fill(Colors.white));
    canvas.drawCircle(const Offset(0, -38), 65, line(tint(.28), 3));
    _symbol(canvas, const Offset(0, -38), icon, 88, color);
    for (final x in [-1, 1]) {
      for (int i = 0; i < 3; i++) {
        canvas.drawCircle(
          Offset(x * (130.0 - i * 23), -42.0 - i * 12),
          6,
          fill(tint(.65)),
        );
      }
    }
  }

  void _arm(Canvas canvas) {
    // Ground rings, turntable and telescoping shoulder.
    const base = Offset(42, 98);
    for (final radius in [122.0, 150.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: base, width: radius * 2, height: radius * .58),
        line(tint(.37), 1.5),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(center: base, width: 186, height: 48),
      fill(tint(.32)),
    );
    void cylinder(
      double y,
      double width,
      double height,
      Color face,
      Color rim,
    ) {
      final rect = Rect.fromCenter(
        center: Offset(42, y),
        width: width,
        height: width * .24,
      );
      canvas.drawOval(rect.shift(Offset(0, height)), fill(rim));
      canvas.drawRect(Rect.fromLTWH(rect.left, y, width, height), fill(rim));
      canvas.drawOval(rect, fill(face));
    }

    cylinder(84, 152, 14, color, dark);
    cylinder(72, 129, 12, Colors.white, tint(.48));
    cylinder(45, 85, 25, tint(.72), color);
    const shoulder = Offset(42, 40);
    const elbow = Offset(92, -66);
    const wrist = Offset(-59, -96);
    const tool = Offset(-102, -51);
    void link(Offset start, Offset end, double width) {
      final vector = end - start;
      canvas.save();
      canvas.translate(start.dx, start.dy);
      canvas.rotate(vector.direction);
      final rect = Rect.fromLTWH(0, -width / 2, vector.distance, width);
      final panel = RRect.fromRectAndRadius(rect, const Radius.circular(14));
      canvas.drawRRect(panel.shift(const Offset(1, 5)), fill(dark));
      canvas.drawRRect(
        panel,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, tint(.08), tint(.38)],
            stops: const [0, .58, 1],
          ).createShader(rect),
      );
      canvas.drawRRect(panel, line(tint(.56), 1.5));
      canvas.drawLine(
        Offset(vector.distance * .32, 0),
        Offset(vector.distance * .68, 0),
        line(tint(.42), 5),
      );
      canvas.restore();
    }

    void pivot(Offset point, double radius) {
      canvas.drawCircle(point + const Offset(7, 4), radius, fill(dark));
      canvas.drawCircle(point, radius, fill(color));
      canvas.drawCircle(point, radius * .78, line(tint(.48), 1.6));
      canvas.drawCircle(point, radius * .55, fill(tint(.14)));
      canvas.drawCircle(point, radius * .32, fill(dark));
      canvas.drawCircle(point, radius * .2, fill(tint(.6)));
    }

    link(shoulder, elbow, 63);
    link(elbow, wrist, 47);
    link(wrist, tool, 27);
    pivot(shoulder, 37);
    pivot(elbow, 40);
    pivot(wrist, 26);
    pivot(tool, 17);
    canvas.translate(tool.dx, tool.dy);
    canvas.drawLine(const Offset(0, 15), const Offset(0, 33), line(dark, 12));
    for (final side in [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(0, 29)
          ..lineTo(34 * side, 42)
          ..relativeLineTo(0, 25)
          ..relativeLineTo(-7 * side, 7),
        line(dark, 8),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-16, 18, 32, 17),
        const Radius.circular(5),
      ),
      fill(color),
    );
    // Isometric workpiece.
    canvas.drawPath(
      Path()
        ..moveTo(-24, 61)
        ..lineTo(0, 49)
        ..lineTo(24, 61)
        ..lineTo(0, 74)
        ..close(),
      fill(AppColors.amber),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-24, 61)
        ..lineTo(0, 74)
        ..lineTo(0, 102)
        ..lineTo(-24, 89)
        ..close(),
      fill(const Color(0xFFFFAC21)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(24, 61)
        ..lineTo(0, 74)
        ..lineTo(0, 102)
        ..lineTo(24, 89)
        ..close(),
      fill(const Color(0xFFED7900)),
    );
  }

  @override
  bool shouldRepaint(_EngineeringPainter old) =>
      old.color != color ||
      old.icon != icon ||
      old.hero != hero ||
      old.slug != slug;
}
