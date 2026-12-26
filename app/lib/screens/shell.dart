import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../format.dart';

class Shell extends StatelessWidget {
  const Shell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  static const paths = ['/', '/activity', '/add', '/accounts', '/more'];

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final index = paths.indexOf(
      const {
            '/security',
            '/backup',
            '/import',
            '/budget',
            '/debt',
          }.contains(location)
          ? '/more'
          : location,
    );
    return Scaffold(
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index < 0 ? 0 : index,
        onDestinationSelected: (i) => context.go(paths[i]),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            label: t.home,
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            label: t.activity,
          ),
          NavigationDestination(
            icon: const Icon(Icons.add_circle, size: 36),
            label: t.add,
          ),
          NavigationDestination(
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: t.accounts,
          ),
          NavigationDestination(
            icon: const Icon(Icons.more_horiz),
            label: t.more,
          ),
        ],
      ),
    );
  }
}
