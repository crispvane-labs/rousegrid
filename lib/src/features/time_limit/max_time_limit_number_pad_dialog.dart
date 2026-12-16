import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../alarm/alert_time_limit_model.dart';
import '../../theme/rousegrid_monochrome_theme.dart';

/// Displays Rousegrid's custom on-screen `0–9` number pad for configuring the
/// maximum alarm sounding duration in minutes (default: 30 minutes).
Future<int?> showMaxTimeLimitNumberPadDialog({
  required BuildContext context,
  required int initialMinutes,
}) {
  return showDialog<int>(
    context: context,
    builder: (dialogContext) {
      return MaxTimeLimitNumberPadDialog(initialMinutes: initialMinutes);
    },
  );
}

class MaxTimeLimitNumberPadDialog extends StatefulWidget {
  const MaxTimeLimitNumberPadDialog({
    super.key,
    required this.initialMinutes,
  });

  final int initialMinutes;

  @override
  State<MaxTimeLimitNumberPadDialog> createState() =>
      _MaxTimeLimitNumberPadDialogState();
}

class _MaxTimeLimitNumberPadDialogState
    extends State<MaxTimeLimitNumberPadDialog> {
  late String _digits;
  late bool _isMinuteSelectedAll;
  late final FocusNode _paneFocusNode;
  late final TextEditingController _minuteSelectionController;
  String? _errorText;
  final Set<String> _tappedPadButtons = <String>{};

  @override
  void initState() {
    super.initState();
    _digits = '${widget.initialMinutes}';
    _isMinuteSelectedAll = _digits.isNotEmpty;
    _paneFocusNode = FocusNode(debugLabel: 'max_time_limit_pane_focus');
    _minuteSelectionController = TextEditingController(text: _digits);
    _syncSelectionController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _paneFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _paneFocusNode.dispose();
    _minuteSelectionController.dispose();
    super.dispose();
  }

  void _syncSelectionController() {
    _minuteSelectionController.value = TextEditingValue(
      text: _digits,
      selection: _isMinuteSelectedAll && _digits.isNotEmpty
          ? TextSelection(baseOffset: 0, extentOffset: _digits.length)
          : TextSelection.collapsed(offset: _digits.length),
    );
  }

  void _selectAllMinutesIfNonEmpty() {
    if (_digits.isEmpty) return;
    setState(() {
      _isMinuteSelectedAll = true;
      _syncSelectionController();
    });
  }

  void _pressKey(String key, {String? tappedButtonId}) {
    setState(() {
      if (tappedButtonId != null) {
        _tappedPadButtons.add(tappedButtonId);
      }
      _digits = AlertTimeLimitModel.applyNumberPadKey(
        currentDigits: _digits,
        key: key,
        isAllSelected: _isMinuteSelectedAll,
      );
      // Auto-select all again when resetting to the 30-minute default;
      // collapse selection to normal append/edit mode on digit/clear/backspace.
      _isMinuteSelectedAll =
          key == AlertTimeLimitModel.keyResetDefault && _digits.isNotEmpty;
      _syncSelectionController();
      final check = AlertTimeLimitModel.validateDigits(_digits);
      if (check.isValid) {
        _errorText = null;
      }
    });
  }

  KeyEventResult _handleHardwareKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final isSelectAllShortcut =
        key == LogicalKeyboardKey.keyA &&
        (HardwareKeyboard.instance.isMetaPressed ||
            HardwareKeyboard.instance.isControlPressed);
    if (isSelectAllShortcut) {
      _selectAllMinutesIfNonEmpty();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _pressKey(
        AlertTimeLimitModel.keyBackspace,
        tappedButtonId: 'numpad_key_backspace',
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _handleSave();
      return KeyEventResult.handled;
    }
    final ch = event.character;
    if (ch != null && RegExp(r'^\d$').hasMatch(ch)) {
      _pressKey(ch, tappedButtonId: 'numpad_key_$ch');
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _handleSave() {
    setState(() => _tappedPadButtons.add('numpad_save_button'));
    final validation = AlertTimeLimitModel.validateDigits(_digits);
    if (!validation.isValid || validation.minutes == null) {
      setState(() {
        _errorText = validation.errorMessage;
      });
      return;
    }
    Navigator.of(context).pop(validation.minutes!);
  }

  Widget _buildDigitButton({
    required String digit,
    required ThemeData theme,
    required bool isLight,
  }) {
    final buttonId = 'numpad_key_$digit';
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: FilledButton.tonal(
            key: Key(buttonId),
            onPressed: () => _pressKey(digit, tappedButtonId: buttonId),
            style: RousegridMonochromeTheme.tappedAwareButtonStyle(
              isLight: isLight,
              isTapped: _tappedPadButtons.contains(buttonId),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(
              digit,
              semanticsLabel: 'Number pad digit $digit',
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final colorScheme = theme.colorScheme;
    final displayValue = _digits.isEmpty ? '—' : _digits;
    final bool highlightAll = _isMinuteSelectedAll && _digits.isNotEmpty;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colorScheme.outline, width: 1.5),
      ),
      child: Focus(
        focusNode: _paneFocusNode,
        autofocus: true,
        onKeyEvent: _handleHardwareKeyEvent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Set Max Alert Time Limit',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Enter how many minutes the alarm will sound before stopping '
                  'automatically (${AlertTimeLimitModel.minMinutes}–'
                  '${AlertTimeLimitModel.maxMinutes} mins · Default: '
                  '${AlertTimeLimitModel.defaultMinutes} mins).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),

                // Digital Readout Box (auto-highlights / selects all minute digits when pane opens,
                // and re-selects all if tapped).
                Semantics(
                  textField: true,
                  focused: true,
                  selected: highlightAll,
                  label: 'Alert time limit minutes',
                  value: highlightAll
                      ? '$displayValue (${_digits == '1' ? 'min' : 'mins'}, all digits selected)'
                      : '$displayValue ${_digits == '1' ? 'min' : 'mins'}',
                  child: InkWell(
                    key: const Key('number_pad_readout_box'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: _digits.isEmpty ? null : _selectAllMinutesIfNonEmpty,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _errorText != null
                              ? colorScheme.error
                              : colorScheme.outline,
                          width: _errorText != null ? 2.0 : 1.5,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Container(
                            key: const Key('minute_select_all_highlight'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: highlightAll
                                  ? colorScheme.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              displayValue,
                              key: const Key('number_pad_display_text'),
                              style: theme.textTheme.displaySmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: highlightAll
                                    ? colorScheme.onPrimary
                                    : colorScheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _digits == '1' ? 'min' : 'mins',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _errorText!,
                    key: const Key('number_pad_error_text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: TextButton.icon(
                    key: const Key('numpad_reset_30_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: _tappedPadButtons.contains(
                        'numpad_reset_30_button',
                      ),
                    ),
                    onPressed: () => _pressKey(
                      AlertTimeLimitModel.keyResetDefault,
                      tappedButtonId: 'numpad_reset_30_button',
                    ),
                    icon: const Icon(Icons.restore, size: 18),
                    label: const Text('Reset to 30 mins (Default)'),
                  ),
                ),
              ),
              const SizedBox(height: 4),

              // 3x4 Custom On-Screen Number Pad
              Row(
                children: [
                  _buildDigitButton(digit: '1', theme: theme, isLight: isLight),
                  _buildDigitButton(digit: '2', theme: theme, isLight: isLight),
                  _buildDigitButton(digit: '3', theme: theme, isLight: isLight),
                ],
              ),
              Row(
                children: [
                  _buildDigitButton(digit: '4', theme: theme, isLight: isLight),
                  _buildDigitButton(digit: '5', theme: theme, isLight: isLight),
                  _buildDigitButton(digit: '6', theme: theme, isLight: isLight),
                ],
              ),
              Row(
                children: [
                  _buildDigitButton(digit: '7', theme: theme, isLight: isLight),
                  _buildDigitButton(digit: '8', theme: theme, isLight: isLight),
                  _buildDigitButton(digit: '9', theme: theme, isLight: isLight),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: OutlinedButton(
                          key: const Key('numpad_key_clear'),
                          onPressed: () => _pressKey(
                            AlertTimeLimitModel.keyClear,
                            tappedButtonId: 'numpad_key_clear',
                          ),
                          style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                            isLight: isLight,
                            isTapped: _tappedPadButtons.contains(
                              'numpad_key_clear',
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Clear',
                            semanticsLabel: 'Clear digits',
                          ),
                        ),
                      ),
                    ),
                  ),
                  _buildDigitButton(digit: '0', theme: theme, isLight: isLight),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: OutlinedButton(
                          key: const Key('numpad_key_backspace'),
                          onPressed: () => _pressKey(
                            AlertTimeLimitModel.keyBackspace,
                            tappedButtonId: 'numpad_key_backspace',
                          ),
                          style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                            isLight: isLight,
                            isTapped: _tappedPadButtons.contains(
                              'numpad_key_backspace',
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Icon(
                            Icons.backspace_outlined,
                            semanticLabel: 'Backspace',
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: TextButton(
                      key: const Key('numpad_cancel_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: _tappedPadButtons.contains(
                          'numpad_cancel_button',
                        ),
                      ),
                      onPressed: () {
                        setState(
                          () => _tappedPadButtons.add('numpad_cancel_button'),
                        );
                        Navigator.of(context).pop();
                      },
                      child: const Text('Cancel'),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: FilledButton.icon(
                      key: const Key('numpad_save_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: _tappedPadButtons.contains(
                          'numpad_save_button',
                        ),
                      ),
                      onPressed: _handleSave,
                      icon: const Icon(Icons.timer_outlined),
                      label: const Text('Save Time Limit'),
                    ),
                  ),
                ],
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
