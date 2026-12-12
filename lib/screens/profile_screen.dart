import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/favorites_provider.dart';
import '../providers/orders_provider.dart';
import '../providers/shell_navigation.dart';
import '../services/address_service.dart';
import '../services/loyalty_service.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/fastgo_ui.dart';
import 'addresses_screen.dart';
import 'saved_stores_screen.dart';
import 'auth_wrapper.dart';

/// Keep in sync with `version:` in pubspec.yaml.
const _appVersion = '1.0.0';

/// "Cuenta": who is signed in, their addresses, orders and points, and
/// sign-out. Only rows backed by real data or a real screen are shown.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _loyalty;
  int? _addressCount;
  int _addressRequest = 0;

  @override
  void initState() {
    super.initState();
    AddressService.changes.addListener(_loadAddresses);
    _refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ordersProvider = context.read<OrdersProvider>();
      if (!ordersProvider.hasLoaded && !ordersProvider.isLoading) {
        ordersProvider.load();
      }
    });
  }

  @override
  void dispose() {
    AddressService.changes.removeListener(_loadAddresses);
    super.dispose();
  }

  Future<void> _refresh() async {
    await Future.wait([_loadLoyalty(), _loadAddresses()]);
  }

  Future<void> _loadLoyalty() async {
    try {
      final data = await LoyaltyService.getMyLoyalty();
      if (mounted) setState(() => _loyalty = data);
    } catch (_) {
      // Points are optional: the row simply stays hidden.
    }
  }

  Future<void> _loadAddresses() async {
    final request = ++_addressRequest;
    try {
      final list = await AddressService.getMyAddresses();
      if (mounted && request == _addressRequest) {
        setState(() => _addressCount = list.length);
      }
    } catch (_) {
      // Keep the row without a count.
    }
  }

  Future<void> _openAddresses() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddressesScreen()),
    );
    if (mounted) _loadAddresses();
  }

  Future<void> _logout(BuildContext context) async {
    final cart = context.read<CartProvider>();
    final favorites = context.read<FavoritesProvider>();
    final shellNav = context.read<ShellNavigation>();
    await context.read<AuthProvider>().signOut();
    cart.clear();
    favorites.clear();
    shellNav.reset();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthWrapper()),
      (route) => false,
    );
  }

  void _showInfoSheet(BuildContext context, String title, String body) {
    showModalBottomSheet(
      context: context,
      backgroundColor: FastGoColors.of(context).surfaceRaised,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: FastGoType.shopDisplay(
                  22,
                  color: FastGoColors.of(context).text,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                body,
                style: FastGoType.text(
                  14,
                  height: 1.5,
                  color: FastGoColors.of(context).textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FastGoColors.of(context).accent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Entendido',
                    style: FastGoType.text(
                      15,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    final points =
        _loyalty?['points_balance'] ??
        _loyalty?['points'] ??
        _loyalty?['balance'] ??
        _loyalty?['available_points'];
    final tier =
        _loyalty?['level_label'] ??
        _loyalty?['tier_name'] ??
        _loyalty?['level_name'];

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: colors.accent,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(padding.left, 14, padding.right, 112),
            children: [
              Row(
                children: [
                  const FastGoPageTitle('Cuenta', size: 28),
                  const Spacer(),
                  FastGoLogo(height: 24, color: colors.accent),
                ],
              ),
              const SizedBox(height: 22),
              Selector<AuthProvider, Map<String, dynamic>?>(
                selector: (_, auth) => auth.user,
                builder: (context, user, _) {
                  final firstName =
                      (user?['first_name'] as String?)?.trim() ?? '';
                  final lastName =
                      (user?['last_name'] as String?)?.trim() ?? '';
                  final fullName = '$firstName $lastName'.trim();
                  final email = (user?['email'] as String?)?.trim();
                  final phone = (user?['phone_e164'] as String?)?.trim();
                  final photoUrl = (user?['photo_url'] as String?)?.trim();
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.line,
                        ),
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.accent.withValues(alpha: .065),
                          ),
                          child: photoUrl != null && photoUrl.isNotEmpty
                              ? FastGoImage(
                                  url: photoUrl,
                                  width: 60,
                                  height: 60,
                                  borderRadius: BorderRadius.zero,
                                  semanticLabel: fullName.isEmpty
                                      ? 'Tu foto'
                                      : fullName,
                                )
                              : Text(
                                  fullName.isEmpty
                                      ? 'F'
                                      : FastGoUi.initials(fullName),
                                  style: FastGoType.shopDisplay(
                                    24,
                                    color: colors.accentText,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fullName.isEmpty ? 'Tu cuenta' : fullName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: FastGoType.shopDisplay(
                                23,
                                color: colors.text,
                                height: 1.15,
                              ),
                            ),
                            for (final line in [email, phone])
                              if (line != null && line.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  line,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: FastGoType.text(
                                    13,
                                    tabular: true,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (points != null) ...[
                const SizedBox(height: 18),
                _LoyaltySummary(points: '$points', tier: tier?.toString()),
              ],
              const SizedBox(height: 24),
              _Section(
                title: 'Tus servicios',
                rows: [
                  _Row(
                    icon: LucideIcons.mapPin,
                    label: 'Direcciones',
                    subtitle: 'Lugares de entrega',
                    value: _addressCount == null
                        ? null
                        : _addressCount == 0
                        ? 'Agregar'
                        : _addressCount == 1
                        ? '1 guardada'
                        : '$_addressCount guardadas',
                    highlight: _addressCount == 0,
                    onTap: _openAddresses,
                  ),
                  Selector<OrdersProvider, int>(
                    selector: (_, orders) => orders.active.length,
                    builder: (context, activeOrders, _) => _Row(
                      icon: LucideIcons.receiptText,
                      label: 'Mis pedidos',
                      subtitle: 'Seguimiento e historial',
                      value: activeOrders > 0 ? '$activeOrders en curso' : null,
                      highlight: activeOrders > 0,
                      onTap: () =>
                          context.read<ShellNavigation>().goTo(NavItem.orders),
                    ),
                  ),
                  Selector<FavoritesProvider, int?>(
                    selector: (_, favorites) => favorites.loaded
                        ? favorites.favoriteStoreIds.length
                        : null,
                    builder: (context, count, _) => _Row(
                      icon: LucideIcons.heart,
                      label: 'Tiendas guardadas',
                      subtitle: 'Tus favoritos',
                      value: count == null ? null : '$count',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SavedStoresScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _Section(
                title: 'Información legal',
                rows: [
                  _Row(
                    icon: LucideIcons.fileText,
                    label: 'Términos y Condiciones',

                    onTap: () => _showInfoSheet(
                      context,
                      'Términos y Condiciones',
                      'Bienvenido a FastGo. Al utilizar nuestra aplicación de entregas en Tingo María, aceptas cumplir con nuestros términos de servicio. Nos comprometemos a conectar a los usuarios con los mejores comercios y repartidores locales con tarifas transparentes y tiempos de entrega estimados y precisos.',
                    ),
                  ),
                  _Row(
                    icon: LucideIcons.shield,
                    label: 'Política de Privacidad',

                    onTap: () => _showInfoSheet(
                      context,
                      'Política de Privacidad',
                      'En FastGo protegemos tu privacidad y la seguridad de tus datos personales. Tu información de contacto y direcciones de entrega se utilizan exclusivamente para procesar tus pedidos y coordinar las entregas con los repartidores asignados en tu zona.',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Divider(height: 1, color: colors.line),
              FastGoPressable(
                semanticLabel: 'Cerrar sesión',
                onTap: () => _logout(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.logOut,
                        size: 21,
                        color: colors.cancelled,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'Cerrar sesión',
                          style: FastGoType.text(
                            14,
                            weight: FontWeight.w600,
                            color: colors.cancelled,
                          ),
                        ),
                      ),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 17,
                        color: colors.cancelled,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'FastGo · Versión $_appVersion',
                textAlign: TextAlign.center,
                style: FastGoType.text(
                  11,
                  color: colors.textSecondary,
                  tabular: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Account points are a read-only summary of the real loyalty response.
class _LoyaltySummary extends StatelessWidget {
  const _LoyaltySummary({required this.points, this.tier});
  final String points;
  final String? tier;

  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.star, size: 22, color: c.accentText),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Puntos FastGo',
                  style: FastGoType.text(
                    13,
                    weight: FontWeight.w600,
                    color: c.text,
                  ),
                ),
                if (tier != null && tier!.isNotEmpty)
                  Text(
                    'Nivel $tier',
                    style: FastGoType.text(12, color: c.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '$points pts',
              textAlign: TextAlign.end,
              style: FastGoType.text(
                19,
                weight: FontWeight.w700,
                color: c.accentText,
                tabular: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> rows;

  const _Section({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            title,
            style: FastGoType.text(
              15,
              weight: FontWeight.w700,
              color: FastGoColors.of(context).text,
            ),
          ),
        ),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: FastGoColors.of(context).surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                rows[i],
                if (i < rows.length - 1)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 36,
                    color: FastGoColors.of(context).line,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final String? subtitle;
  final bool highlight;
  final VoidCallback? onTap;

  const _Row({
    required this.icon,
    required this.label,
    this.value,
    this.subtitle,
    this.highlight = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final row = Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          SizedBox(width: 24, child: Icon(icon, size: 21, color: colors.text)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: FastGoType.shopDisplay(
                    15,
                    color: colors.text,
                    weight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: FastGoType.text(
                      12,
                      color: colors.textSecondary,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 85),
              child: Text(
                value!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: FastGoType.text(
                  12,
                  weight: highlight ? FontWeight.w600 : FontWeight.w400,
                  color: highlight ? colors.accentText : colors.textSecondary,
                ),
              ),
            ),
          ],
          if (onTap != null) ...[
            const SizedBox(width: 6),
            Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: colors.textTertiary,
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return FastGoPressable(onTap: onTap, semanticLabel: label, child: row);
  }
}
