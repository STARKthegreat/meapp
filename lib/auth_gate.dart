import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'main.dart';
import 'sign_in_page.dart';

/// Shows the sign-in page until a user is signed in, then that user's tasks.
class AuthGate extends StatefulWidget {
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;

  const AuthGate({super.key, required this.auth, required this.firestore});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Stream<User?> _authState = widget.auth.authStateChanges();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authState,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) return SignInPage(auth: widget.auth);
        return MyHomePage(
          // A different user must never inherit the previous user's state.
          key: ValueKey(user.uid),
          firestore: widget.firestore,
          userId: user.uid,
          onSignOut: widget.auth.signOut,
        );
      },
    );
  }
}
