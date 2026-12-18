import 'package:material_ui/material_ui.dart';

import 'core/app_info.dart';
import 'core/update_checker.dart';

void main() {
  runApp(const DregApp());
}

class DregApp extends StatelessWidget {
  const DregApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1565C0);
    return MaterialApp(
      title: 'dreg-client',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: seed,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  UpdateInfo? _update;

  @override
  void initState() {
    super.initState();
    UpdateChecker().check().then((info) {
      if (mounted) setState(() => _update = info);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Digitales Register')),
      body: Column(
        children: [
          if (_update != null)
            MaterialBanner(
              content: Text('Version ${_update!.version} ist verfügbar.'),
              actions: [
                TextButton(
                  onPressed: () => setState(() => _update = null),
                  child: const Text('Später'),
                ),
              ],
            ),
          const Expanded(
            child: Center(
              child: Text(
                'dreg-client ${AppInfo.version}\n'
                'Skeleton — see PROMPT.md',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
