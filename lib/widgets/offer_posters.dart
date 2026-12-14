import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/app_theme.dart';
import '../core/fastgo_type.dart';
import 'fastgo_ui.dart';

/// One campaign poster built from live offer data.
@immutable
class OfferPoster {
  const OfferPoster({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.maxDiscount,
    required this.cta,
    required this.onTap,
    this.imageUrl,
    this.tint = const Color(0xFF241B17),
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final int maxDiscount;
  final String cta;
  final VoidCallback onTap;
  final String? imageUrl;

  /// Color the photo fades into behind the copy.
  final Color tint;
}

/// Swipeable, auto-advancing campaign posters for the home screen.
class OfferPosterCarousel extends StatefulWidget {
  const OfferPosterCarousel({super.key, required this.posters});

  final List<OfferPoster> posters;

  @override
  State<OfferPosterCarousel> createState() => _OfferPosterCarouselState();
}

class _OfferPosterCarouselState extends State<OfferPosterCarousel> {
  static const _interval = Duration(seconds: 5);

  final _controller = PageController(viewportFraction: .9);
  final _page = ValueNotifier<int>(0);
  Timer? _timer;
  bool _userDragging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant OfferPosterCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page.value >= widget.posters.length) _page.value = 0;
    _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (widget.posters.length < 2 || AppMotion.reduceMotion(context)) return;
    _timer = Timer.periodic(_interval, (_) => _advance());
  }

  void _advance() {
    // Skip while the user drags, or while the tab is offscreen.
    if (!mounted || _userDragging || !TickerMode.valuesOf(context).enabled) {
      return;
    }
    if (!_controller.hasClients) return;
    final next = (_page.value + 1) % widget.posters.length;
    _controller.animateToPage(
      next,
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
    final height = 208.0 * scale;
    return Column(
      children: [
        SizedBox(
          height: height,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification && n.dragDetails != null) {
                _userDragging = true;
              } else if (n is ScrollEndNotification && _userDragging) {
                _userDragging = false;
                // A manual swipe earns a full interval before auto-advance.
                _restartTimer();
              }
              return false;
            },
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.posters.length,
              onPageChanged: (i) => _page.value = i,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _PosterCard(poster: widget.posters[i]),
              ),
            ),
          ),
        ),
        if (widget.posters.length > 1) ...[
          const SizedBox(height: 12),
          ValueListenableBuilder<int>(
            valueListenable: _page,
            builder: (_, page, _) => Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.posters.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == page ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == page
                          ? const Color(0xFFD3420C)
                          : const Color(0x33241B17),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard({required this.poster});

  final OfferPoster poster;

  @override
  Widget build(BuildContext context) {
    final tint = poster.tint;
    return FastGoPressable(
      onTap: poster.onTap,
      semanticLabel:
          '${poster.title}. ${poster.subtitle}. Hasta ${poster.maxDiscount}% de descuento',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: tint),
              Positioned(
                top: 0,
                right: 0,
                bottom: 0,
                width: box.maxWidth * .62,
                child: FastGoImage(
                  url: poster.imageUrl,
                  width: box.maxWidth * .62,
                  height: box.maxHeight,
                  borderRadius: BorderRadius.zero,
                  fallbackAsset: 'assets/photos/burger_4x3.webp',
                ),
              ),
              // Photo melts into the solid tint under the copy.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0, .42, .68, 1],
                    colors: [
                      tint,
                      tint,
                      tint.withValues(alpha: .35),
                      tint.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 14,
                right: 14,
                child: _DiscountSticker(percent: poster.maxDiscount),
              ),
              // Positioned so the Stack's expand fit cannot widen the copy
              // into the sticker.
              Positioned(
                left: 18,
                top: 18,
                bottom: 16,
                width: box.maxWidth * .58,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      poster.eyebrow.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        11,
                        weight: FontWeight.w700,
                        letterSpacing: 1.1,
                        color: const Color(0xFFFFB48A),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      poster.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.display(
                        25,
                        weight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.02,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      poster.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        13,
                        color: const Color(0xD9FFFFFF),
                        height: 1.3,
                      ),
                    ),
                    const Spacer(),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                poster.cta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: FastGoType.text(
                                  13,
                                  weight: FontWeight.w700,
                                  color: const Color(0xFF241B17),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 22,
                              height: 22,
                              decoration: const BoxDecoration(
                                color: Color(0xFFD3420C),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                LucideIcons.arrowRight,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round price-tag sticker, slightly tilted like a shelf label.
class _DiscountSticker extends StatelessWidget {
  const _DiscountSticker({required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: .14,
      child: Container(
        width: 64,
        height: 64,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFFFD23F),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'HASTA',
                  style: FastGoType.text(
                    8,
                    weight: FontWeight.w800,
                    letterSpacing: .6,
                    color: const Color(0xFF241B17),
                  ),
                ),
                Text(
                  '-$percent%',
                  style: FastGoType.display(
                    19,
                    weight: FontWeight.w800,
                    color: const Color(0xFF241B17),
                    height: 1,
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
