import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/app.dart';
import 'package:mobile/core/services/permission_service.dart';

void main() {
  testWidgets('AsfApp builds and shows the map placeholder', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          requiredPermissionsGrantedProvider.overrideWith((ref) async => true),
        ],
        child: const AsfApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Map'), findsOneWidget);
  });
}
