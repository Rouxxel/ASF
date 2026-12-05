import 'package:material_ui/material_ui.dart';

/// Placeholder for the 3D scan screen.
class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('3D scan')),
      body: Center(child: Text('3D scan')),
    );
  }
}
