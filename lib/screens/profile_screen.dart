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
import '../widgets/auth_gate.dart';
import '../widgets/legal_sheets.dart';
import '../widgets/join_prompt.dart';
import 'addresses_screen.dart';
import 'saved_stores_screen.dart';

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
  bool _signingOut = false;
  bool _deletingAccount = false;

  @override
  void initState() {
    super.initState();
    AddressService.changes.addListener(_loadAddresses);
    if (_isSignedIn) {
      _refresh();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ordersProvider = context.read<OrdersProvider>();
        if (!ordersProvider.hasLoaded && !ordersProvider.isLoading) {
          ordersProvider.load();
        }
      });
    }
  }

  bool get _isSignedIn {
    try {
      return context.read<AuthProvider>().isLoggedIn;
    } on ProviderNotFoundException {
      return true;
    }
  }

  @override
  void dispose() {
    AddressService.changes.removeListener(_loadAddresses);
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!_isSignedIn) return;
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
    if (_signingOut || _deletingAccount) return;
    setState(() => _signingOut = true);
    final cart = context.read<CartProvider>();
    final favorites = context.read<FavoritesProvider>();
    final orders = context.read<OrdersProvider>();
    final shellNav = context.read<ShellNavigation>();
    try {
      await context.read<AuthProvider>().signOut();
      cart.clear();
      favorites.clear();
      orders.clear();
      shellNav.reset();
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    if (_signingOut || _deletingAccount) return;
    final confirmed = await confirmDeleteAccountDialog(context);
    if (!confirmed || !context.mounted) return;

    final cart = context.read<CartProvider>();
    final favorites = context.read<FavoritesProvider>();
    final orders = context.read<OrdersProvider>();
    final shellNav = context.read<ShellNavigation>();
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _deletingAccount = true);
    try {
      await context.read<AuthProvider>().deleteAccount();
      cart.clear();
      favorites.clear();
      orders.clear();
      shellNav.reset();
    } catch (e) {
      if (mounted) setState(() => _deletingAccount = false);
      messenger.showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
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

    final isLoggedIn = context.select<AuthProvider, bool>(
      (auth) => auth.isLoggedIn,
    );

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
              if (!isLoggedIn) ...[
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: colors.surfaceRaised,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Modo invitado',
                        style: FastGoType.shopDisplay(20, color: colors.text),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Inicia sesión o crea tu cuenta para guardar direcciones, acumular puntos y hacer pedidos.',
                        style: FastGoType.text(
                          13,
                          height: 1.45,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FastGoPrimaryButton(
                        label: 'Iniciar sesión o registrarse',
                        onPressed: () => JoinPrompt.show(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
              ] else ...[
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
                        value: activeOrders > 0
                            ? '$activeOrders en curso'
                            : null,
                        highlight: activeOrders > 0,
                        onTap: () => context.read<ShellNavigation>().goTo(
                          NavItem.orders,
                        ),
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
              ],
              _Section(
                title: 'Información legal y soporte',
                rows: [
                  _Row(
                    icon: LucideIcons.fileText,
                    label: 'Términos y Condiciones',
                    onTap: () => LegalSheets.showTerms(context),
                  ),
                  _Row(
                    icon: LucideIcons.shield,
                    label: 'Política de Privacidad',
                    onTap: () => LegalSheets.showPrivacy(context),
                  ),
                  _Row(
                    icon: LucideIcons.lifeBuoy,
                    label: 'Ayuda y soporte',
                    subtitle: LegalSheets.supportEmail,
                    onTap: () => LegalSheets.showSupport(context),
                  ),
                ],
              ),
              if (isLoggedIn) ...[
                const SizedBox(height: 18),
                Divider(height: 1, color: colors.line),
                FastGoPressable(
                  semanticLabel: 'Cerrar sesión',
                  onTap: () => _logout(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      children: [
                        Icon(LucideIcons.logOut, size: 21, color: colors.text),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Cerrar sesión',
                            style: FastGoType.text(
                              14,
                              weight: FontWeight.w600,
                              color: colors.text,
                            ),
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 17,
                          color: colors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: colors.line),
                FastGoPressable(
                  semanticLabel: 'Eliminar cuenta',
                  onTap: () => _deleteAccount(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.trash2,
                          size: 21,
                          color: colors.cancelled,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            _deletingAccount
                                ? 'Eliminando cuenta...'
                                : 'Eliminar cuenta',
                            style: FastGoType.text(
                              14,
                              weight: FontWeight.w600,
                              color: colors.cancelled,
                            ),
                          ),
                        ),
                        if (_deletingAccount)
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.cancelled,
                            ),
                          )
                        else
                          Icon(
                            LucideIcons.chevronRight,
                            size: 17,
                            color: colors.cancelled,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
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
