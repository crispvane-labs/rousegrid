import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Cross-platform focus-release and soft-keyboard auto-hide coordinator.
///
/// Flutter's default [TextField.onTapOutside] is a no-op on mobile platforms
/// (`TargetPlatform.android` and `TargetPlatform.iOS`), and [ScrollView]
/// defaults to `ScrollViewKeyboardDismissBehavior.manual`. Using these helpers
/// ensures the soft keyboard hides immediately whenever a text input is no
/// longer in active use (tapping outside on the homescreen or any sheet/screen,
/// dragging a scroll view, collapsing an expandable section, or closing a
/// modal sheet/dialog back to the homescreen).
class RousegridKeyboardDismiss {
  const RousegridKeyboardDismiss._();

  /// Unfocuses any currently focused input node and requests platform IME hide.
  static void hide([BuildContext? context]) {
    if (context != null && context.mounted) {
      final scope = FocusScope.of(context);
      if (!scope.hasPrimaryFocus && scope.focusedChild != null) {
        scope.unfocus();
      }
    }
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  /// Explicit [TextField.onTapOutside] handler active on Android, iOS, iPadOS,
  /// and macOS alike.
  static void onTextFieldTapOutside(PointerDownEvent _) {
    hide();
  }
}
