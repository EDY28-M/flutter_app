import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
      icon: LucideIcons.house,
      iconSelected: LucideIcons.house,
    ),
    _TabSpec(
      item: NavItem.offers,
      label: 'Ofertas',
      icon: LucideIcons.tag,
      iconSelected: LucideIcons.tag,
    ),
    _TabSpec(
      item: NavItem.orders,
      label: 'Pedidos',
      icon: LucideIcons.receiptText,
      iconSelected: LucideIcons.receiptText,
    ),
    _TabSpec(
      item: NavItem.profile,
      label: 'Cuenta',
      icon: LucideIcons.userRound,
      iconSelected: LucideIcons.userRound,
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
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 64,
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.fromLTRB(8, 0, 57, 0),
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
                    blurRadius: 12,
                    offset: const Offset(0, 5),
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
              top: 7,
              right: 7,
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
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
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
                    size: 21,
                    color: fg,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tab.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      FastGoType.shopNavSize,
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
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: fillColor,
          shape: BoxShape.circle,
          border: active
              ? Border.all(color: colors.accentText, width: 2)
              : Border.all(color: colors.navIsland, width: 1),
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
              hasItems ? LucideIcons.shoppingBag : LucideIcons.shoppingBag,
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
