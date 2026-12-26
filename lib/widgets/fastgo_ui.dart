import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';

/// Shared visual primitives for the customer app. Every screen is built
/// from these so the login palette (orange → rust → brown, white text,
/// yellow accents) stays consistent and no screen drifts on its own.
class FastGoUi {
  FastGoUi._();

  static EdgeInsets pagePadding(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return EdgeInsets.symmetric(horizontal: width < 380 ? 16 : 20);
  }

  static String money(dynamic value) {
    final amount = value is num ? value.toDouble() : double.tryParse('$value');
    return amount == null ? 'S/ —' : 'S/ ${amount.toStringAsFixed(2)}';
  }

  static double number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('$value') ?? 0;
  }

  /// Display face (Bricolage Grotesque) for titles, amounts and tabs.
  static TextStyle display(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double height = 1.05,
  }) {
    return FastGoType.display(
      size,
      weight: weight,
      height: height,
      color: color ?? FastGoColors.dark.text,
    );
  }

  static TextStyle heading(
    BuildContext context,
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double height = 1.05,
  }) {
    final palette = FastGoColors.of(context);
    return Theme.of(context).brightness == Brightness.dark
        ? display(
            size,
            weight: weight,
            color: color ?? palette.text,
            height: height,
          )
        : FastGoType.shopDisplay(
            size,
            weight: weight,
            color: color ?? palette.text,
            height: height,
          );
  }

  /// Real category photos bundled in assets/photos, matched by the
  /// category code or name. Returns null when there is no good match so
  /// the tile shows an empty photo slot instead of a misleading picture.
  static String? categoryPhoto(String codeOrName) {
    final key = codeOrName.toLowerCase();
    bool has(List<String> words) => words.any(key.contains);
    if (has(['farmac', 'botica', 'salud', 'pharm'])) {
      return 'assets/photos/pharmacy_1x1.webp';
    }
    if (has(['cafe', 'cafet'])) return 'assets/photos/coffee_1x1.webp';
    if (has(['pizza'])) return 'assets/photos/pizza_1x1.webp';
    if (has(['fast'])) return 'assets/photos/fries_1x1.webp';
    if (has(['licor', 'liquor', 'bebida', 'cerve'])) {
      return 'assets/photos/beer_1x1.webp';
    }
    if (has(['mascot', 'pet', 'veterin'])) {
      return 'assets/photos/dogfood_1x1.webp';
    }
    if (has([
      'tienda',
      'bodega',
      'market',
      'retail',
      'other',
      'abarrot',
      'store',
    ])) {
      return 'assets/photos/bread_1x1.webp';
    }
    if (has(['restaur', 'comida', 'pollo', 'burger', 'food'])) {
      return 'assets/photos/restaurant_1x1.webp';
    }
    if (has(['boutique', 'ropa', 'moda', 'fashion'])) {
      return 'assets/photos/boutique_1x1.webp';
    }
    if (has(['ferreter', 'hardware'])) {
      return 'assets/photos/ferreteria_1x1.webp';
    }
    if (has(['tecnolog', 'electr', 'tech'])) {
      return 'assets/photos/tecnologia_1x1.webp';
    }
    return null;
  }

  /// 4:3 crop of [categoryPhoto], for covers and wide cards.
  static String? categoryCover(String codeOrName) =>
      categoryPhoto(codeOrName)?.replaceFirst('_1x1', '_4x3');

  static final RegExp _whitespaceRe = RegExp(r'\s+');

  /// "The Burger Lab" → "BL". Shown where a store has no logo.
  static String initials(String name) {
    const skip = {'the', 'el', 'la', 'los', 'las', 'de', 'del', 'y'};
    final words = name
        .trim()
        .split(_whitespaceRe)
        .where((w) => w.isNotEmpty && !skip.contains(w.toLowerCase()))
        .toList();
    if (words.isEmpty) return 'F';
    final letters = words.take(2).map((w) => w.characters.first).join();
    return letters.toUpperCase();
  }
}

