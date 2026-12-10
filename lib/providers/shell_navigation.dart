import 'package:flutter/foundation.dart';
import '../widgets/bottom_nav_bar.dart';

/// Lets a screen nested inside `MainShell`'s `IndexedStack` switch the
/// active bottom-nav tab without reaching for the shell's `State` directly
/// (e.g. jumping to "Pedidos" right after checkout succeeds).
class ShellNavigation extends ChangeNotifier {
  NavItem _current = NavItem.home;

  NavItem get current => _current;

  void goTo(NavItem item) {
    if (_current == item) return;
    _current = item;
    notifyListeners();
  }

  void reset({bool notify = true}) {
    if (_current == NavItem.home) return;
    _current = NavItem.home;
    if (notify) notifyListeners();
  }
}
