import 'package:flutter/material.dart';

/// Shared root navigator key so auth/session handlers can reset the route stack
/// without holding onto a widget [BuildContext].
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Root messenger key so session handlers can explain a forced sign-out after
/// the route stack has been reset.
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
