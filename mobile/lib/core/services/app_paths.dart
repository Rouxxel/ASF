import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves stored file paths against the app documents directory.
///
/// The documents directory path can change between app launches (notably on
/// iOS), so only paths relative to it are persisted.
class AppPaths {
  AppPaths(this.root);

  /// Absolute path of the app documents directory.
  final String root;

  /// Converts an absolute path inside [root] to a stored relative path using
  /// forward slashes. Throws [ArgumentError] if [absolute] is outside [root].
  String toRelative(String absolute) {
    if (!p.isWithin(root, absolute)) {
      throw ArgumentError.value(absolute, 'absolute', 'Not inside $root');
    }
    return p.posix.joinAll(p.split(p.relative(absolute, from: root)));
  }

  /// Converts a stored relative path back to an absolute path under [root].
  String toAbsolute(String relative) =>
      p.joinAll([root, ...p.posix.split(relative)]);
}

final appPathsProvider = FutureProvider<AppPaths>((ref) async {
  final Directory dir = await getApplicationDocumentsDirectory();
  return AppPaths(dir.path);
});
