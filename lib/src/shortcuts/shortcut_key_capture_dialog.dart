import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/rousegrid_monochrome_theme.dart';
import 'shortcut_keys_model.dart';

class ShortcutKeyCaptureResult {
  const ShortcutKeyCaptureResult._({
    required this.cleared,
    this.binding,
  });

  const ShortcutKeyCaptureResult.cleared() : this._(cleared: true);
  const ShortcutKeyCaptureResult.saved(ShortcutKeyBinding binding)
    : this._(cleared: false, binding: binding);

  final bool cleared;
  final ShortcutKeyBinding? binding;
}

Future<ShortcutKeyCaptureResult?> showShortcutKeyCaptureDialog({
  required BuildContext context,
  required RousegridShortcutAction action,
  required RousegridShortcutBindings allBindings,
}) {
  return showDialog<ShortcutKeyCaptureResult>(
    context: context,
    builder: (dialogContext) {
      return _ShortcutKeyCaptureDialog(
        action: action,
        allBindings: allBindings,
      );
    },
  );
}

class _ShortcutKeyCaptureDialog extends StatefulWidget {
  const _ShortcutKeyCaptureDialog({
    required this.action,
    required this.allBindings,
  });

  final RousegridShortcutAction action;
  final RousegridShortcutBindings allBindings;

  @override
  State<_ShortcutKeyCaptureDialog> createState() =>
      _ShortcutKeyCaptureDialogState();
}

class _ShortcutKeyCaptureDialogState extends State<_ShortcutKeyCaptureDialog> {
  late final FocusNode _captureFocusNode;
  ShortcutKeyBinding? _captured;

  @override
  void initState() {
    super.initState();
    _captureFocusNode = FocusNode(debugLabel: 'shortcut_key_capture_focus');
    _captured = widget.allBindings.bindingFor(widget.action);
  }

  @override
  void dispose() {
    _captureFocusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final hw = HardwareKeyboard.instance;
    final parsed = ShortcutKeyBinding.fromKeyEvent(
      event,
      isControlPressed: hw.isControlPressed,
      isMetaPressed: hw.isMetaPressed,
      isAltPressed: hw.isAltPressed,
      isShiftPressed: hw.isShiftPressed,
    );
    if (parsed == null) return KeyEventResult.handled;
    setState(() {
      _captured = parsed;
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final existing = widget.allBindings.bindingFor(widget.action);
    final conflict = _captured == null
        ? null
        : widget.allBindings.findConflict(_captured!, excluding: widget.action);

    return Focus(
      focusNode: _captureFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: AlertDialog(
        key: const Key('shortcut_key_capture_dialog'),
        title: Text(
          'Set Shortcut Key',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.action.label,
                key: const Key('shortcut_capture_action_label'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Press any key or modifier combination (e.g., Ctrl+S, Cmd+K, '
                'Alt+T, or F2) on your keyboard.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: _captured != null
                      ? colorScheme.onSurface
                      : colorScheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colorScheme.outline,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  _captured?.displayLabel ?? 'Press a key combination...',
                  key: const Key('shortcut_capture_preview_text'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _captured != null
                        ? colorScheme.surface
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (conflict != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Currently assigned to "${conflict.label}". '
                  'Saving will reassign this shortcut here.',
                  key: const Key('shortcut_capture_conflict_text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: OutlinedButton(
              key: const Key('shortcut_capture_cancel_button'),
              style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                isLight: isLight,
                isTapped: false,
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ),
          if (existing != null)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: OutlinedButton(
                key: const Key('shortcut_capture_unassign_button'),
                style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                  isLight: isLight,
                  isTapped: false,
                ),
                onPressed: () => Navigator.of(
                  context,
                ).pop(const ShortcutKeyCaptureResult.cleared()),
                child: const Text('Unassign'),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: FilledButton(
              key: const Key('shortcut_capture_save_button'),
              style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                isLight: isLight,
                isTapped: _captured != null,
              ),
              onPressed: _captured == null
                  ? null
                  : () => Navigator.of(
                      context,
                    ).pop(ShortcutKeyCaptureResult.saved(_captured!)),
              child: const Text('Save Shortcut'),
            ),
          ),
        ],
      ),
    );
  }
}