/// Clean white FastGo "F" mark.
class FastGoLogo extends StatelessWidget {
  final double height;
  final Color? color;

  const FastGoLogo({super.key, this.height = 27, this.color});

  @override
  Widget build(BuildContext context) {
    final cacheHeight = (height * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(1, 1024);
    return Image.asset(
      'assets/brand/fastgo_f_white.png',
      height: height,
      cacheHeight: cacheHeight,
      color: color,
      fit: BoxFit.contain,
      semanticLabel: 'FastGo',
    );
  }
}

/// Scales slightly while pressed. Used on every tappable card and button
/// so taps feel physical without any ripple or glow.
class FastGoPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;

  const FastGoPressable({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
  });

  @override
  State<FastGoPressable> createState() => _FastGoPressableState();
}

class _FastGoPressableState extends State<FastGoPressable> {
  bool _down = false;

  void _set(bool value) {
    if (widget.onTap == null || _down == value) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = AppMotion.reduceMotion(context);
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        child: AnimatedScale(
          scale: _down && !reduce ? AppMotion.pressScale : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Fades and lifts its child into place once, with an optional stagger.
class FastGoRise extends StatefulWidget {
  final Widget child;
  final int index;

  const FastGoRise({super.key, required this.child, this.index = 0});

  @override
  State<FastGoRise> createState() => _FastGoRiseState();
}

class _FastGoRiseState extends State<FastGoRise>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.entrance,
  );
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.entranceCurve,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.06),
    end: Offset.zero,
  ).animate(_curved);

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final delay = Duration(milliseconds: 60 * widget.index.clamp(0, 8));
    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      _timer = Timer(delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduceMotion(context)) return widget.child;
    return FadeTransition(
      opacity: _curved,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// Circular icon-only back button inside a 44×44 accessible touch target.
/// Set [floating] to `true` when placing on top of maps or cover photos.
class FastGoBackButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool floating;

  const FastGoBackButton({super.key, this.onPressed, this.floating = false});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FastGoPressable(
      onTap: onPressed ?? () => Navigator.maybePop(context),
      semanticLabel: 'Atrás',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: floating
                  ? (isDark
                        ? const Color(0xCC221610)
                        : colors.surfaceRaised.withValues(alpha: 0.94))
                  : colors.surfaceRaised,
              border: Border.all(
                color: floating
                    ? colors.line.withValues(alpha: 0.7)
                    : colors.line,
              ),
              boxShadow: floating
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Transform.translate(
              offset: const Offset(-1, 0),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: colors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating pill button (e.g. "Guardar", "Cerrar") for use on top of photos.
/// [active] turns the label and outline yellow ("Guardada").
class FastGoGlassButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool active;

  const FastGoGlassButton({
    super.key,
    required this.label,
    this.onPressed,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return FastGoPressable(
      onTap: onPressed,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? const Color(0x99221610)
              : active
              ? colors.accent.withValues(alpha: .10)
              : colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: active
                ? colors.accentText.withValues(alpha: .6)
                : colors.line,
          ),
        ),
        child: Text(
          label,
          style: FastGoType.text(
            14,
            weight: FontWeight.w600,
            color: active ? colors.accentText : colors.text,
          ),
        ),
      ),
    );
  }
}

class FastGoAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? eyebrow;
  final List<Widget> actions;
  final bool showBack;

  const FastGoAppBar({
    super.key,
    required this.title,
    this.eyebrow,
    this.actions = const [],
    this.showBack = true,
  });

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return AppBar(
      backgroundColor: Colors.transparent,
      automaticallyImplyLeading: false,
      leadingWidth: showBack ? 64 : 0,
      leading: showBack
          ? const Padding(
              padding: EdgeInsets.only(left: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FastGoBackButton(),
              ),
            )
          : null,
      centerTitle: false,
      titleSpacing: showBack ? 4 : 20,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (eyebrow != null)
            Text(
              eyebrow!,
              style: FastGoType.text(
                12,
                weight: FontWeight.w500,
                color: colors.textSecondary,
              ),
            ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FastGoUi.heading(context, 20),
          ),
        ],
      ),
      actions: actions,
    );
  }
}

