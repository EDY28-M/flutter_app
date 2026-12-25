import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_kit.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/legal_sheets.dart';
import 'email_login_screen.dart';
import 'phone_login_screen.dart';

/// The full sign-in screen: food collage plus every sign-in method.
class AuthOptionsScreen extends StatelessWidget {
  const AuthOptionsScreen({super.key});

  static const _palette = AuthStyle.palette;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _palette.surface,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final collageHeight = (constraints.maxHeight * .46).clamp(
              200.0,
              420.0,
            );
            return Stack(
              children: [
                SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      children: [
                        _FoodCollage(height: collageHeight),
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                24,
                                4,
                                24,
                                12 + MediaQuery.paddingOf(context).bottom,
                              ),
                              child: const _OptionsBody(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: topInset + 8,
                  left: 16,
                  child: const FastGoBackButton(floating: true),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OptionsBody extends StatelessWidget {
  const _OptionsBody();

  static const _palette = AuthStyle.palette;

  @override
  Widget build(BuildContext context) {
    final showApple =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);
    final width = MediaQuery.sizeOf(context).width;
    return Selector<AuthProvider, ({bool busy, String? error})>(
      selector: (_, a) => (busy: a.isLoading, error: a.error),
      builder: (context, state, _) {
        final busy = state.busy;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Un último paso\nte separa de pedir',
              textAlign: TextAlign.center,
              style: AuthStyle.headline((width * .08).clamp(25.0, 32.0)),
            ),
            const SizedBox(height: 10),
            Text(
              'Entra en segundos y pide lo que quieras.',
              textAlign: TextAlign.center,
              style: FastGoType.text(15, color: _palette.textTertiary),
            ),
            const SizedBox(height: 24),
            if (state.error != null) ...[
              AuthErrorBanner(message: state.error!),
              const SizedBox(height: 14),
            ],
            if (showApple) ...[
              AuthButton(
                label: 'Continuar con Apple',
                dark: true,
                leading: const AppleMark(),
                onPressed: busy ? null : () => _social(context, apple: true),
              ),
              const SizedBox(height: 12),
            ],
            AuthButton(
              label: 'Continuar con Google',
              leading: const GoogleMark(),
              busy: busy,
              onPressed: () => _social(context, apple: false),
            ),
            const SizedBox(height: 12),
            AuthButton(
              label: 'Continuar con celular',
              leading: const PhoneMark(),
              onPressed: busy
                  ? null
                  : () => _push(context, const PhoneLoginScreen()),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                // Riders and email customers share the email sign-in.
                onPressed: busy
                    ? null
                    : () => _push(context, const EmailLoginScreen()),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text.rich(
                  TextSpan(
                    style: FastGoType.text(14.5, color: _palette.textTertiary),
                    children: [
                      const TextSpan(text: '¿Repartidor o usas correo? '),
                      TextSpan(
                        text: 'Entrar',
                        style: FastGoType.text(
                          14.5,
                          weight: FontWeight.w700,
                          color: _palette.accentText,
                        ),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const LegalLinksText(compact: true),
          ],
        );
      },
    );
  }

  Future<void> _social(BuildContext context, {required bool apple}) async {
    final auth = context.read<AuthProvider>();
    final ok = apple
        ? await auth.signInWithApple()
        : await auth.signInWithGoogle();
    // The auth wrapper already swapped the shell underneath; drop the flow.
    if (ok && context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void _push(BuildContext context, Widget screen) {
    context.read<AuthProvider>().clearError();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}

/// Tilted grid of food tiles bleeding off the top and sides, fading into the
/// page at the bottom.
class _FoodCollage extends StatelessWidget {
  const _FoodCollage({required this.height});
  final double height;

  static const _angle = -.2;

  // (column, row, style, asset). Each row shifts left so the grid reads as a
  // diagonal; null assets are plain tiles that fill the gaps.
  static const _tiles = <(double, double, FoodTileStyle, String?)>[
    (.35, 0, FoodTileStyle.outlined, 'brand/welcome/croissant.png'),
    (1.35, -.05, FoodTileStyle.filled, 'photos/wings_1x1.webp'),
    (2.35, -.1, FoodTileStyle.filled, null),
    (-.05, 1, FoodTileStyle.filled, 'photos/pizza_1x1.webp'),
    (.95, .95, FoodTileStyle.raised, 'brand/welcome/burger.png'),
    (1.95, .9, FoodTileStyle.dashed, 'brand/welcome/fries.png'),
    (-.45, 2, FoodTileStyle.raised, null),
    (.55, 1.95, FoodTileStyle.dashed, 'photos/coffee_1x1.webp'),
    (1.55, 1.9, FoodTileStyle.raised, 'brand/welcome/lemonade.png'),
    (2.55, 1.85, FoodTileStyle.outlined, null),
  ];

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: ClipRect(
          child: LayoutBuilder(
            builder: (context, c) {
              final side = (c.maxWidth / 3.2).clamp(92.0, 150.0);
              final step = side * 1.1;
              final gridW = step * 3.6;
              final gridH = step * 3;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (c.maxWidth - gridW) / 2 + side * .12,
                    top: height - gridH - side * .05,
                    width: gridW,
                    height: gridH,
                    child: Transform.rotate(
                      angle: _angle,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          for (final (x, y, style, asset) in _tiles)
                            Positioned(
                              left: (x + .45) * step,
                              top: y * step,
                              child: _FoodTile(
                                side: side,
                                style: style,
                                asset: asset,
                                cacheWidth: (side * dpr).round(),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: height * .34,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AuthStyle.palette.surface.withValues(alpha: 0),
                            AuthStyle.palette.surface,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _FoodTile extends StatelessWidget {
  const _FoodTile({
    required this.side,
    required this.style,
    required this.asset,
    required this.cacheWidth,
  });

  final double side;
  final FoodTileStyle style;
  final String? asset;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final path = asset;
    final isPhoto = path != null && path.startsWith('photos/');
    return FoodTile(
      side: side,
      style: style,
      inset: isPhoto ? .17 : .15,
      child: path == null
          ? null
          : isPhoto
          ? _Plate(path: path, cacheWidth: cacheWidth)
          : Transform.rotate(
              // Upright food on the tilted grid.
              angle: -_FoodCollage._angle,
              child: Image.asset(
                'assets/$path',
                fit: BoxFit.contain,
                cacheWidth: cacheWidth,
              ),
            ),
    );
  }
}

/// Square photo cropped into a round plate with a white rim and soft shadow.
class _Plate extends StatelessWidget {
  const _Plate({required this.path, required this.cacheWidth});
  final String path;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .18),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(3.5),
        child: ClipOval(
          child: Image.asset(
            'assets/$path',
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
          ),
        ),
      ),
    );
  }
}
