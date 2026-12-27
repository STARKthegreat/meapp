import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

class SignInPage extends StatefulWidget {
  final FirebaseAuth auth;

  const SignInPage({super.key, required this.auth});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isCreatingAccount = false;
  bool _isBusy = false;
  String? _message;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String get _email => _emailController.text.trim();

  /// Runs an auth call and shows its outcome. On a successful sign-in AuthGate
  /// replaces this page, so it may be unmounted by the time the call returns.
  Future<void> _run(
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    setState(() {
      _isBusy = true;
      _message = null;
    });
    String? message = successMessage;
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      message = _errorMessage(e.code);
    }
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _message = message;
    });
  }

  void _submit() {
    if (_isBusy || !_formKey.currentState!.validate()) return;
    final password = _passwordController.text;
    _run(
      () => _isCreatingAccount
          ? widget.auth.createUserWithEmailAndPassword(
              email: _email,
              password: password,
            )
          : widget.auth.signInWithEmailAndPassword(
              email: _email,
              password: password,
            ),
    );
  }

  void _resetPassword() {
    if (_email.isEmpty) {
      setState(() => _message = 'Enter your email first.');
      return;
    }
    _run(
      () => widget.auth.sendPasswordResetEmail(email: _email),
      successMessage: 'If $_email has an account, a reset link is on its way.',
    );
  }

  String _errorMessage(String code) => switch (code) {
    'invalid-credential' ||
    'user-not-found' ||
    'wrong-password' => 'Wrong email or password.',
    'email-already-in-use' => 'That email already has an account. Sign in.',
    'invalid-email' => 'Enter a valid email address.',
    'weak-password' => 'Choose a stronger password.',
    'user-disabled' => 'This account has been disabled.',
    'too-many-requests' => 'Too many attempts. Try again later.',
    'network-request-failed' => 'No connection. Check your internet.',
    _ => 'Something went wrong. Try again. ($code)',
  };

  @override
  Widget build(BuildContext context) {
    final action = _isCreatingAccount ? 'Create account' : 'Sign in';
    return Scaffold(
      appBar: AppBar(title: Text(action)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: AutofillGroup(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _emailController,
                      decoration: const InputDecoration(labelText: 'Email'),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
                      validator: (value) =>
                          value!.trim().isEmpty ? 'Enter your email' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passwordController,
                      decoration: const InputDecoration(labelText: 'Password'),
                      obscureText: true,
                      autofillHints: [
                        _isCreatingAccount
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      validator: (value) =>
                          value!.isEmpty ? 'Enter your password' : null,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(_message!),
                        ),
                      ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _isBusy ? null : _submit,
                      child: Text(action),
                    ),
                    TextButton(
                      onPressed: _isBusy
                          ? null
                          : () => setState(() {
                              _isCreatingAccount = !_isCreatingAccount;
                              _message = null;
                            }),
                      child: Text(
                        _isCreatingAccount
                            ? 'I already have an account'
                            : 'I need an account',
                      ),
                    ),
                    if (!_isCreatingAccount)
                      TextButton(
                        onPressed: _isBusy ? null : _resetPassword,
                        child: const Text('Forgot password?'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