/// Big page title like "Tu carrito" or "Pedidos", with an optional word
/// highlighted in yellow.
class FastGoPageTitle extends StatelessWidget {
  final String text;
  final String? highlight;
  final double size;

  const FastGoPageTitle(this.text, {super.key, this.highlight, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final base = FastGoUi.heading(
      context,
      size,
      color: colors.text,
      height: 1.05,
    );
    final h = highlight;
    if (h == null || !text.contains(h)) {
      return Text(text, style: base, semanticsLabel: text);
    }
    final start = text.indexOf(h);
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: h,
            style: base.copyWith(color: colors.accentText),
          ),
          TextSpan(text: text.substring(start + h.length)),
        ],
      ),
    );
  }
}

class FastGoSectionHeader extends StatelessWidget {
  final String title;
  final String? highlight;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool commerceScale;

  const FastGoSectionHeader({
    super.key,
    required this.title,
    this.highlight,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.commerceScale = false,
  });

  Widget _buildTitle(BuildContext context, FastGoColors colors) {
    final base = FastGoUi.heading(
      context,
      commerceScale ? FastGoType.shopSectionSize : 19.5,
      height: 1.1,
    );
    final h = highlight;
    if (h == null || h.isEmpty || !title.contains(h)) {
      return Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: base,
      );
    }
    final start = title.indexOf(h);
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: title.substring(0, start)),
          TextSpan(
            text: h,
            style: base.copyWith(color: colors.accentText),
          ),
          TextSpan(text: title.substring(start + h.length)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTitle(context, colors),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FastGoType.text(
                    commerceScale ? FastGoType.shopSupportingSize : 12.5,
                    color: colors.textSecondary,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null) ...[
          const SizedBox(width: 10),
          FastGoPressable(
            onTap: onAction,
            semanticLabel: actionLabel,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel!,
                    style: FastGoType.text(
                      commerceScale ? FastGoType.shopSupportingSize : 12.5,
                      weight: FontWeight.w700,
                      color: colors.accentText,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: colors.accentText,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class FastGoCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? borderColor;

  const FastGoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.radius = AppRadius.lg,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final card = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? colors.line),
      ),
      padding: padding,
      child: child,
    );
    if (onTap == null) return card;
    return FastGoPressable(onTap: onTap, child: card);
  }
}

/// Photo on a dark slot. While loading the slot stays empty; with no
/// photo it shows [fallbackAsset] or, failing that, a faded FastGo mark.
/// Never shows an icon.
class FastGoImage extends StatelessWidget {
  final String? url;
  final double width;
  final double height;
  final BorderRadius borderRadius;
  final IconData fallbackIcon;
  final String? fallbackAsset;
  final String? semanticLabel;
  final Duration? fadeInDuration;

