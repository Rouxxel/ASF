import 'package:material_ui/material_ui.dart';

/// Placeholder for the Permissions screen.
class PermissionOnboardingScreen extends StatelessWidget {
  const PermissionOnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Permissions')),
      body: Center(child: Text('Permissions')),
    );
  }
}
