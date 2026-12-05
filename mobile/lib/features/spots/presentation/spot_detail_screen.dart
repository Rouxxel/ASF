import 'package:material_ui/material_ui.dart';

/// Placeholder for the Spot detail screen.
class SpotDetailScreen extends StatelessWidget {
  const SpotDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Spot detail')),
      body: Center(child: Text('Spot detail $id')),
    );
  }
}
