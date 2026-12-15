import 'package:material_ui/material_ui.dart';

import 'src/features/preset_message/preset_message_controller.dart';
import 'src/features/preset_message/preset_message_screen.dart';
import 'src/theme/rousegrid_monochrome_theme.dart';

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
          theme: RousegridMonochromeTheme.light(),
          darkTheme: RousegridMonochromeTheme.dark(),
          home: PresetMessageScreen(controller: controller),
        );
      },
    );
  }
}
