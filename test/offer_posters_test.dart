import 'package:flutter/material.dart';
import 'package:flutter_application/widgets/offer_posters.dart';
import 'package:flutter_test/flutter_test.dart';

OfferPoster _poster(String title, VoidCallback onTap) => OfferPoster(
  eyebrow: 'Farmacia',
  title: title,
  subtitle: '3 productos en oferta',
  maxDiscount: 20,
  cta: 'Ver tienda',
  onTap: onTap,
);

Widget _host(List<OfferPoster> posters) => MaterialApp(
  home: Scaffold(body: OfferPosterCarousel(posters: posters)),
);

void main() {
  testWidgets('tapping a poster opens its own destination', (tester) async {
    final tapped = <String>[];
    await tester.pumpWidget(
      _host([
        _poster('Ofertas de hoy', () => tapped.add('all')),
        _poster('Botica Mi Farma', () => tapped.add('store')),
      ]),
    );

    expect(find.text('-20%'), findsWidgets);
    await tester.tap(find.text('Ofertas de hoy'));
    await tester.pumpAndSettle();
    expect(tapped, ['all']);
  });

  testWidgets('auto-advances to the next poster', (tester) async {
    await tester.pumpWidget(
      _host([_poster('Primero', () {}), _poster('Segundo', () {})]),
    );
    final view = tester.widget<PageView>(find.byType(PageView));

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(view.controller!.page, 1);
  });

  testWidgets('a single poster shows no page dots', (tester) async {
    await tester.pumpWidget(_host([_poster('Solo', () {})]));
    expect(find.byType(AnimatedContainer), findsNothing);
  });
}
