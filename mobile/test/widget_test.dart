import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile/app.dart';

void main() {
  testWidgets('AsfApp builds and shows the placeholder home', (tester) async {
    await tester.pumpWidget(const AsfApp());

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Acoustic Spot Finder'), findsOneWidget);
  });
}
