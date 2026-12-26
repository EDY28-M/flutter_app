import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Categories, products, stores, offers and offers summary, in that order.
typedef HomeFeed = List<List<Map<String, dynamic>>>;

/// Keeps the last home feed on disk so a cold start paints real content while
/// the network refreshes it. Public catalog data only, so sign-out keeps it.
class HomeFeedCache {
  HomeFeedCache._();

  static const int _sections = 5;

  static HomeFeed? _feed;
  static Future<void> _lastWrite = Future.value();

  /// Feed read by [restore] or stored by [save]; `null` on a first launch.
  static HomeFeed? get feed => _feed;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/home_feed.json');

  static Future<void> restore() async {
    if (kIsWeb) return;
    try {
      final stored = decode(await (await _file()).readAsString());
      _feed ??= stored;
    } catch (_) {
      // Missing or unreadable file: the home screen loads from the network.
    }
  }

  /// Saves run one after another: the launch prefetch and the home screen
  /// finish together and share the same partial file.
  static Future<void> save(HomeFeed feed) {
    _feed = feed;
    return _lastWrite = _lastWrite.then((_) => _write(feed));
  }

  static Future<void> _write(HomeFeed feed) async {
    if (kIsWeb) return;
    try {
      final file = await _file();
      // Write aside and rename so a kill mid-write never truncates the feed.
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(feed), flush: true);
      await temp.rename(file.path);
    } catch (e) {
      debugPrint('HomeFeedCache: save skipped ($e)');
    }
  }

  @visibleForTesting
  static HomeFeed decode(String source) {
    final feed = [
      for (final section in jsonDecode(source) as List)
        List<Map<String, dynamic>>.from(section as List),
    ];
    if (feed.length != _sections) throw const FormatException('home feed');
    return feed;
  }

  @visibleForTesting
  static void seedForTest(HomeFeed? feed) => _feed = feed;
}
