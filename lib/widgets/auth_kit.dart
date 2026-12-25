import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import 'fastgo_ui.dart';
import 'legal_sheets.dart';

/// Shared building blocks for the welcome → options → phone/email flow.
abstract final class AuthStyle {
  static const palette = FastGoColors.light;
  static const ink = Color(0xFF151311);
  static const border = Color(0xFFEDE6DF);
  static const fieldTint = Color(0xFFF7F3EF);
  static const radius = 14.0;
  static const buttonHeight = 56.0;

  static TextStyle headline(double size) => FastGoType.text(
    size,
    weight: FontWeight.w800,
    color: palette.text,
    height: 1.08,
    letterSpacing: -size * .035,
  );
}

/// Full-width pill used for every auth action: [dark] is the primary ink fill,
/// otherwise a white outlined card with a soft drop shadow.
class AuthButton extends StatelessWidget {
  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.dark = false,
    this.busy = false,
    this.horizontalPadding = 20,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? leading;
  final bool dark;
  final bool busy;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final bg = dark ? AuthStyle.ink : Colors.white;
    final fg = dark ? Colors.white : AuthStyle.ink;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AuthStyle.radius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2B1A10).withValues(alpha: dark ? .16 : .045),
            blurRadius: dark ? 14 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, AuthStyle.buttonHeight),
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: 14,
          ),
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: dark
              ? AuthStyle.ink.withValues(alpha: .55)
              : Colors.white,
          disabledForegroundColor: fg.withValues(alpha: dark ? .85 : .45),
          elevation: 0,
          side: dark ? null : const BorderSide(color: AuthStyle.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AuthStyle.radius),
          ),
          textStyle: FastGoType.text(16.5, weight: FontWeight.w600),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
              )
            else
              ?leading,
            if (busy || leading != null) const SizedBox(width: 12),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Back button on the left, support on the right.
class AuthTopBar extends StatelessWidget {
  const AuthTopBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          const FastGoBackButton(),
          const Spacer(),
          FastGoPressable(
            onTap: () => LegalSheets.showSupport(context),
            semanticLabel: 'Ayuda y soporte',
            child: SizedBox.square(
              dimension: 44,
              child: Center(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AuthStyle.palette.surfaceRaised,
                    border: Border.all(color: AuthStyle.palette.line),
                  ),
                  child: Icon(
                    LucideIcons.headset,
                    size: 19,
                    color: AuthStyle.palette.text,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Brand mark framed by a rounded hexagonal shield whose outline fades out
/// towards the bottom.
class AuthEmblem extends StatelessWidget {
  const AuthEmblem({super.key, this.width = 156});
  final double width;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.08;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: const _ShieldPainter(),
          child: Padding(
            padding: EdgeInsets.only(bottom: height * .06),
            child: Center(
              child: Image.asset(
                'assets/brand/fastgo_f_orange.png',
                height: height * .4,
                cacheHeight:
                    (height * .4 * MediaQuery.devicePixelRatioOf(context))
                        .round(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShieldPainter extends CustomPainter {
  const _ShieldPainter();

  static Path _shield(Size s, double inset) {
    final w = s.width, h = s.height;
    final pts = [
      Offset(w / 2, inset),
      Offset(w - inset, h * .25),
      Offset(w - inset, h * .7),
      Offset(w / 2, h - inset),
      Offset(inset, h * .7),
      Offset(inset, h * .25),
    ];
    final r = w * .1;
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final prev = pts[(i - 1 + pts.length) % pts.length];
      final cur = pts[i];
      final next = pts[(i + 1) % pts.length];
      final a = cur + _towards(cur, prev, r);
      final b = cur + _towards(cur, next, r);
      i == 0 ? path.moveTo(a.dx, a.dy) : path.lineTo(a.dx, a.dy);
      path.quadraticBezierTo(cur.dx, cur.dy, b.dx, b.dy);
    }
    return path..close();
  }

  static Offset _towards(Offset from, Offset to, double d) {
    final v = to - from;
    return v / v.distance * d;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final accent = AuthStyle.palette.accent;
    final rect = Offset.zero & size;
    final path = _shield(size, 4);
    Shader fade(double alpha, double end) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        accent.withValues(alpha: alpha),
        accent.withValues(alpha: alpha),
        accent.withValues(alpha: 0),
      ],
      stops: [0, end * .55, end],
    ).createShader(rect);
    canvas
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..shader = fade(.08, .78),
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..shader = fade(1, .82),
      );
  }

  @override
  bool shouldRepaint(_ShieldPainter oldDelegate) => false;
}

class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFCECE9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF2C8C2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              color: Color(0xFFB3261E),
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: FastGoType.text(
                13,
                weight: FontWeight.w500,
                color: const Color(0xFF8C1D18),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppleMark extends StatelessWidget {
  const AppleMark({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 3),
      child: SizedBox(
        width: 17,
        height: 20,
        child: CustomPaint(painter: AppleLogoPainter(color: Colors.white)),
      ),
    );
  }
}

const _googleLogoSvg = '''
<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
  <path d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92c-.26 1.37-1.04 2.53-2.21 3.31v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.09z" fill="#4285F4"/>
  <path d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z" fill="#34A853"/>
  <path d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l2.85-2.22.81-.62z" fill="#FBBC05"/>
  <path d="M12 5.38c1.62 0 3.06.56 4.21 1.66l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z" fill="#EA4335"/>
</svg>
''';

class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 20,
      child: SvgPicture.string(_googleLogoSvg, fit: BoxFit.contain),
    );
  }
}

/// Ink disc with a handset, as in the "continue with phone" row.
class PhoneMark extends StatelessWidget {
  const PhoneMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: const BoxDecoration(
        color: AuthStyle.ink,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.phone_rounded, size: 13, color: Colors.white),
    );
  }
}

enum FoodTileStyle { outlined, filled, raised, dashed }

/// Rounded tile from the food collage (outlined, brand-filled, raised white or
/// dashed); [child] sits inset by [inset] of the side.
class FoodTile extends StatelessWidget {
  const FoodTile({
    super.key,
    required this.side,
    required this.style,
    this.child,
    this.inset = .15,
  });

  final double side;
  final FoodTileStyle style;
  final Widget? child;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final accent = AuthStyle.palette.accent;
    return SizedBox.square(
      dimension: side,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(side * .3),
              color: style == FoodTileStyle.filled ? accent : Colors.white,
              border: style == FoodTileStyle.outlined
                  ? Border.all(color: accent, width: 3)
                  : null,
              boxShadow: style == FoodTileStyle.raised
                  ? [
                      BoxShadow(
                        color: const Color(0xFF2B1A10).withValues(alpha: .08),
                        blurRadius: 22,
                        offset: const Offset(0, 10),
                      ),
                    ]
                  : null,
            ),
          ),
          if (style == FoodTileStyle.dashed)
            SvgPicture.string(
              '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">'
              '<rect x="2" y="2" width="96" height="96" rx="29" fill="none" '
              'stroke="#F2A585" stroke-width="2.6" stroke-dasharray="6 6" '
              'stroke-linecap="round"/></svg>',
            ),
          if (child != null)
            Padding(padding: EdgeInsets.all(side * inset), child: child),
        ],
      ),
    );
  }
}
