import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'core/app_navigator.dart';
import 'core/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/favorites_provider.dart';
import 'providers/orders_provider.dart';
import 'providers/rider_dispatch_provider.dart';
import 'providers/rider_session_provider.dart';
import 'providers/shell_navigation.dart';
import 'screens/splash_screen.dart';
import 'services/fcm_service.dart';
import 'services/home_feed_cache.dart';
import 'services/store_service.dart';

export 'core/app_navigator.dart' show appNavigatorKey;

void main() {
  LucideIcons.forceCompileTimeTreeShaking();
  WidgetsFlutterBinding.ensureInitialized();
  // Nothing here may delay the first frame: push setup, the stored home feed
  // and its refresh all run while the splash is on screen.
  unawaited(FCMService.instance.initialize());
  unawaited(HomeFeedCache.restore());
  StoreService.getHomeFeed().ignore();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFFFAF5EF),
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const FastGoApp());
}

class FastGoApp extends StatelessWidget {
  const FastGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => RiderSessionProvider()),
        ChangeNotifierProvider(
          create: (context) =>
              AuthProvider(riderSession: context.read<RiderSessionProvider>()),
        ),
        ChangeNotifierProxyProvider<AuthProvider, CartProvider>(
          create: (_) => CartProvider(),
          update: (_, auth, cart) {
            final provider = cart ?? CartProvider();
            if (!auth.isLoggedIn) provider.clear(notify: false);
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, FavoritesProvider>(
          create: (_) => FavoritesProvider(),
          update: (_, auth, favorites) {
            final provider = favorites ?? FavoritesProvider();
            if (!auth.isLoggedIn) provider.clear(notify: false);
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, ShellNavigation>(
          create: (_) => ShellNavigation(),
          update: (_, auth, nav) {
            final provider = nav ?? ShellNavigation();
            if (!auth.isLoggedIn) provider.reset(notify: false);
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<
          RiderSessionProvider,
          RiderDispatchProvider
        >(
          create: (_) => RiderDispatchProvider(),
          update: (_, session, dispatch) {
            final provider = dispatch ?? RiderDispatchProvider();
            provider.bindSession(signedIn: session.isSignedIn);
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, OrdersProvider>(
          create: (_) => OrdersProvider(),
          update: (_, auth, orders) {
            final provider = orders ?? OrdersProvider();
            if (!auth.isLoggedIn) provider.clear(notify: false);
            return provider;
          },
        ),
      ],
      child: Selector<RiderSessionProvider, bool>(
        selector: (_, rider) => rider.isSignedIn,
        builder: (_, signedIn, _) => MaterialApp(
          navigatorKey: appNavigatorKey,
          scaffoldMessengerKey: appMessengerKey,
          title: 'FastGo',
          debugShowCheckedModeBanner: false,
          theme: signedIn ? AppTheme.rider() : AppTheme.light(),
          home: const SplashScreen(),
        ),
      ),
    );
  }
}
