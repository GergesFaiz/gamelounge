import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_controller.dart';
import '../features/checkout/checkout_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/floor/floor_screen.dart';
import '../features/qr/qr_codes_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/shift/shift_screen.dart';
import '../features/staff/staff_detail_screen.dart';
import '../features/staff/staff_list_screen.dart';

/// Locations only owners and managers may open.
const managerOnly = ['/dashboard', '/staff', '/reports', '/qr'];

String homeFor(AuthState s) => s.role.canManage ? '/dashboard' : '/floor';

/// Where [location] must go given [auth]; null means stay.
String? authRedirect(AsyncValue<AuthState?> auth, String location, {String? Function()? takeReturnTo}) {
  if (!auth.hasValue && auth.isLoading) return location == '/splash' ? null : '/splash';
  final user = auth.value;
  if (user == null) return location == '/login' ? null : '/login';
  if (location == '/login' || location == '/splash') return takeReturnTo?.call() ?? homeFor(user);
  if (!user.role.canManage && managerOnly.any((p) => location == p || location.startsWith('$p/'))) return '/floor';
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);
  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(
      ref.read(authControllerProvider),
      state.matchedLocation,
      takeReturnTo: ref.read(authControllerProvider.notifier).takeReturnTo,
    ),
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/floor', builder: (context, state) => const FloorScreen()),
      GoRoute(path: '/dashboard', builder: (context, state) => const DashboardScreen()),
      GoRoute(path: '/reports', builder: (context, state) => const ReportsScreen()),
      GoRoute(path: '/qr', builder: (context, state) => const QrCodesScreen()),
      GoRoute(path: '/staff', builder: (context, state) => const StaffListScreen()),
      GoRoute(path: '/staff/:id', builder: (context, state) => StaffDetailScreen(staffId: state.pathParameters['id']!)),
      GoRoute(path: '/shift', builder: (context, state) => const ShiftScreen()),
      GoRoute(
        path: '/checkout/:sessionId',
        builder: (context, state) => CheckoutScreen(sessionId: state.pathParameters['sessionId']!),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
