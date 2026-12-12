import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../core/fastgo_colors.dart';
import '../providers/favorites_provider.dart';
import '../services/favorites_service.dart';
import '../widgets/fastgo_ui.dart';
import 'stores_list_screen.dart';

class SavedStoresScreen extends StatefulWidget {
  const SavedStoresScreen({super.key});

  @override
  State<SavedStoresScreen> createState() => _SavedStoresScreenState();
}

class _SavedStoresScreenState extends State<SavedStoresScreen> {
  late Future<List<Map<String, dynamic>>> _saved = FavoritesService.list();

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final ids = context.watch<FavoritesProvider>();
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('Guardados'),
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _saved,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const FastGoLoading();
          }
          if (snapshot.hasError) {
            return FastGoEmptyState(
              icon: LucideIcons.wifiOff,
              title: 'No pudimos cargar tus tiendas',
              message: 'Intenta nuevamente.',
              onRetry: () => setState(() => _saved = FavoritesService.list()),
            );
          }
          final stores = (snapshot.data ?? [])
              .map(
                (e) => e['store'] is Map
                    ? Map<String, dynamic>.from(e['store'] as Map)
                    : e,
              )
              .where(
                (s) =>
                    s['id'] != null &&
                    s['name'] != null &&
                    (!ids.loaded || ids.isFavorite(s['id'].toString())),
              )
              .toList();
          if (stores.isEmpty) {
            return const FastGoEmptyState(
              icon: LucideIcons.heart,
              title: 'Tus favoritos estarán aquí',
              message: 'Guarda las tiendas que más te gustan.',
            );
          }
          return RefreshIndicator(
            onRefresh: () async {
              final request = FavoritesService.list();
              setState(() => _saved = request);
              await request;
            },
            child: ListView.separated(
              padding: FastGoUi.pagePadding(
                context,
              ).copyWith(top: 12, bottom: 24),
              itemCount: stores.length,
              separatorBuilder: (_, _) => const SizedBox(height: 20),
              itemBuilder: (_, i) =>
                  StoreCard(store: stores[i], categoryHint: 'tienda'),
            ),
          );
        },
      ),
    );
  }
}
