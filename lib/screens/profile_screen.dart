import 'package:flutter/material.dart';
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
import 'auth_wrapper.dart';
import 'rider/rider_login_screen.dart';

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
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: colors.accent,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(padding.left, 28, padding.right, 132),
            children: [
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [colors.accent, colors.accentText],
                          ),
                        ),
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.surfaceRaised,
                          ),
                          child: photoUrl != null && photoUrl.isNotEmpty
                              ? FastGoImage(
                                  url: photoUrl,
                                  width: 66,
                                  height: 66,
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
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fullName.isEmpty ? 'Tu cuenta' : fullName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: FastGoType.shopDisplay(
                                26,
                                color: colors.text,
                                height: 1.05,
                              ),
                            ),
                            if (points != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
                                decoration: BoxDecoration(
                                  color: colors.accentText.withValues(
                                    alpha: .14,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: colors.accentText.withValues(
                                      alpha: .38,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.star_rounded,
                                      size: 13,
                                      color: colors.accentText,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      tier == null
                                          ? '$points pts'
                                          : '$tier · $points pts',
                                      style: FastGoType.text(
                                        11,
                                        weight: FontWeight.w700,
                                        color: colors.accentText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            for (final line in [email, phone])
                              if (line != null && line.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  line,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: FastGoType.text(
                                    14,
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
              const SizedBox(height: 30),
              _Section(
                title: 'Mi cuenta',
                rows: [
                  _Row(
                    icon: Icons.location_on_outlined,
                    label: 'Direcciones de entrega',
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
                      icon: Icons.receipt_long_outlined,
                      label: 'Mis pedidos',
                      value: activeOrders > 0 ? '$activeOrders en curso' : null,
                      highlight: activeOrders > 0,
                      onTap: () =>
                          context.read<ShellNavigation>().goTo(NavItem.orders),
                    ),
                  ),
                  _Row(
                    icon: Icons.two_wheeler_rounded,
                    label: 'Consola de repartidor',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const RiderLoginScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _Section(
                title: 'Información',
                rows: [
                  _Row(
                    icon: Icons.description_outlined,
                    label: 'Términos y Condiciones',
                    onTap: () => _showInfoSheet(
                      context,
                      'Términos y Condiciones',
                      'Bienvenido a FastGo. Al utilizar nuestra aplicación de entregas en Tingo María, aceptas cumplir con nuestros términos de servicio. Nos comprometemos a conectar a los usuarios con los mejores comercios y repartidores locales con tarifas transparentes y tiempos de entrega estimados y precisos.',
                    ),
                  ),
                  _Row(
                    icon: Icons.shield_outlined,
                    label: 'Política de Privacidad',
                    onTap: () => _showInfoSheet(
                      context,
                      'Política de Privacidad',
                      'En FastGo protegemos tu privacidad y la seguridad de tus datos personales. Tu información de contacto y direcciones de entrega se utilizan exclusivamente para procesar tus pedidos y coordinar las entregas con los repartidores asignados en tu zona.',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  color: colors.cancelled.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: colors.cancelled.withValues(alpha: .25),
                  ),
                ),
                child: FastGoPressable(
                  onTap: () => _logout(context),
                  semanticLabel: 'Cerrar sesión',
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 58),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: colors.cancelled.withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.logout_rounded,
                            size: 18,
                            color: colors.cancelled,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Cerrar sesión',
                          style: FastGoType.text(
                            15,
                            weight: FontWeight.w700,
                            color: colors.cancelled,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Opacity(
                    opacity: .8,
                    child: FastGoLogo(height: 14, color: colors.accent),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'FastGo $_appVersion',
                    style: FastGoType.text(
                      12,
                      tabular: true,
                      color: FastGoColors.of(context).textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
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
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            title.toUpperCase(),
            style: FastGoType.text(
              12,
              weight: FontWeight.w700,
              color: FastGoColors.of(context).textSecondary,
            ),
          ),
        ),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: FastGoColors.of(context).surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: FastGoColors.of(context).lineStrong),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                rows[i],
                if (i < rows.length - 1)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 62,
                    color: FastGoColors.of(context).lineStrong,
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
  final bool highlight;
  final VoidCallback? onTap;

  const _Row({
    required this.icon,
    required this.label,
    this.value,
    this.highlight = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final row = Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: FastGoColors.of(context).accent.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 18,
              color: FastGoColors.of(context).textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: FastGoType.text(
                15,
                weight: FontWeight.w600,
                color: colors.text,
              ),
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 12),
            Text(
              value!,
              style: highlight
                  ? FastGoType.text(
                      13,
                      weight: FontWeight.w700,
                      color: colors.accentText,
                    )
                  : FastGoType.text(
                      13,
                      color: FastGoColors.of(context).textSecondary,
                    ),
            ),
          ],
          if (onTap != null) ...[
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: FastGoColors.of(context).lineStrong,
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return FastGoPressable(onTap: onTap, semanticLabel: label, child: row);
  }
}
