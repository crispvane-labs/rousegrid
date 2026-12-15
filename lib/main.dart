import 'package:material_ui/material_ui.dart';

import 'src/features/preset_message/preset_message_controller.dart';
import 'src/features/preset_message/preset_message_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = PresetMessageController();
  controller.initialize();
  runApp(RousegridApp(controller: controller));
}

class RousegridApp extends StatelessWidget {
  const RousegridApp({
    super.key,
    required this.controller,
  });

  final PresetMessageController controller;

  ThemeMode _resolveThemeMode(String modeName) {
    switch (modeName) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Rousegrid',
          debugShowCheckedModeBanner: false,
          themeMode: _resolveThemeMode(controller.themeModeName),
          theme: ThemeData(
            useMaterial3: true,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0F5E59),
              brightness: Brightness.light,
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF39B5AC),
              brightness: Brightness.dark,
            ),
          ),
          home: PresetMessageScreen(controller: controller),
        );
      },
    );
  }
}
