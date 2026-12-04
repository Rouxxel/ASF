import 'package:material_ui/material_ui.dart';

/// Root widget of the Acoustic Spot Finder app.
class AsfApp extends StatelessWidget {
  const AsfApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Acoustic Spot Finder',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: const Scaffold(
        body: Center(child: Text('Acoustic Spot Finder')),
      ),
    );
  }
}