  const FastGoImage({
    super.key,
    required this.url,
    required this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.sm)),
    this.fallbackIcon = Icons.image_outlined,
    this.fallbackAsset,
    this.semanticLabel,
    this.fadeInDuration,
  });

  /// Seed/placeholder-generator banners (e.g. `placehold.co/...?text=Store+portada`)
  /// come back as a real, loadable image, so a plain empty-string check lets
  /// them through as if they were a real photo. Filter by host and by the
  /// `text=` query param those generators share so the curated category
  /// fallback (`fallbackAsset`) is used instead.
  static bool _isPlaceholderPhoto(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    const placeholderHosts = {
      'placehold.co',
      'via.placeholder.com',
      'placeholder.com',
      'dummyimage.com',
      'fakeimg.pl',
    };
    if (placeholderHosts.any(uri.host.contains)) return true;
    return uri.queryParameters.containsKey('text');
  }

  static final RegExp _localPhotoRe = RegExp(
    r'^assets/photos/[a-zA-Z0-9_]+\.(webp|jpg|png)$',
  );

  Widget _buildImageContent({
    required double logicalW,
    required double dpr,
    required String? resolvedUrl,
    required bool localPhoto,
    required bool hasImage,
  }) {
    final memW = (logicalW * dpr).round().clamp(1, 1200);
    final memH = height.isFinite && height > 0
        ? (height * dpr).round().clamp(1, 1200)
        : null;
    // Constrain a single decode axis (the larger dimension) so ResizeImage
    // bounds memory without stretching non-matching aspect ratios under cover.
    final int? decodeWidth = memH == null || memW >= memH ? memW : null;
    final int? decodeHeight = decodeWidth == null ? memH : null;

    Widget fallback() => fallbackAsset == null
        ? Center(
            child: Opacity(
              opacity: .35,
              child: FastGoLogo(
                height: ((height.isFinite ? height : 120.0) * .26).clamp(
                  12.0,
                  30.0,
                ),
              ),
            ),
          )
        : Image.asset(
            fallbackAsset!,
            width: width,
            height: height,
            cacheWidth: decodeWidth,
            cacheHeight: decodeHeight,
            fit: BoxFit.cover,
          );

    final box = Container(
      width: width,
      height: height,
      color: FastGoColors.photoSlot,
      child: localPhoto
          ? Image.asset(
              url!,
              width: width,
              height: height,
              cacheWidth: decodeWidth,
              cacheHeight: decodeHeight,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback(),
            )
          : hasImage
          ? CachedNetworkImage(
              imageUrl: AppConfig.thumbnailUrl(
                resolvedUrl!,
                math.max(memW, memH ?? 0),
              ),
              width: width,
              height: height,
              memCacheWidth: decodeWidth,
              memCacheHeight: decodeHeight,
              fit: BoxFit.cover,
              fadeInDuration: fadeInDuration ?? AppMotion.imageFade,
              placeholder: (_, _) => const SizedBox.expand(),
              errorWidget: (_, _, _) => fallback(),
            )
          : fallback(),
    );

    final content = borderRadius == BorderRadius.zero
        ? box
        : ClipRRect(borderRadius: borderRadius, child: box);

    return Semantics(image: true, label: semanticLabel, child: content);
  }

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = AppConfig.resolveMediaUrl(url);
    final localPhoto = url != null && _localPhotoRe.hasMatch(url!);
    final hasImage = resolvedUrl != null && !_isPlaceholderPhoto(resolvedUrl);
    final dpr = MediaQuery.devicePixelRatioOf(context);

    if (width.isFinite && width > 0) {
      return _buildImageContent(
        logicalW: width,
        dpr: dpr,
        resolvedUrl: resolvedUrl,
        localPhoto: localPhoto,
        hasImage: hasImage,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final logicalW = maxW.isFinite && maxW > 0
            ? math.min(maxW, 600.0)
            : 600.0;
        return _buildImageContent(
          logicalW: logicalW,
          dpr: dpr,
          resolvedUrl: resolvedUrl,
          localPhoto: localPhoto,
          hasImage: hasImage,
        );
      },
    );
  }
}

class FastGoEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;

  const FastGoEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Opacity(opacity: 0.5, child: FastGoLogo(height: 40)),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: FastGoUi.heading(context, 20),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: FastGoType.text(
                14,
                color: colors.textSecondary,
                height: 1.45,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 18),
              FastGoOutlineButton(label: 'Reintentar', onPressed: onRetry),
            ],
          ],
        ),
      ),
    );
  }
}

class FastGoLoading extends StatelessWidget {
  const FastGoLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 26,
        height: 26,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: FastGoColors.of(context).accentText,
        ),
      ),
    );
  }
}

/// Orange primary action: "Agregar", "Continuar al pago", etc. An optional
/// [trailing] text (usually the total) sits at the right edge.
class FastGoPrimaryButton extends StatelessWidget {
  final String label;
  final String? trailing;
  final VoidCallback? onPressed;
  final bool loading;
  final double height;

