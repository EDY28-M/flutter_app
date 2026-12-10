import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application/core/app_theme.dart';
import 'package:flutter_application/core/fastgo_colors.dart';
import 'package:flutter_application/widgets/fastgo_backdrop.dart';

void main() {
  test('shopping theme is light and original orders theme stays dark', () {
    final shopping = AppTheme.light();
    final orders = AppTheme.dark();
    expect(shopping.brightness, Brightness.light);
    expect(shopping.extension<FastGoColors>(), FastGoColors.light);
    expect(orders.brightness, Brightness.dark);
    expect(orders.extension<FastGoColors>(), FastGoColors.dark);
  });

  testWidgets('orders surface overrides the shopping palette locally', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: FastGoLegacySurface(
          theme: AppTheme.dark(),
          child: Builder(
            builder: (context) {
              expect(FastGoColors.of(context), FastGoColors.dark);
              expect(Theme.of(context).brightness, Brightness.dark);
              return const Scaffold(body: Text('Pedidos'));
            },
          ),
        ),
      ),
    );
    expect(find.text('Pedidos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
