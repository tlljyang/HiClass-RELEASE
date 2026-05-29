import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'screens/admin_screen.dart';
import 'screens/login_screen.dart';
import 'screens/query_screen.dart';
import 'screens/sudo_screen.dart';
import 'theme/app_theme.dart';

final _router = GoRouter(
  initialLocation: '/login',
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(path: '/query', builder: (context, state) => const QueryScreen()),
    GoRoute(path: '/admin', builder: (context, state) => const AdminScreen()),
    GoRoute(path: '/sudo', builder: (context, state) => const SudoScreen()),
  ],
);

class HiClassApp extends StatelessWidget {
  const HiClassApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'HiClass',
      theme: AppTheme.lightTheme,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}