  const FastGoPrimaryButton({
    super.key,
    required this.label,
    this.trailing,
    this.onPressed,
    this.loading = false,
    this.height = 52,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final enabled = onPressed != null && !loading;
    return FastGoPressable(
      onTap: enabled ? onPressed : null,
      semanticLabel: trailing == null ? label : '$label, $trailing',
      child: AnimatedOpacity(
        opacity: enabled || loading ? 1 : 0.5,
        duration: const Duration(milliseconds: 180),
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: loading
              ? Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: colors.onAccent,
                    ),
                  ),
                )
              : Row(
                  mainAxisAlignment: trailing == null
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FastGoType.text(
                          16,
                          weight: FontWeight.w700,
                          color: colors.onAccent,
                        ),
                      ),
                    ),
                    if (trailing != null)
                      Text(
                        trailing!,
                        style: FastGoType.text(
                          16,
                          weight: FontWeight.w700,
                          tabular: true,
                          color: colors.onAccent,
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Thin outline button with yellow text ("Agregar", "Repetir").
class FastGoOutlineButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool expand;
  final bool loading;

  const FastGoOutlineButton({
    super.key,
    required this.label,
    this.onPressed,
    this.expand = false,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final enabled = onPressed != null && !loading;
    return FastGoPressable(
      onTap: enabled ? onPressed : null,
      semanticLabel: label,
      child: Container(
        height: 44,
        width: expand ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.lineStrong),
        ),
        child: loading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.accentText,
                ),
              )
            : Text(
                label,
                style: FastGoType.text(
                  14,
                  weight: FontWeight.w600,
                  color: enabled ? colors.accentText : colors.textTertiary,
                ),
              ),
      ),
    );
  }
}

/// Solid brown strip pinned to the bottom (same brown the login gradient
/// ends on), holding the main action of a pushed screen.
class FastGoBottomBar extends StatelessWidget {
  final Widget child;

  const FastGoBottomBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: child,
        ),
      ),
    );
  }
}

/// Text tabs with a yellow underline on the selected one.
class FastGoTabs extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  const FastGoTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Padding(
                padding: EdgeInsets.only(
                  right: i == labels.length - 1 ? 0 : 20,
                ),
                child: Semantics(
                  selected: i == selected,
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: i == selected
                                ? colors.accentText
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Text(
                        labels[i],
                        style: FastGoUi.heading(
                          context,
                          17,
                          weight: FontWeight.w600,
                          color: i == selected
                              ? colors.text
                              : colors.textTertiary,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class FastGoPrice extends StatelessWidget {
  final dynamic current;
  final dynamic previous;
  final double size;

  const FastGoPrice({
    super.key,
    required this.current,
    this.previous,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final currentAmount = FastGoUi.number(current);
    final previousAmount = previous == null ? null : FastGoUi.number(previous);
    final hasPrevious =
        previousAmount != null && previousAmount > currentAmount;
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Text(
          FastGoUi.money(currentAmount),
          style: FastGoType.text(
            size,
            weight: FontWeight.w700,
            tabular: true,
            color: colors.accentText,
          ),
        ),
        if (hasPrevious)
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Text(
              FastGoUi.money(previousAmount),
              style: FastGoType.text(
                12,
                color: colors.textTertiary,
                decoration: TextDecoration.lineThrough,
                decorationColor: colors.textTertiary,
              ),
            ),
          ),
      ],
    );
  }
}

class FastGoStatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const FastGoStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: FastGoType.text(13, weight: FontWeight.w700, color: color),
    );
  }
}

/// Small info chip on the store header: "20–30 min", "4.6 puntuación",
/// "Envío gratis" (highlighted in yellow).
class FastGoChip extends StatelessWidget {
  final String label;
  final String? strong;
  final bool highlight;

