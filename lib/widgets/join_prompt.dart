import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';

import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';
import '../screens/auth_options_screen.dart';
import '../services/api_session.dart';
import 'auth_kit.dart';

/// Sign-up invitation shown to guests as a centered welcome dialog: once on
/// launch (with a cooldown) and whenever they try an account-bound action.
abstract final class JoinPrompt {
  // shortcut: mirrors app_backend LoyaltyService (200 signupBonusPoints at
  // 100 pointsPerSolRedeem, newUserFreeShippingDays); read them from the API
  // if they ever change per campaign.
  static const signupSoles = 2;
  static const freeShippingDays = 15;

  // Old key name kept so existing installs keep their cooldown.
  static const _lastShownKey = 'join_sheet_last_shown_ms';
  static const _cooldown = Duration(days: 3);
  static bool _open = false;

  static Future<void> show(BuildContext context, {String? reason}) async {
    if (_open) return;
    _open = true;
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Cerrar',
        barrierColor: const Color(0xFF241B17).withValues(alpha: .5),
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) => _JoinDialog(reason: reason),
        transitionBuilder: (_, animation, _, child) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: .92, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        ),
      );
    } finally {
      _open = false;
    }
  }

  /// Opens the invitation shortly after launch, at most once per [_cooldown].
  static Future<void> maybeShowOnLaunch(BuildContext context) async {
    final storage = ApiSession.secureStorage;
    final now = DateTime.now();
    try {
      final last = int.tryParse(await storage.read(key: _lastShownKey) ?? '');
      if (last != null &&
          now.difference(DateTime.fromMillisecondsSinceEpoch(last)) <
              _cooldown) {
        return;
      }
    } catch (_) {
      return; // Unreadable keychain: skip rather than nag on every launch.
    }
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!context.mounted ||
        !context.read<AuthProvider>().isGuest ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    unawaited(
      storage
          .write(key: _lastShownKey, value: '${now.millisecondsSinceEpoch}')
          .catchError((_) {}),
    );
    await show(context);
  }
}

class _JoinDialog extends StatelessWidget {
  const _JoinDialog({this.reason});
  final String? reason;

  static const _palette = AuthStyle.palette;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return Dialog(
      backgroundColor: _palette.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _WelcomeGift(),
              if (reason case final reason?) ...[
                // Why the dialog appeared; headlines carry no period.
                Text(
                  reason.replaceFirst(RegExp(r'\.$'), ''),
                  textAlign: TextAlign.center,
                  style: FastGoType.text(
                    14,
                    weight: FontWeight.w600,
                    color: _palette.textTertiary,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Regístrate y gana '),
                    TextSpan(
                      // Non-breaking space keeps "S/ 2" on one line.
                      text: 'S/\u00A0${JoinPrompt.signupSoles}',
                      style: TextStyle(color: _palette.accent),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: FastGoType.display(
                  narrow ? 24 : 27,
                  color: _palette.text,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'y envío gratis por ${JoinPrompt.freeShippingDays} días',
                textAlign: TextAlign.center,
                style: FastGoType.text(
                  16,
                  weight: FontWeight.w600,
                  color: _palette.textSecondary,
                ),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: () => Navigator.of(context)
                  ..pop()
                  ..push(
                    MaterialPageRoute(
                      builder: (_) => const AuthOptionsScreen(),
                    ),
                  ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AuthStyle.buttonHeight),
                  backgroundColor: _palette.accent,
                  foregroundColor: _palette.onAccent,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AuthStyle.radius),
                  ),
                  textStyle: FastGoType.text(16.5, weight: FontWeight.w700),
                ),
                child: const Text('Registrarme gratis'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: _palette.textSecondary,
                  minimumSize: const Size(44, 48),
                ),
                child: Text(
                  'Ahora no',
                  style: FastGoType.text(
                    15,
                    weight: FontWeight.w600,
                    color: _palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A gift box that drops in, shakes and bursts open with confetti, then
/// rests open. Recolored to FastGo from "Register User" by Muhammad Muhib
/// (Lottie Simple License, see assets/photos/CREDITOS.md).
class _WelcomeGift extends StatefulWidget {
  const _WelcomeGift();

  @override
  State<_WelcomeGift> createState() => _WelcomeGiftState();
}

class _WelcomeGiftState extends State<_WelcomeGift>
    with SingleTickerProviderStateMixin {
  // Composition frames (of 150): skip the lead-in confetti, rest on the
  // open box before the scene clears.
  static const _start = 30 / 150;
  static const _rest = 100 / 150;

  late final _controller = AnimationController(vsync: this, value: _rest);

  void _play(LottieComposition composition) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _controller
      ..duration = composition.duration
      ..value = _start
      ..animateTo(_rest);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Short phones get a smaller gift so the dialog still fits.
    final side = (MediaQuery.sizeOf(context).height * .28).clamp(140.0, 200.0);
    return ExcludeSemantics(
      child: Center(
        child: SizedBox.square(
          dimension: side,
          child: RepaintBoundary(
            child: Lottie.asset(
              'assets/animations/welcome_gift.json',
              controller: _controller,
              onLoaded: _play,
              fit: BoxFit.contain,
              frameRate: FrameRate.composition,
              renderCache: RenderCache.drawingCommands,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
