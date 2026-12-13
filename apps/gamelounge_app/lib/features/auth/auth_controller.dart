import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';

import '../../app/providers.dart';

/// Who is signed in. Null state means signed out.
class AuthState {
  const AuthState({required this.userId, required this.name, required this.role, required this.shopId, required this.branchId, required this.branches});

  final String userId;
  final String name;
  final Role role;
  final String shopId;

  /// The branch this device works on; null only for a shop with no branches yet.
  final String? branchId;
  final List<Branch> branches;

  AuthState withBranch(String id) =>
      AuthState(userId: userId, name: name, role: role, shopId: shopId, branchId: id, branches: branches);
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState?>(AuthController.new);

class AuthController extends AsyncNotifier<AuthState?> {
  GlApi get _api => ref.read(apiProvider);

  @override
  Future<AuthState?> build() async {
    if (await ref.read(tokenStoreProvider).read() == null) return null;
    try {
      return await _load();
    } on SessionExpired {
      return null;
    } on ApiError catch (e) {
      if (e.status == 401) {
        await ref.read(tokenStoreProvider).clear();
        return null;
      }
      rethrow;
    }
  }

  /// Throws [ApiError] (401 for wrong credentials) or [ApiUnreachable]; the state is unchanged then.
  Future<void> login(String phone, String password) async {
    await _api.login(phone, password);
    state = AsyncData(await _load());
  }

  /// Switches the branch this device shows (owners and managers with several branches).
  void selectBranch(String id) {
    final s = state.value;
    if (s != null && s.branches.any((b) => b.id == id)) state = AsyncData(s.withBranch(id));
  }

  /// Where to go after the next sign-in, set when a session expired in the middle of something.
  String? returnTo;

  /// Returns [returnTo] once and forgets it.
  String? takeReturnTo() {
    final r = returnTo;
    returnTo = null;
    return r;
  }

  Future<void> logout() async {
    returnTo = null;
    await _api.logout();
    state = const AsyncData(null);
  }

  /// The refresh token was rejected somewhere: back to the login screen, then on to [returnTo].
  void sessionExpired({String? returnTo}) {
    this.returnTo = returnTo;
    state = const AsyncData(null);
  }

  Future<AuthState> _load() async {
    final me = await _api.me();
    final branches = await _api.branches();
    return AuthState(
      userId: me.userId,
      name: me.name,
      role: me.role,
      shopId: me.shopId,
      branchId: branches.isEmpty ? null : branches.first.id,
      branches: branches,
    );
  }
}
