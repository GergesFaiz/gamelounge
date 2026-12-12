import 'package:go_router/go_router.dart';

import '../features/auth/login_screen.dart';

/// Routes. Until auth lands (Task 5) every location redirects to the login screen.
GoRouter buildRouter() => GoRouter(
      initialLocation: '/login',
      redirect: (context, state) => state.matchedLocation == '/login' ? null : '/login',
      routes: [
        GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      ],
    );
