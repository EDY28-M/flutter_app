import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/rider_session_provider.dart';
import 'welcome_screen.dart';
import 'main_shell.dart';
import 'rider/rider_home_screen.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<AuthProvider, RiderSessionProvider>(
      builder: (_, auth, rider, _) {
        if (auth.isCheckingAuth || rider.isChecking) {
          return Scaffold(
            body: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFEC5B13),
                    Color(0xFF9A3412),
                    Color(0xFF221610),
                  ],
                ),
              ),
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
          );
        }
        // The rider console takes over the whole app while a rider session
        // exists; signing out of it returns to the customer app (if any).
        if (rider.isSignedIn) {
          return const RiderHomeScreen();
        }
        if (auth.isLoggedIn) {
          return const MainShell();
        }
        return const WelcomeScreen();
      },
    );
  }
}
