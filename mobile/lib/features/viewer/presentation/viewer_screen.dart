import 'package:material_ui/material_ui.dart';

/// Placeholder for the 3D viewer screen.
class ViewerScreen extends StatelessWidget {
  const ViewerScreen({super.key, required this.spotId});

  final String spotId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('3D viewer')),
      body: Center(child: Text('3D viewer $spotId')),
    );
  }
}
