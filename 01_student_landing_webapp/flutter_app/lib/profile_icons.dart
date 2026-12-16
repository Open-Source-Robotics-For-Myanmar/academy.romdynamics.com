// The 15 selectable profile icons stored as short names in PostgreSQL.

import 'package:flutter/material.dart';

const List<String> profileIconNames = <String>[
  'school',
  'science',
  'rocket',
  'code',
  'smart_toy',
  'engineering',
  'psychology',
  'computer',
  'hub',
  'memory',
  'precision_manufacturing',
  'menu_book',
  'auto_stories',
  'build',
  'explore',
];

IconData iconForName(String? name) {
  switch (name) {
    case 'science':
      return Icons.science_outlined;
    case 'rocket':
      return Icons.rocket_launch_outlined;
    case 'code':
      return Icons.code_outlined;
    case 'smart_toy':
      return Icons.smart_toy_outlined;
    case 'engineering':
      return Icons.engineering_outlined;
    case 'psychology':
      return Icons.psychology_outlined;
    case 'computer':
      return Icons.computer_outlined;
    case 'hub':
      return Icons.hub_outlined;
    case 'memory':
      return Icons.memory_outlined;
    case 'precision_manufacturing':
      return Icons.precision_manufacturing_outlined;
    case 'menu_book':
      return Icons.menu_book_outlined;
    case 'auto_stories':
      return Icons.auto_stories_outlined;
    case 'build':
      return Icons.build_outlined;
    case 'explore':
      return Icons.explore_outlined;
    case 'school':
    default:
      return Icons.school_outlined;
  }
}
