import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/favorites_provider.dart';
import '../providers/orders_provider.dart';
import '../providers/shell_navigation.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/cart_summary_bar.dart';
import '../widgets/auth_gate.dart';
import '../core/fastgo_colors.dart';
import '../widgets/fastgo_ui.dart';
import 'cart_screen.dart';
import 'home_screen.dart';
import 'offers_screen.dart';
import 'orders_screen.dart';
import 'profile_screen.dart';
import 'welcome_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const List<Widget> _tabs = [
    HomeScreen(),
    OffersScreen(showBackButton: false),
    OrdersScreen(),
    ProfileScreen(),
  ];

  late final ShellNavigation _shellNav;
  final Set<int> _visitedTabs = {NavItem.home.index};

  @override
  void initState() {
    super.initState();
    _shellNav = context.read<ShellNavigation>();
    _visitedTabs.add(_shellNav.current.index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _shellNav.goTo(NavItem.home);
      if (context.read<AuthProvider>().isLoggedIn) {
        context.read<CartProvider>().loadMyCarts();
        context.read<FavoritesProvider>().load();
      }
    });
    _shellNav.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    _shellNav.removeListener(_onTabChanged);
    super.dispose();
  }

  void _onTabChanged() {
    if (!mounted) return;
    _visitedTabs.add(_shellNav.current.index);
    if (_shellNav.current == NavItem.orders &&
        context.read<AuthProvider>().isLoggedIn) {
      context.read<OrdersProvider>().load(silent: true);
    }
  }

  void _openCart() {
    if (!requireCustomerAuth(
      context,
      reason: 'Inicia sesión para ver tu carrito y confirmar tu pedido.',
    )) {
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CartScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final canBrowse = context.select<AuthProvider, bool>(
      (auth) => auth.canBrowseCatalog,
    );
    if (!canBrowse) return const WelcomeScreen();

    final current = context.select<ShellNavigation, NavItem>(
      (nav) => nav.current,
    );
    _visitedTabs.add(current.index);
    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      extendBody: true,
      body: IndexedStack(
        index: current.index,
        children: [
          for (var i = 0; i < _tabs.length; i++)
            _visitedTabs.contains(i)
                ? TickerMode(enabled: current.index == i, child: _tabs[i])
                : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar:
          Selector<CartProvider, ({int count, int activeCount, double total})>(
            selector: (_, cart) {
              final active = CartSummaryBar.summaryOf(cart);
              return (
                count: cart.totalItemCount,
                activeCount: active.count,
                total: active.total,
              );
            },
            builder: (context, summary, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (summary.activeCount > 0 && current == NavItem.home)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        extensions: [
                          FastGoColors.of(
                            context,
                          ).copyWith(accent: const Color(0xFF241B17)),
                        ],
                      ),
                      child: FastGoCartBar(
                        count: summary.activeCount,
                        total: summary.total,
                        onTap: _openCart,
                      ),
                    ),
                  ),
                BottomNavBar(
                  current: current,
                  onTap: (item) => context.read<ShellNavigation>().goTo(item),
                  cartCount: summary.count,
                  cartTotal: summary.total,
                  onCart: _openCart,
                ),
              ],
            ),
          ),
    );
  }
}
