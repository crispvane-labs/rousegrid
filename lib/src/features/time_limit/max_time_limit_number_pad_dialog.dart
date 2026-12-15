import 'package:material_ui/material_ui.dart';

import '../../alarm/alert_time_limit_model.dart';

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
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _digits = '${widget.initialMinutes}';
  }

  void _pressKey(String key) {
    setState(() {
      _digits = AlertTimeLimitModel.applyNumberPadKey(
        currentDigits: _digits,
        key: key,
      );
      final check = AlertTimeLimitModel.validateDigits(_digits);
      if (check.isValid) {
        _errorText = null;
      }
    });
  }

  void _handleSave() {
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
    required ColorScheme colorScheme,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Semantics(
          button: true,
          label: 'Number pad digit $digit',
          child: SizedBox(
            height: 48,
            child: FilledButton.tonal(
              key: Key('numpad_key_$digit'),
              onPressed: () => _pressKey(digit),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(digit),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final displayValue = _digits.isEmpty ? '—' : _digits;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Set Max Alert Time Limit',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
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

              // Digital Readout Box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _errorText != null
                        ? colorScheme.error
                        : colorScheme.outlineVariant,
                    width: _errorText != null ? 2 : 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      displayValue,
                      key: const Key('number_pad_display_text'),
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colorScheme.onSurface,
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
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const Key('numpad_reset_30_button'),
                  onPressed: () =>
                      _pressKey(AlertTimeLimitModel.keyResetDefault),
                  icon: const Icon(Icons.restore, size: 18),
                  label: const Text('Reset to 30 mins (Default)'),
                ),
              ),
              const SizedBox(height: 4),

              // 3x4 Custom On-Screen Number Pad
              Row(
                children: [
                  _buildDigitButton(
                    digit: '1',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  _buildDigitButton(
                    digit: '2',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  _buildDigitButton(
                    digit: '3',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                ],
              ),
              Row(
                children: [
                  _buildDigitButton(
                    digit: '4',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  _buildDigitButton(
                    digit: '5',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  _buildDigitButton(
                    digit: '6',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                ],
              ),
              Row(
                children: [
                  _buildDigitButton(
                    digit: '7',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  _buildDigitButton(
                    digit: '8',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  _buildDigitButton(
                    digit: '9',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Semantics(
                        button: true,
                        label: 'Clear digits',
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            key: const Key('numpad_key_clear'),
                            onPressed: () =>
                                _pressKey(AlertTimeLimitModel.keyClear),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Clear'),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _buildDigitButton(
                    digit: '0',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Semantics(
                        button: true,
                        label: 'Backspace',
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            key: const Key('numpad_key_backspace'),
                            onPressed: () =>
                                _pressKey(AlertTimeLimitModel.keyBackspace),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Icon(Icons.backspace_outlined),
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
                  SizedBox(
                    height: 48,
                    child: TextButton(
                      key: const Key('numpad_cancel_button'),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      key: const Key('numpad_save_button'),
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
    );
  }
}
