import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/scan_models.dart';
import 'ar_channel.dart';

/// Native AR client. Override with a `FakeArChannel` in tests.
final arChannelProvider = Provider<ArChannel>((ref) => PlatformArChannel());

/// Device AR capabilities. Resolves to `ArSupport.none` when unsupported.
final arSupportProvider = FutureProvider<ArSupport>(
  (ref) => ref.watch(arChannelProvider).isSupported(),
);
