import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/widgets/led_readout.dart';
import 'package:mobile/features/map/domain/db_color_scale.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';
import 'package:mobile/features/sensing/presentation/live_meter.dart';

class FakeAudioLevelService implements AudioLevelService {
  final StreamController<DbStats> controller =
      StreamController<DbStats>.broadcast();

  @override
  Stream<DbStats> get stats => controller.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeAudioLevelService service;

  setUp(() => service = FakeAudioLevelService());
  tearDown(() => service.controller.close());

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    ProviderScope(
      overrides: [audioLevelServiceProvider.overrideWithValue(service)],
      child: const MaterialApp(home: Scaffold(body: LiveMeter())),
    ),
  );

  testWidgets('shows placeholder before any sample arrives', (tester) async {
    await pump(tester);

    expect(find.text('--'), findsOneWidget);
    expect(find.text('MIN --'), findsOneWidget);
    expect(find.text('MAX --'), findsOneWidget);
  });

  testWidgets('shows Leq and yellow band color at 50 dB', (tester) async {
    await pump(tester);

    service.controller.add(const DbStats(leq: 50, min: 42, max: 58));
    await tester.pump();

    expect(find.text('50'), findsOneWidget);
    expect(find.text('MIN 42'), findsOneWidget);
    expect(find.text('MAX 58'), findsOneWidget);
    final readout = tester.widget<LedReadout>(find.byType(LedReadout));
    expect(readout.color, DbBandColors.yellow);
  });

  testWidgets('color follows the band as the level rises', (tester) async {
    await pump(tester);

    service.controller.add(const DbStats(leq: 85, min: 70, max: 90));
    await tester.pump();

    final readout = tester.widget<LedReadout>(find.byType(LedReadout));
    expect(readout.value, '85');
    expect(readout.color, DbBandColors.red);
  });
}
