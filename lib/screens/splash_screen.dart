import 'dart:async';

import 'package:flutter/material.dart';
import '../core/fastgo_type.dart';
import '../widgets/fastgo_backdrop.dart';
import 'auth_wrapper.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _fastController;
  late AnimationController _goController;
  late AnimationController _outController;
  late Animation<double> _fastOpacity;
  late Animation<double> _goOpacity;
  late Animation<Offset> _goSlide;
  late Animation<double> _outOpacity;
  Timer? _goTimer;
  Timer? _outTimer;
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _fastController = AnimationController(
      duration: const Duration(milliseconds: 260),
      vsync: this,
    );
    _goController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _outController = AnimationController(
      duration: const Duration(milliseconds: 250),
      vsync: this,
    );

    _fastOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _fastController, curve: Curves.easeOut));
    _goOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _goController,
        curve: const Interval(0.0, 0.8, curve: Curves.easeOut),
      ),
    );
    _goSlide = Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _goController,
            curve: const Interval(0.1, 1.0, curve: Curves.easeOutCubic),
          ),
        );
    _outOpacity = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _outController, curve: Curves.easeIn));

    _fastController.forward();
    _goTimer = Timer(const Duration(milliseconds: 120), () {
      if (mounted) _goController.forward();
    });

    _outTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) _outController.forward();
    });

    _navTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (_, _, _) =>
                const FastGoBackdrop(child: AuthWrapper()),
            transitionsBuilder: (_, animation, _, child) {
              return FadeTransition(opacity: animation, child: child);
            },
            transitionDuration: const Duration(milliseconds: 250),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _goTimer?.cancel();
    _outTimer?.cancel();
    _navTimer?.cancel();
    _fastController.dispose();
    _goController.dispose();
    _outController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(color: Color(0xFFFAF5EF)),
        child: Center(
          child: FadeTransition(
            opacity: _outOpacity,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                FadeTransition(
                  opacity: _fastOpacity,
                  child: Text(
                    'Fast',
                    style: FastGoType.publicSans(
                      color: const Color(0xFF241B17),
                      fontSize: 56,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                SlideTransition(
                  position: _goSlide,
                  child: FadeTransition(
                    opacity: _goOpacity,
                    child: Text(
                      'Go',
                      style: FastGoType.publicSans(
                        color: const Color(0xFFD3420C),
                        fontSize: 56,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
