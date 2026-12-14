import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';
import '../widgets/legal_sheets.dart';
import 'phone_login_screen.dart';
import 'email_login_screen.dart';

class _AppColors {
  static const peach = Color(0xFFFFE5D1);
  static const cream = Color(0xFFFAF5EF);
  static const accentText = Color(0xFFC23A0B);
  static const accent = Color(0xFFD3420C);
  static const white = Color(0xFFFFFFFF);
  static const ink = Color(0xFF241B17);
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_AppColors.peach, _AppColors.cream, _AppColors.cream],
          ),
        ),
        child: Stack(
          children: [
            _buildBackgroundOverlay(),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: _buildLogo(),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(
                              top: 24,
                              bottom: 8,
                            ),
                            child: _buildContent(context),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackgroundOverlay() {
    return Positioned.fill(
      child: RepaintBoundary(
        child: IgnorePointer(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final dpr = MediaQuery.devicePixelRatioOf(context);
              return Stack(
                children: [
                  Positioned(
                    top: 40,
                    left: 40,
                    child: _overlayImage(_overlayAssets[0], 120, true, dpr),
                  ),
                  Positioned(
                    top: 140,
                    right: -15,
                    child: Transform.rotate(
                      angle: 0.2,
                      child: _overlayImage(
                        _overlayAssets[1],
                        160,
                        false,
                        dpr,
                        12,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 240,
                    left: 25,
                    child: Transform.rotate(
                      angle: -0.08,
                      child: _overlayImage(_overlayAssets[2], 100, true, dpr),
                    ),
                  ),
                  Positioned(
                    top: 320,
                    right: 30,
                    child: Transform.rotate(
                      angle: -0.18,
                      child: _overlayImage(
                        _overlayAssets[3],
                        110,
                        false,
                        dpr,
                        10,
                      ),
                    ),
                  ),
                  CustomPaint(
                    size: Size(w, constraints.maxHeight * 0.5),
                    painter: const _PatternPainter(),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  static const _overlayAssets = [
    'assets/photos/burger_1x1.webp',
    'assets/photos/pizza_1x1.webp',
    'assets/photos/coffee_1x1.webp',
    'assets/photos/chicken_1x1.webp',
  ];

  Widget _overlayImage(
    String assetPath,
    double size,
    bool circle,
    double dpr, [
    double radius = 12,
  ]) {
    final cacheW = (size * dpr).round().clamp(1, 600);
    return ClipRRect(
      borderRadius: circle
          ? BorderRadius.circular(size / 2)
          : BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          assetPath,
          cacheWidth: cacheW,
          fit: BoxFit.cover,
          color: Colors.white.withValues(alpha: 0.2),
          colorBlendMode: BlendMode.modulate,
        ),
      ),
    );
  }

  Widget _buildLogo() {
    return Container(
      width: 80,
      height: 80,
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1E7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8DED5)),
      ),
      child: const Icon(Icons.speed, color: _AppColors.accent, size: 48),
    );
  }

  Widget _buildContent(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RichText(
              textAlign: TextAlign.center,
              text: TextSpan(
                style: FastGoType.publicSans(
                  color: const Color(0xFF241B17),
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                  letterSpacing: -0.5,
                ),
                children: [
                  const TextSpan(text: 'Obtén envíos '),
                  TextSpan(
                    text: 'GRATIS',
                    style: FastGoType.publicSans(
                      color: _AppColors.accentText,
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const TextSpan(text: ' en todo Tingo Maria'),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '*Válido para usuarios nuevos en FastGo',
              textAlign: TextAlign.center,
              style: FastGoType.publicSans(
                color: const Color(0xFF655A54),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 24),
            _buildAuthButtons(context),
            const SizedBox(height: 16),
            const LegalLinksText(),
            const SizedBox(height: 10),
            Selector<AuthProvider, bool>(
              selector: (_, auth) => auth.isLoading,
              builder: (context, isLoading, _) => TextButton.icon(
                // Riders share the email login; their role opens the console.
                onPressed: isLoading ? null : () => _navigateToEmailLogin(context),
                style: TextButton.styleFrom(
                  foregroundColor: _AppColors.ink,
                  minimumSize: const Size(44, 44),
                ),
                icon: const Icon(Icons.two_wheeler_rounded, size: 20),
                label: Text(
                  '¿Eres repartidor? Ingresa con tu correo',
                  style: FastGoType.publicSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _AppColors.ink,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthButtons(BuildContext context) {
    return Selector<AuthProvider, ({bool isLoading, String? error})>(
      selector: (_, auth) => (isLoading: auth.isLoading, error: auth.error),
      builder: (context, authState, _) {
        return Column(
          children: [
            if (authState.error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCE8E5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Color(0xFFB3261E),
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        authState.error!,
                        style: FastGoType.publicSans(
                          color: const Color(0xFFB3261E),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.iOS ||
                    defaultTargetPlatform == TargetPlatform.macOS)) ...[
              SignInWithAppleButton(
                onPressed: authState.isLoading
                    ? null
                    : () => _handleAppleSignIn(context),
                text: 'Continúa con Apple',
                height: 52,
                borderRadius: const BorderRadius.all(Radius.circular(14)),
              ),
              const SizedBox(height: 12),
            ],
            _AuthButton(
              label: 'Continúa con Google',
              leading: _GoogleLogo(),
              backgroundColor: Colors.white,
              textColor: _AppColors.ink,
              elevation: 8,
              onPressed: authState.isLoading
                  ? null
                  : () => _handleGoogleSignIn(context),
            ),
            const SizedBox(height: 12),
            _AuthButton(
              label: 'Continúa con tu celular',
              leading: const Icon(
                Icons.phone_iphone,
                size: 24,
                color: Colors.white,
              ),
              backgroundColor: _AppColors.accent,
              textColor: Colors.white,
              elevation: 8,
              onPressed: authState.isLoading
                  ? null
                  : () => _navigateToPhoneLogin(context),
            ),
            const SizedBox(height: 12),
            _AuthButton(
              label: 'Continúa con tu correo',
              leading: const Icon(Icons.mail, size: 24, color: _AppColors.ink),
              backgroundColor: _AppColors.white,
              textColor: _AppColors.ink,
              elevation: 8,
              onPressed: authState.isLoading
                  ? null
                  : () => _navigateToEmailLogin(context),
            ),
            const SizedBox(height: 12),
            _AuthButton(
              label: 'Explorar tiendas sin cuenta',
              leading: const Icon(
                Icons.explore_outlined,
                size: 22,
                color: _AppColors.accent,
              ),
              backgroundColor: const Color(0xFFFFFCF9),
              textColor: _AppColors.accent,
              border: Border.all(color: const Color(0xFFE8DED5)),
              elevation: 0,
              onPressed: authState.isLoading
                  ? null
                  : () => context.read<AuthProvider>().enterGuestMode(),
            ),
            const SizedBox(height: 12),
            _AuthButton(
              label: 'Otros métodos de ingreso',
              leading: null,
              backgroundColor: const Color(0xFFFFFCF9),
              textColor: _AppColors.ink,
              border: Border.all(color: const Color(0xFFE8DED5)),
              elevation: 0,
              onPressed: authState.isLoading
                  ? null
                  : () => _showOtherMethods(context),
            ),
            if (authState.isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: CircularProgressIndicator(color: _AppColors.accent),
              ),
          ],
        );
      },
    );
  }

  Future<void> _handleGoogleSignIn(BuildContext context) async {
    // AuthWrapper reacts to AuthProvider.isLoggedIn and swaps to MainShell.
    await context.read<AuthProvider>().signInWithGoogle();
  }

  Future<void> _handleAppleSignIn(BuildContext context) async {
    await context.read<AuthProvider>().signInWithApple();
  }

  void _navigateToPhoneLogin(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const PhoneLoginScreen()));
  }

  void _navigateToEmailLogin(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const EmailLoginScreen()));
  }

  void _showOtherMethods(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Otros métodos',
              style: FastGoType.publicSans(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.phone),
              title: const Text('Iniciar con celular'),
              onTap: () {
                Navigator.pop(ctx);
                if (context.mounted) _navigateToPhoneLogin(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.email),
              title: const Text('Iniciar con correo'),
              onTap: () {
                Navigator.pop(ctx);
                if (context.mounted) _navigateToEmailLogin(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  const _PatternPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFF0A77C).withValues(alpha: 0.12);
    const spacing = 24.0;
    for (var y = 0.0; y < size.height; y += spacing) {
      final offset = (y ~/ spacing).isOdd ? spacing * 0.5 : 0.0;
      for (var x = 0.0; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x + offset, y), 2.5, paint);
      }
    }
    final softPaint = Paint()
      ..color = const Color(0xFFF0A77C).withValues(alpha: 0.08);
    canvas.drawCircle(
      Offset(size.width * 0.15, size.height * 0.15),
      90,
      softPaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.88, size.height * 0.2),
      70,
      softPaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.28),
      110,
      softPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

const _googleLogoSvg = '''
<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
  <path d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92c-.26 1.37-1.04 2.53-2.21 3.31v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.09z" fill="#4285F4"/>
  <path d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z" fill="#34A853"/>
  <path d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l2.85-2.22.81-.62z" fill="#FBBC05"/>
  <path d="M12 5.38c1.62 0 3.06.56 4.21 1.66l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z" fill="#EA4335"/>
</svg>
''';

class _GoogleLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 20,
      child: SvgPicture.string(_googleLogoSvg, fit: BoxFit.contain),
    );
  }
}

class _AuthButton extends StatelessWidget {
  final String label;
  final Widget? leading;
  final Color backgroundColor;
  final Color textColor;
  final double elevation;
  final Border? border;
  final VoidCallback? onPressed;

  const _AuthButton({
    required this.label,
    this.leading,
    required this.backgroundColor,
    required this.textColor,
    this.elevation = 0,
    this.border,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(12),
      elevation: elevation,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: border,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          height: 56,
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FastGoType.publicSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SizedBox(width: double.infinity, height: 56, child: child);
  }
}
