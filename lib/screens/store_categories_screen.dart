import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/store_visuals.dart';

import 'store_catalog_screen.dart';

/// Entry point kept for existing navigation: a store now opens straight
/// into its page, where the product categories are tabs above the menu.
class StoreCategoriesScreen extends StatelessWidget {
  final Map<String, dynamic> store;

  const StoreCategoriesScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    if (store['directory_only'] == true) {
      final colors = FastGoColors.of(context);
      final name = store['name'] as String? ?? 'Comercio';
      final category = store['category'];
      final categoryName =
          (category is Map ? category['name'] as String? : null) ??
          store['category_name'] as String?;
      final image =
          (store['cover_image_url'] ??
                  store['banner_url'] ??
                  store['image_url'] ??
                  store['logo_url'])
              as String?;
      final fallback = localStoreCover(store, categoryName ?? 'tienda');
      final address = store['address'] as String? ?? '';
      final district = store['district'] as String? ?? 'Rupa-Rupa';
      final lat = store['latitude'];
      final lng = store['longitude'];
      final products = (store['preview_products'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      final topInset = MediaQuery.paddingOf(context).top;
      return Scaffold(
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            SizedBox(
              height: 210 + topInset,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (image != null && image.trim().isNotEmpty)
                    FastGoImage(
                      url: image,
                      width: double.infinity,
                      height: 210 + topInset,
                      borderRadius: BorderRadius.zero,
                      fallbackAsset: fallback,
                      semanticLabel: name,
                    )
                  else if (fallback != null)
                    Image.asset(
                      fallback,
                      cacheWidth:
                          (MediaQuery.sizeOf(context).width *
                                  MediaQuery.devicePixelRatioOf(context))
                              .round()
                              .clamp(1, 1200),
                      fit: BoxFit.cover,
                    )
                  else
                    ColoredBox(
                      color: colors.surfaceRaised,
                      child: Icon(
                        LucideIcons.store,
                        size: 64,
                        color: colors.accent,
                      ),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x66221610),
                          Color(0x00221610),
                          Color(0x99221610),
                        ],
                        stops: [0.0, 0.4, 1.0],
                      ),
                    ),
                  ),
                  Positioned(
                    top: topInset + 10,
                    left: 16,
                    child: const FastGoBackButton(floating: true),
                  ),
                  if (categoryName != null && categoryName.isNotEmpty)
                    Positioned(
                      bottom: 14,
                      left: 20,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xBF221610),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          categoryName,
                          style: FastGoType.text(
                            12,
                            weight: FontWeight.w600,
                            color: const Color(0xFFFFFCF9),
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(name, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 10),
                  Text(
                    '$address · $district, Leoncio Prado',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Comercio registrado en OpenStreetMap. Ubicación pendiente de confirmación por el establecimiento. Todavía no acepta pedidos en FastGo.',
                  ),
                  const SizedBox(height: 20),
                  if (lat is num && lng is num)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Ver en OpenStreetMap'),
                      onPressed: () async {
                        final url = Uri.https('www.openstreetmap.org', '/', {
                          'mlat': '$lat',
                          'mlon': '$lng',
                        }).replace(fragment: 'map=18/$lat/$lng');
                        if (!await launchUrl(
                              url,
                              mode: LaunchMode.externalApplication,
                            ) &&
                            context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('No se pudo abrir el mapa'),
                            ),
                          );
                        }
                      },
                    ),
                  const SizedBox(height: 12),
                  const Text('© OpenStreetMap contributors · ODbL'),
                  const SizedBox(height: 24),
                  Text(
                    'Catálogo referencial',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Precios de demostración y fotos ilustrativas. No disponible para compra.',
                  ),
                  const SizedBox(height: 12),
                  for (final product in products)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FastGoImage(
                                url: product['image_url'] as String?,
                                width: 100,
                                height: 100,
                                semanticLabel: product['name'] as String?,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      product['name'] as String? ?? 'Producto',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    Text(
                                      product['category_name'] as String? ?? '',
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      FastGoUi.money(product['price']),
                                      style: TextStyle(
                                        color: colors.accentText,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => showDialog<void>(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: const Text(
                                            'Producto de demostración',
                                          ),
                                          content: SingleChildScrollView(
                                            child: Text(
                                              product['description']
                                                      as String? ??
                                                  'Imagen referencial',
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context),
                                              child: const Text('Cerrar'),
                                            ),
                                          ],
                                        ),
                                      ),
                                      child: const Text('Fuente e imagen'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return StoreCatalogScreen(
      storeId: '${store['id']}',
      branchId: '${store['branch_id'] ?? ''}',
      storeName: store['name'] as String? ?? 'Tienda',
      store: store,
    );
  }
}
