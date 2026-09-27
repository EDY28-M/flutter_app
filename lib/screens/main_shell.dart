import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_colors.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/favorites_provider.dart';
import '../providers/orders_provider.dart';
import '../providers/shell_navigation.dart';
import '../widgets/bottom_nav_bar.dart';
import 'home_screen.dart';
import 'orders_screen.dart';
import 'offers_screen.dart';
import 'cart_screen.dart';
import 'profile_screen.dart';
import 'welcome_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CartProvider>().loadMyCarts();
      context.read<FavoritesProvider>().load();
    });
    // Fires on every tab switch, whether it's a bottom-nav tap or a
    // programmatic jump (e.g. checkout success), so "Pedidos" always
    // refetches instead of showing whatever it last loaded.
    context.read<ShellNavigation>().addListener(_onTabChanged);
  }

  @override
  void dispose() {
    context.read<ShellNavigation>().removeListener(_onTabChanged);
    super.dispose();
  }

  void _onTabChanged() {
    if (context.read<ShellNavigation>().current == NavItem.orders) {
      context.read<OrdersProvider>().load(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = context.watch<ShellNavigation>().current;
    return Consumer<AuthProvider>(
      builder: (_, auth, __) {
        if (!auth.isLoggedIn) {
          return const WelcomeScreen();
        }
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: IndexedStack(
            index: current.index,
            children: const [
              HomeScreen(),
              OrdersScreen(),
              OffersScreen(),
              CartScreen(),
              ProfileScreen(),
            ],
          ),
          bottomNavigationBar: Consumer<CartProvider>(
            builder: (_, cart, __) => BottomNavigationBar(
              currentIndex: current.index,
              onTap: (i) =>
                  context.read<ShellNavigation>().goTo(NavItem.values[i]),
              type: BottomNavigationBarType.fixed,
              backgroundColor: AppColors.primary,
              selectedItemColor: Colors.white,
              unselectedItemColor: Colors.white70,
              items: [
                const BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Inicio'),
                const BottomNavigationBarItem(icon: Icon(Icons.receipt_long_rounded), label: 'Pedidos'),
                const BottomNavigationBarItem(icon: Icon(Icons.local_offer_rounded), label: 'Ofertas'),
                BottomNavigationBarItem(
                  icon: cart.totalItemCount > 0
                      ? Badge(
                          label: Text('${cart.totalItemCount > 99 ? "99+" : cart.totalItemCount}'),
                          child: const Icon(Icons.shopping_cart_rounded),
                        )
                      : const Icon(Icons.shopping_cart_rounded),
                  label: 'Carrito',
                ),
                const BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Perfil'),
              ],
            ),
          ),
        );
      },
    );
  }
}
