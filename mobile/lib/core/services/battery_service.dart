import 'package:battery_plus/battery_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Abstraction over the platform battery API so tests can use fakes.
abstract class BatteryService {
  /// Current battery level, 0 to 100.
  Future<int> getLevel();

  /// Emits the battery level now and again whenever the battery state changes.
  Stream<int> get levelStream;
}

/// [BatteryService] backed by `battery_plus`.
class BatteryPlusService implements BatteryService {
  BatteryPlusService([Battery? battery]) : _battery = battery ?? Battery();

  final Battery _battery;

  @override
  Future<int> getLevel() => _battery.batteryLevel;

  @override
  Stream<int> get levelStream async* {
    yield await _battery.batteryLevel;
    await for (final _ in _battery.onBatteryStateChanged) {
      yield await _battery.batteryLevel;
    }
  }
}

final batteryServiceProvider = Provider<BatteryService>(
  (ref) => BatteryPlusService(),
);

final batteryLevelProvider = StreamProvider<int>(
  (ref) => ref.watch(batteryServiceProvider).levelStream,
);
