import 'package:flutter/material.dart';

/// Material 3 tokens shared by every admin screen.
class AdminColors {
  static const seed = Color(0xFF0056D2);
  static const canvas = Color(0xFFF7F9FC);
  static const success = Color(0xFF1E7E34);
  static const warning = Color(0xFFB26A00);
  static const danger = Color(0xFFB3261E);
}

class AdminSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double radius = 12;
  static const double navWidth = 240;
}

/// Constraint-driven navigation thresholds. The text scale is applied so that
/// enlarged text raises the width at which the persistent rail appears.
class AdminBreakpoints {
  static double scale(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1, 2);

  static const double persistentNav = 1000;

  static bool usePersistentNav(double width, double textScale) =>
      width >= persistentNav * textScale;

  static int columns(double width, double textScale) {
    final adjusted = width / textScale;
    if (adjusted >= 1200) return 4;
    if (adjusted >= 800) return 3;
    if (adjusted >= 520) return 2;
    return 1;
  }
}
