import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/favorites_provider.dart';
import '../providers/orders_provider.dart';
import '../providers/shell_navigation.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/cart_summary_bar.dart';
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
      context.read<CartProvider>().loadMyCarts();
      context.read<FavoritesProvider>().load();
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
    if (_shellNav.current == NavItem.orders) {
      context.read<OrdersProvider>().load(silent: true);
    }
  }

  void _openCart() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CartScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = context.select<AuthProvider, bool>(
      (auth) => auth.isLoggedIn,
    );
    if (!isLoggedIn) return const WelcomeScreen();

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
                ? TickerMode(
                    enabled: current.index == i,
                    child: _tabs[i],
                  )
                : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: Selector<CartProvider, ({int count, double total})>(
        selector: (_, cart) => (
          count: cart.totalItemCount,
          total: CartSummaryBar.summaryOf(cart).total,
        ),
        builder: (context, summary, _) => BottomNavBar(
          current: current,
          onTap: (item) => context.read<ShellNavigation>().goTo(item),
          cartCount: summary.count,
          cartTotal: summary.total,
          onCart: _openCart,
        ),
      ),
    );
  }
}