  const FastGoChip({
    super.key,
    required this.label,
    this.strong,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0x80221610)
            : colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? colors.accentText.withValues(alpha: .55)
              : colors.line,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text.rich(
            TextSpan(
              children: [
                if (strong != null) ...[
                  TextSpan(
                    text: strong,
                    style: FastGoType.text(
                      13,
                      weight: FontWeight.w700,
                      tabular: true,
                      color: colors.text,
                    ),
                  ),
                  const TextSpan(text: ' '),
                ],
                TextSpan(text: label),
              ],
            ),
            style: highlight
                ? FastGoType.text(
                    13,
                    weight: FontWeight.w600,
                    color: colors.accentText,
                  )
                : FastGoType.text(13, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Orange "Ver carrito" bar with the item count in a dark box and the
/// running total on the right. Sits inside a [FastGoBottomBar].
class FastGoCartBar extends StatelessWidget {
  final int count;
  final double total;
  final VoidCallback onTap;
  final String label;

  const FastGoCartBar({
    super.key,
    required this.count,
    required this.total,
    required this.onTap,
    this.label = 'Ver carrito',
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final countLabel = count > 99 ? '99+' : '$count';
    final style = FastGoType.text(
      15,
      weight: FontWeight.w700,
      tabular: true,
      color: colors.onAccent,
    );
    return FastGoPressable(
      onTap: onTap,
      semanticLabel: '$label: $count productos, ${FastGoUi.money(total)}',
      child: Container(
        height: 52,
        padding: const EdgeInsets.fromLTRB(8, 0, 18, 0),
        decoration: BoxDecoration(
          color: colors.accent,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.background.withValues(alpha: .3),
                borderRadius: BorderRadius.circular(9),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Text(
                  countLabel,
                  key: ValueKey(countLabel),
                  style: style,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            Text(FastGoUi.money(total), style: style),
          ],
        ),
      ),
    );
  }
}

/// Card silhouette with the top-right and bottom-left corners cut on a
/// diagonal, used by the promo and the featured offer.
class FastGoCornerCut extends CustomClipper<Path> {
  final double cut;

  const FastGoCornerCut(this.cut);

  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width - cut, 0)
      ..lineTo(size.width, cut)
      ..lineTo(size.width, size.height)
      ..lineTo(cut, size.height)
      ..lineTo(0, size.height - cut)
      ..close();
  }

  @override
  bool shouldReclip(covariant FastGoCornerCut oldClipper) =>
      oldClipper.cut != cut;
}

/// Thin dashed yellow ring that turns very slowly behind a photo. Stays
/// still when the OS asks for reduced motion.
class FastGoDashedRing extends StatefulWidget {
  final double size;
  final Duration period;
  final Color color;

  const FastGoDashedRing({
    super.key,
    required this.size,
    this.period = const Duration(seconds: 40),
    this.color = const Color(0x66FFD700),
  });

  @override
  State<FastGoDashedRing> createState() => _FastGoDashedRingState();
}

class _FastGoDashedRingState extends State<FastGoDashedRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduceMotion(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _spin,
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(painter: _DashedCirclePainter(widget.color)),
      ),
    );
  }
}

class _DashedCirclePainter extends CustomPainter {
  final Color color;

  const _DashedCirclePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final radius = size.shortestSide / 2 - 1;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    const dash = 6.0;
    const gap = 5.0;
    final count = (2 * math.pi * radius / (dash + gap)).floor();
    if (count <= 0) return;
    final step = 2 * math.pi / count;
    final sweep = step * dash / (dash + gap);
    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect, i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedCirclePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Dashed hairline used above totals, like a printed receipt.
class FastGoDashedLine extends StatelessWidget {
  final Color? color;

  const FastGoDashedLine({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(
        painter: _DashedLinePainter(
          color ??
              (Theme.of(context).brightness == Brightness.dark
                  ? const Color(0x3DFFFFFF)
                  : FastGoColors.of(context).lineStrong),
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  final Color color;

  const _DashedLinePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 5.0;
    const gap = 4.0;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, 0.5),
        Offset(math.min(x + dash, size.width), 0.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}
