import 'package:flutter/material.dart';
import '../core/fastgo_colors.dart';
import 'fastgo_ui.dart';
import '../core/fastgo_type.dart';

enum NavItem { home, offers, orders, profile }

class _TabSpec {
  final NavItem item;
  final String label;
  final IconData icon;
  final IconData iconSelected;

  const _TabSpec({
    required this.item,
    required this.label,
    required this.icon,
    required this.iconSelected,
  });
}

/// Floating "island" bar: a rounded, detached bar for the four screen
/// tabs, with the cart as its own satellite circle breaking out of the
/// top-right corner. Paints a solid, matte [FastGoColors.navIsland] fill —
/// deliberately lighter/warmer than the screen backdrop so it reads as a
/// distinct elevated shape instead of blending into it. The selected tab
/// gets a solid accent chip rather than a faint tint, for a clearer,
/// more legible active state.
class BottomNavBar extends StatelessWidget {
  final NavItem current;
  final ValueChanged<NavItem> onTap;
  final int cartCount;
  final double cartTotal;
  final VoidCallback onCart;
  final bool cartActive;

  const BottomNavBar({
    super.key,
    required this.current,
    required this.onTap,
    required this.onCart,
    this.cartCount = 0,
    this.cartTotal = 0,
    this.cartActive = false,
  });

  static const _tabs = [
    _TabSpec(
      item: NavItem.home,
      label: 'Inicio',
      icon: Icons.home_outlined,
      iconSelected: Icons.home_rounded,
    ),
    _TabSpec(
      item: NavItem.offers,
      label: 'Ofertas',
      icon: Icons.local_offer_outlined,
      iconSelected: Icons.local_offer_rounded,
    ),
    _TabSpec(
      item: NavItem.orders,
      label: 'Pedidos',
      icon: Icons.receipt_long_outlined,
      iconSelected: Icons.receipt_long_rounded,
    ),
    _TabSpec(
      item: NavItem.profile,
      label: 'Cuenta',
      icon: Icons.person_outline,
      iconSelected: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);

    return SafeArea(
      top: false,
      child: Padding(
        // Reserve the extra 10px on the right inside the Stack bounds so the
        // satellite cart button stays fully hit-testable without visual shift.
        padding: const EdgeInsets.fromLTRB(14, 2, 4, 0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 70,
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.fromLTRB(10, 0, 58, 0),
              decoration: BoxDecoration(
                color: colors.navIsland,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: colors.navIslandBorder),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: Theme.of(context).brightness == Brightness.dark
                          ? .45
                          : .07,
                    ),
                    blurRadius: 24,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: Row(
                children: [
                  for (final tab in _tabs)
                    _IslandTab(
                      tab: tab,
                      selected: tab.item == current && !cartActive,
                      onTap: () => onTap(tab.item),
                    ),
                ],
              ),
            ),
            Positioned(
              top: 5, // (70 - 60) / 2 — centers it on the island's height
              right: 0,
              child: _CartSatellite(
                count: cartCount,
                total: cartTotal,
                active: cartActive,
                onTap: onCart,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IslandTab extends StatelessWidget {
  final _TabSpec tab;
  final bool selected;
  final VoidCallback onTap;

  const _IslandTab({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = selected
        ? (dark ? colors.onAccent : colors.accentText)
        : colors.textTertiary;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: tab.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? (dark
                          ? colors.accent
                          : colors.accent.withValues(alpha: .09))
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? tab.iconSelected : tab.icon,
                    size: 26,
                    color: fg,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tab.label,
                    style: FastGoType.text(
                      10.5,
                      weight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CartSatellite extends StatelessWidget {
  final int count;
  final double total;
  final bool active;
  final VoidCallback onTap;

  const _CartSatellite({
    required this.count,
    required this.total,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final hasItems = count > 0;
    final countLabel = count > 99 ? '99+' : '$count';
    // Siempre naranja: en estado activo se oscurece un poco en vez de
    // apagarse a un gris/marrón plano, para que no se vea opaco.
    final fillColor = active
        ? Color.alphaBlend(Colors.black.withValues(alpha: .16), colors.accent)
        : colors.accent;

    return FastGoPressable(
      onTap: onTap,
      semanticLabel: hasItems
          ? 'Carrito: $count productos, ${FastGoUi.money(total)}'
          : 'Carrito vacío',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: fillColor,
          shape: BoxShape.circle,
          border: active
              ? Border.all(color: colors.accentText, width: 2)
              : Border.all(color: colors.background, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: Theme.of(context).brightness == Brightness.dark
                    ? .5
                    : .10,
              ),
              blurRadius: 18,
              offset: const Offset(0, 9),
            ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Icon(
              hasItems
                  ? Icons.shopping_bag_rounded
                  : Icons.shopping_bag_outlined,
              color: colors.onAccent,
              size: 23,
            ),
            if (hasItems)
              Positioned(
                top: -9,
                right: -11,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.discount,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.background, width: 2),
                  ),
                  child: Text(
                    countLabel,
                    style: FastGoType.text(
                      9.5,
                      weight: FontWeight.w700,
                      tabular: true,
                      color: colors.onDiscount,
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
