import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = GlLocalizations.of(context);
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    final password = _password.text;
    // Never leave a submitted password in the field (on web it would stay in a hidden DOM input).
    _password.clear();
    try {
      await ref.read(authControllerProvider.notifier).login(_phone.text, password);
      TextInput.finishAutofillContext();
    } on ApiError catch (e) {
      error = e.status == 401 ? t.loginWrongCredentials : errorText(e, t);
    } on ApiUnreachable catch (e) {
      error = errorText(e, t);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final startupFailed = ref.watch(authControllerProvider).hasError;
    final error = _error ?? (startupFailed ? t.errorUnreachable : null);
    String? required(String? v) => (v == null || v.trim().isEmpty) ? t.errorRequired : null;

    return Scaffold(
      key: const Key('login-screen'),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.sports_esports, size: 56, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(t.loginTitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 24),
                  TextFormField(
                    key: const Key('login-phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    decoration: InputDecoration(labelText: t.loginPhone, prefixIcon: const Icon(Icons.phone_android)),
                    validator: required,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('login-password'),
                    controller: _password,
                    obscureText: true,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(labelText: t.loginPassword, prefixIcon: const Icon(Icons.lock_outline)),
                    validator: required,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(error, key: const Key('login-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  PrimaryButton(key: const Key('login-submit'), label: t.loginSubmit, busy: _busy, onPressed: _submit),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
