import 'fastgo_ui.dart';

String? localStoreCover(Map<String, dynamic> store, String categoryHint) {
  final name = (store['name'] ?? '').toString().toLowerCase();
  final category = store['category'];
  final code =
      (category is Map ? category['name'] : store['category_name'])
          ?.toString() ??
      categoryHint;
  final kind = code.toLowerCase();
  if (store['directory_only'] != true) {
    return FastGoUi.categoryCover(code) ?? FastGoUi.categoryCover(categoryHint);
  }
  if (name.contains('cevich')) return 'assets/photos/local_ceviche.jpg';
  if (name.contains('selva')) return 'assets/photos/local_juane.jpg';
  final seed = name.codeUnits.fold<int>(0, (a, b) => a + b);
  final List<String> choices;
  if (kind.contains('farma')) {
    choices = [
      'pharmacy_16x9.webp',
      'sanitizer_4x3.webp',
      'local_cepillo.png',
      'pharmacy_4x3.webp',
    ];
  } else if (kind.contains('tienda')) {
    choices = ['rice_4x3.webp', 'local_leche.jpg', 'bread_4x3.webp'];
  } else if (kind.contains('cafe') || kind.contains('cafeter')) {
    choices = ['coffee_4x3.webp', 'croissant_4x3.webp'];
  } else if (kind.contains('restaur')) {
    choices = [
      'local_tacacho.jpg',
      'local_juane.jpg',
      'chicken_16x9.webp',
      'restaurant_16x9.webp',
    ];
  } else {
    return FastGoUi.categoryCover(code) ?? FastGoUi.categoryCover(categoryHint);
  }
  return 'assets/photos/${choices[seed % choices.length]}';
}
