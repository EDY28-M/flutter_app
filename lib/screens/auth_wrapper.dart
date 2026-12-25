import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/rider_session_provider.dart';
import 'main_shell.dart';
import 'rider/rider_home_screen.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<AuthProvider, RiderSessionProvider>(
      builder: (_, auth, rider, _) {
        // The session check reads local storage and finishes in a few frames;
        // show only the backdrop so the splash fades into it without a flash.
        if (auth.isCheckingAuth || rider.isChecking) {
          return const SizedBox.shrink();
        }
        // The rider console takes over the whole app while a rider session
        // exists; signing out of it returns to the customer app (if any).
        if (rider.isSignedIn) {
          return const RiderHomeScreen();
        }
        // Signed-out users browse as guests. Keyed by session so signing in
        // or out rebuilds the shell and reloads account data (carts, favs).
        return MainShell(key: ValueKey(auth.isLoggedIn));
      },
    );
  }
}
