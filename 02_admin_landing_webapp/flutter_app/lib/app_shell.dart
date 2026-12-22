import 'package:flutter/material.dart';

import 'api_service.dart';
import 'design_system.dart';
import 'pages/dashboard_page.dart';
import 'pages/users_page.dart';
import 'pages/payments_page.dart';
import 'pages/rate_page.dart';
import 'pages/telegram_page.dart';
import 'pages/email_page.dart';
import 'pages/backups_page.dart';
import 'pages/outlines_page.dart';

class AdminShell extends StatefulWidget {
  final AdminApiService api;
  final Future<void> Function() onSignOut;

  const AdminShell({super.key, required this.api, required this.onSignOut});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _selected = 0;
  String _filter = 'all';

  void _navigate(int index, [String filter = 'all']) {
    if (index == _selected) return;
    setState(() {
      _selected = index;
      _filter = filter;
    });
  }

  static const _titles = <String>[
    'Overview',
    'User accounts',
    'Payments',
    'PCD rate',
    'Telegram',
    'Email',
    'Backups',
    'Courses',
  ];

  static const _icons = <IconData>[
    Icons.dashboard_outlined,
    Icons.people_outline,
    Icons.receipt_long_outlined,
    Icons.currency_exchange_outlined,
    Icons.telegram,
    Icons.email_outlined,
    Icons.backup_outlined,
    Icons.video_collection_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = AdminBreakpoints.scale(context);
        final extended = AdminBreakpoints.usePersistentNav(
          constraints.maxWidth,
          scale,
        );

        final persistent = constraints.maxWidth / scale >= 720;
        final navWidth = extended ? AdminSpace.navWidth * scale : 80.0;
        final destinations = <NavigationRailDestination>[
          for (var i = 0; i < _titles.length; i++)
            NavigationRailDestination(
              icon: Tooltip(message: _titles[i], child: Icon(_icons[i])),
              label: Text(_titles[i]),
            ),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Text(
              constraints.maxWidth / scale >= 440
                  ? 'ROM Dynamics · Admin'
                  : 'Admin',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: <Widget>[
              IconButton(
                tooltip: 'Sign out',
                icon: const Icon(Icons.logout_outlined),
                onPressed: widget.onSignOut,
              ),
              const SizedBox(width: AdminSpace.sm),
            ],
          ),
          drawer: persistent ? null : Drawer(child: _drawer()),
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (persistent)
                  SizedBox(
                    width: navWidth,
                    child: NavigationRail(
                      key: ValueKey(extended),
                      scrollable: true,
                      minExtendedWidth: navWidth,
                      extended: extended,
                      selectedIndex: _selected,
                      onDestinationSelected: _navigate,
                      destinations: destinations,
                    ),
                  ),
                if (persistent) const VerticalDivider(width: 1),
                Expanded(
                  child: AnimatedSwitcher(
                    layoutBuilder: (child, previous) => Stack(
                      fit: StackFit.expand,
                      children: [...previous, ?child],
                    ),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.015, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey<int>(_selected),
                      child: _page(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _drawer() {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(AdminSpace.md),
            child: Text(
              'Admin console',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: _titles.length,
              itemBuilder: (context, index) => ListTile(
                leading: Icon(_icons[index]),
                title: Text(_titles[index]),
                selected: _selected == index,
                onTap: () {
                  _navigate(index);
                  Navigator.of(context).pop();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _page() {
    switch (_selected) {
      case 1:
        return UsersPage(api: widget.api, initialStatus: _filter);
      case 2:
        return PaymentsPage(api: widget.api, initialStatus: _filter);
      case 3:
        return RatePage(api: widget.api);
      case 4:
        return TelegramPage(api: widget.api);
      case 5:
        return EmailPage(api: widget.api);
      case 6:
        return BackupsPage(api: widget.api);
      case 7:
        return OutlinesPage(api: widget.api);
      case 0:
      default:
        return DashboardPage(api: widget.api, onNavigate: _navigate);
    }
  }
}
