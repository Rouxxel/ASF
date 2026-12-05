import 'package:material_ui/material_ui.dart';

/// Placeholder for the Walk screen.
class WalkScreen extends StatelessWidget {
  const WalkScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Walk')),
      body: Center(child: Text('Walk')),
    );
  }
}
