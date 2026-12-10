import 'package:flutter/widgets.dart';

/// Shared root navigator key so auth/session handlers can reset the route stack
/// without holding onto a widget [BuildContext].
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
