import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../nlp/diemleaf_time_nlp.dart';
import '../../theme/keyboard_dismiss_helper.dart';
import '../../theme/rousegrid_monochrome_theme.dart';

/// Shows Diemleaf's interactive Date Picker dialog with clickable Month & Year
/// header buttons opening `Jump to Month` and `Jump to Year` (`Time Travel`).
Future<DateTime?> showDiemleafDatePickerDialog({
  required BuildContext context,
  required DateTime initialDate,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (dialogContext) =>
        _DiemleafDatePickerDialog(initialDate: initialDate),
  );
}

class _DiemleafDatePickerDialog extends StatefulWidget {
  const _DiemleafDatePickerDialog({required this.initialDate});

  final DateTime initialDate;

  @override
  State<_DiemleafDatePickerDialog> createState() =>
      _DiemleafDatePickerDialogState();
}

class _DiemleafDatePickerDialogState extends State<_DiemleafDatePickerDialog> {
  late YearMonthValue _displayedMonth;
  late final DateTime _today;
  late final YearMonthValue _todayMonth;
  final Set<String> _tappedDialogButtons = <String>{};

  static const List<String> _narrowWeekdayHeaders = <String>[
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  @override
  void initState() {
    super.initState();
    _displayedMonth = YearMonthValue(
      widget.initialDate.year,
      widget.initialDate.month,
    );
    final now = DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    _todayMonth = YearMonthValue(_today.year, _today.month);
  }

  Future<void> _openMonthJumpDialog() async {
    final textCtrl = TextEditingController();
    String? errorMsg;
    final jumpTapped = <String>{};
    final jumped = await showDialog<YearMonthValue>(
      context: context,
      builder: (jumpCtx) {
        return StatefulBuilder(
          builder: (ctx, setJumpState) {
            final isLight = Theme.of(ctx).brightness == Brightness.light;
            return AlertDialog(
              key: const Key('diemleaf_jump_to_month_dialog'),
              title: const Text('Jump to Month'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('diemleaf_month_jump_textfield'),
                    controller: textCtrl,
                    autofocus: true,
                    onTapOutside:
                        RousegridKeyboardDismiss.onTextFieldTapOutside,
                    onChanged: (_) {
                      if (errorMsg != null) {
                        setJumpState(() => errorMsg = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Month (words or number)',
                      hintText: 'e.g. March, three, 3, next month',
                      errorText: errorMsg,
                      errorMaxLines: 3,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton(
                    key: const Key('diemleaf_month_jump_cancel_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: jumpTapped.contains(
                        'diemleaf_month_jump_cancel_button',
                      ),
                    ),
                    onPressed: () {
                      setJumpState(
                        () => jumpTapped.add(
                          'diemleaf_month_jump_cancel_button',
                        ),
                      );
                      Navigator.of(jumpCtx).pop();
                    },
                    child: const Text('Cancel'),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton(
                    key: const Key('diemleaf_month_time_travel_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: jumpTapped.contains(
                        'diemleaf_month_time_travel_button',
                      ),
                    ),
                    onPressed: () {
                      setJumpState(
                        () => jumpTapped.add(
                          'diemleaf_month_time_travel_button',
                        ),
                      );
                      final parsed = MonthYearJumpParser.parseMonthJump(
                        rawInput: textCtrl.text,
                        currentDisplayed: _displayedMonth,
                        todayMonth: _todayMonth,
                      );
                      if (parsed != null) {
                        Navigator.of(jumpCtx).pop(parsed);
                      } else {
                        setJumpState(() {
                          errorMsg =
                              'Enter a month name (e.g. March), English word (three), or number (1-12).';
                        });
                      }
                    },
                    child: const Text('Time Travel'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    textCtrl.dispose();
    if (jumped != null && mounted) {
      setState(() => _displayedMonth = jumped);
    }
  }

  Future<void> _openYearJumpDialog() async {
    final textCtrl = TextEditingController();
    String? errorMsg;
    final jumpTapped = <String>{};
    final jumpedYear = await showDialog<int>(
      context: context,
      builder: (jumpCtx) {
        return StatefulBuilder(
          builder: (ctx, setJumpState) {
            final isLight = Theme.of(ctx).brightness == Brightness.light;
            return AlertDialog(
              key: const Key('diemleaf_jump_to_year_dialog'),
              title: const Text('Jump to Year'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('diemleaf_year_jump_textfield'),
                    controller: textCtrl,
                    autofocus: true,
                    onTapOutside:
                        RousegridKeyboardDismiss.onTextFieldTapOutside,
                    onChanged: (_) {
                      if (errorMsg != null) {
                        setJumpState(() => errorMsg = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Year (words or number)',
                      hintText: 'e.g. 2027, twenty twenty seven, next year',
                      errorText: errorMsg,
                      errorMaxLines: 3,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton(
                    key: const Key('diemleaf_year_jump_cancel_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: jumpTapped.contains(
                        'diemleaf_year_jump_cancel_button',
                      ),
                    ),
                    onPressed: () {
                      setJumpState(
                        () => jumpTapped.add(
                          'diemleaf_year_jump_cancel_button',
                        ),
                      );
                      Navigator.of(jumpCtx).pop();
                    },
                    child: const Text('Cancel'),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton(
                    key: const Key('diemleaf_year_time_travel_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: jumpTapped.contains(
                        'diemleaf_year_time_travel_button',
                      ),
                    ),
                    onPressed: () {
                      setJumpState(
                        () => jumpTapped.add(
                          'diemleaf_year_time_travel_button',
                        ),
                      );
                      final parsed = MonthYearJumpParser.parseYearJump(
                        rawInput: textCtrl.text,
                        currentDisplayedYear: _displayedMonth.year,
                        todayYear: _today.year,
                      );
                      if (parsed != null) {
                        Navigator.of(jumpCtx).pop(parsed);
                      } else {
                        setJumpState(() {
                          errorMsg =
                              'Enter a valid year between 1970 and 2200 in words or digits.';
                        });
                      }
                    },
                    child: const Text('Time Travel'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    textCtrl.dispose();
    if (jumpedYear != null && mounted) {
      setState(() {
        _displayedMonth = YearMonthValue(jumpedYear, _displayedMonth.month);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final colorScheme = theme.colorScheme;
    final monthLabel =
        MonthYearJumpParser.fullMonthNames[_displayedMonth.month - 1];
    final yearLabel = _displayedMonth.year.toString();

    final firstDay = DateTime(_displayedMonth.year, _displayedMonth.month, 1);
    final leadingEmpty = firstDay.weekday - 1;
    final daysInMonth = _displayedMonth.daysInMonth;
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;
    final weekCount = totalCells ~/ 7;

    return AlertDialog(
      key: const Key('diemleaf_date_picker_dialog'),
      titlePadding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            key: const Key('diemleaf_prev_month_button'),
            tooltip: 'Previous month',
            style: RousegridMonochromeTheme.tappedAwareIconButtonStyle(
              isLight: isLight,
              isTapped: _tappedDialogButtons.contains(
                'diemleaf_prev_month_button',
              ),
            ),
            onPressed: () {
              setState(() {
                _tappedDialogButtons.add('diemleaf_prev_month_button');
                _displayedMonth = _displayedMonth.plusMonths(-1);
              });
            },
            icon: const Icon(Icons.chevron_left),
          ),
          Flexible(
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton(
                  key: const Key('diemleaf_date_picker_month_button'),
                  style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                    isLight: isLight,
                    isTapped: _tappedDialogButtons.contains(
                      'diemleaf_date_picker_month_button',
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () {
                    setState(
                      () => _tappedDialogButtons.add(
                        'diemleaf_date_picker_month_button',
                      ),
                    );
                    _openMonthJumpDialog();
                  },
                  child: Text(monthLabel),
                ),
                OutlinedButton(
                  key: const Key('diemleaf_date_picker_year_button'),
                  style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                    isLight: isLight,
                    isTapped: _tappedDialogButtons.contains(
                      'diemleaf_date_picker_year_button',
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () {
                    setState(
                      () => _tappedDialogButtons.add(
                        'diemleaf_date_picker_year_button',
                      ),
                    );
                    _openYearJumpDialog();
                  },
                  child: Text(yearLabel),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('diemleaf_next_month_button'),
            tooltip: 'Next month',
            style: RousegridMonochromeTheme.tappedAwareIconButtonStyle(
              isLight: isLight,
              isTapped: _tappedDialogButtons.contains(
                'diemleaf_next_month_button',
              ),
            ),
            onPressed: () {
              setState(() {
                _tappedDialogButtons.add('diemleaf_next_month_button');
                _displayedMonth = _displayedMonth.plusMonths(1);
              });
            },
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                for (final wd in _narrowWeekdayHeaders)
                  Expanded(
                    child: Text(
                      wd,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (int week = 0; week < weekCount; week++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    for (int col = 0; col < 7; col++)
                      Builder(
                        builder: (context) {
                          final dayNum = week * 7 + col - leadingEmpty + 1;
                          if (dayNum < 1 || dayNum > daysInMonth) {
                            return const Expanded(child: SizedBox(height: 40));
                          }
                          final cellDate = DateTime(
                            _displayedMonth.year,
                            _displayedMonth.month,
                            dayNum,
                          );
                          final isSelected =
                              cellDate.year == widget.initialDate.year &&
                              cellDate.month == widget.initialDate.month &&
                              cellDate.day == widget.initialDate.day;
                          final isToday =
                              cellDate.year == _today.year &&
                              cellDate.month == _today.month &&
                              cellDate.day == _today.day;
                          final states = <WidgetState>{
                            if (isSelected) WidgetState.selected,
                          };
                          final bg =
                              RousegridMonochromeTheme.resolveDynamicButtonContainer(
                                isLight: isLight,
                                states: states,
                              );
                          final fg =
                              RousegridMonochromeTheme.resolveDynamicButtonForeground(
                                isLight: isLight,
                                states: states,
                              );
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: InkWell(
                                key: Key('diemleaf_day_cell_$dayNum'),
                                borderRadius: BorderRadius.circular(8),
                                onTap: () =>
                                    Navigator.of(context).pop(cellDate),
                                child: Container(
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: bg,
                                    borderRadius: BorderRadius.circular(8),
                                    border: isSelected
                                        ? Border.all(color: fg, width: 2.0)
                                        : (isToday
                                              ? Border.all(
                                                  color: colorScheme.onSurface,
                                                  width: 1.5,
                                                )
                                              : null),
                                  ),
                                  child: Text(
                                    '$dayNum',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: fg,
                                      fontWeight: (isSelected || isToday)
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: OutlinedButton(
            key: const Key('diemleaf_date_picker_cancel_button'),
            style: RousegridMonochromeTheme.tappedAwareButtonStyle(
              isLight: isLight,
              isTapped: _tappedDialogButtons.contains(
                'diemleaf_date_picker_cancel_button',
              ),
            ),
            onPressed: () {
              setState(
                () => _tappedDialogButtons.add(
                  'diemleaf_date_picker_cancel_button',
                ),
              );
              Navigator.of(context).pop();
            },
            child: const Text('Cancel'),
          ),
        ),
      ],
    );
  }
}

/// Custom [TextEditingController] that renders selected digits inside the
/// active time textbox with an opaque monochrome highlight:
/// - **Light Mode:** `#000000` black background with `#FFFFFF` white text.
/// - **Dark Mode:** `#FFFFFF` white background with `#000000` black text.
class MonochromeHighlightTextEditingController extends TextEditingController {
  MonochromeHighlightTextEditingController({super.text});

  bool isFieldActive = false;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final highlightBg = isLight
        ? RousegridMonochromeTheme.pureBlack
        : RousegridMonochromeTheme.pureWhite;
    final highlightFg = isLight
        ? RousegridMonochromeTheme.pureWhite
        : RousegridMonochromeTheme.pureBlack;
    final rawText = value.text;
    final sel = value.selection;

    if (!isFieldActive || rawText.isEmpty || !sel.isValid || sel.isCollapsed) {
      return TextSpan(style: style, text: rawText);
    }

    final start = sel.start.clamp(0, rawText.length);
    final end = sel.end.clamp(0, rawText.length);
    if (end <= start) {
      return TextSpan(style: style, text: rawText);
    }

    return TextSpan(
      style: style,
      children: <InlineSpan>[
        if (start > 0) TextSpan(text: rawText.substring(0, start)),
        TextSpan(
          text: rawText.substring(start, end),
          style: (style ?? const TextStyle()).copyWith(
            backgroundColor: highlightBg,
            color: highlightFg,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (end < rawText.length) TextSpan(text: rawText.substring(end)),
      ],
    );
  }
}

enum _SetTimeFieldTarget { hour, minute }

/// Shows Rousegrid's number-pad-only `Set Time` dialog:
/// - Eliminates the multiple `1–12` hour and `00–55` minute selector buttons.
/// - On open, highlights (`Select All` with black background and white text in
///   Light Mode; white background and black text in Dark Mode) **only** the
///   numbers in the `Hour` textbox.
/// - Displays only the monochrome `0–9` number pad (`1–9`, `Clear`, `0`,
///   `Backspace`) for entering `Hour` or `Minutes`.
Future<TimeOfDay?> showDiemleafSetTimeDialog({
  required BuildContext context,
  required TimeOfDay initialTime,
}) {
  return showDialog<TimeOfDay>(
    context: context,
    builder: (dialogContext) =>
        _DiemleafSetTimeDialog(initialTime: initialTime),
  );
}

class _DiemleafSetTimeDialog extends StatefulWidget {
  const _DiemleafSetTimeDialog({required this.initialTime});

  final TimeOfDay initialTime;

  @override
  State<_DiemleafSetTimeDialog> createState() => _DiemleafSetTimeDialogState();
}

class _DiemleafSetTimeDialogState extends State<_DiemleafSetTimeDialog> {
  static const String _keyClear = 'CLEAR';
  static const String _keyBackspace = 'BACKSPACE';

  bool _initializedFromContext = false;
  bool _is24Hour = false;
  late bool _isPm;
  _SetTimeFieldTarget _activeField = _SetTimeFieldTarget.hour;
  String? _validationError;
  final Set<String> _tappedTimeButtons = <String>{};

  late final MonochromeHighlightTextEditingController _hourController;
  late final MonochromeHighlightTextEditingController _minuteController;
  late final FocusNode _dialogKeyFocusNode;
  late final FocusNode _hourFocusNode;
  late final FocusNode _minuteFocusNode;

  @override
  void initState() {
    super.initState();
    _isPm = widget.initialTime.hour >= 12;
    _hourController = MonochromeHighlightTextEditingController()
      ..isFieldActive = true;
    _minuteController = MonochromeHighlightTextEditingController()
      ..isFieldActive = false;
    _dialogKeyFocusNode = FocusNode(debugLabel: 'diemleaf_set_time_key_focus');
    _hourFocusNode = FocusNode(debugLabel: 'diemleaf_hour_focus');
    _minuteFocusNode = FocusNode(debugLabel: 'diemleaf_minute_focus');
    _hourFocusNode.addListener(_onHourFocusChanged);
    _minuteFocusNode.addListener(_onMinuteFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currentIs24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    if (!_initializedFromContext) {
      _initializedFromContext = true;
      _is24Hour = currentIs24Hour;
      final hStr = _formatHourForMode(widget.initialTime.hour, _is24Hour);
      final mStr = widget.initialTime.minute.toString().padLeft(2, '0');
      _activeField = _SetTimeFieldTarget.hour;
      _hourController
        ..isFieldActive = true
        ..value = TextEditingValue(
          text: hStr,
          selection: TextSelection(baseOffset: 0, extentOffset: hStr.length),
        );
      _minuteController
        ..isFieldActive = false
        ..value = TextEditingValue(
          text: mStr,
          selection: TextSelection.collapsed(offset: mStr.length),
        );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _hourFocusNode.requestFocus();
          _activateField(_SetTimeFieldTarget.hour, selectAll: true);
        }
      });
    } else if (_is24Hour != currentIs24Hour) {
      _is24Hour = currentIs24Hour;
    }
  }

  @override
  void dispose() {
    _hourFocusNode.removeListener(_onHourFocusChanged);
    _minuteFocusNode.removeListener(_onMinuteFocusChanged);
    _dialogKeyFocusNode.dispose();
    _hourFocusNode.dispose();
    _minuteFocusNode.dispose();
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  KeyEventResult _handleHardwareKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.tab) {
      final nextTarget = _activeField == _SetTimeFieldTarget.hour
          ? _SetTimeFieldTarget.minute
          : _SetTimeFieldTarget.hour;
      setState(() {
        if (nextTarget == _SetTimeFieldTarget.hour) {
          _hourFocusNode.requestFocus();
        } else {
          _minuteFocusNode.requestFocus();
        }
        _activateField(nextTarget, selectAll: true);
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _applyPadKey(_keyBackspace, buttonId: 'set_time_numpad_key_backspace');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _confirmSelection(_is24Hour);
      return KeyEventResult.handled;
    }
    final ch = event.character;
    if (ch != null && RegExp(r'^\d$').hasMatch(ch)) {
      _applyPadKey(ch, buttonId: 'set_time_numpad_key_$ch');
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _activateField(_SetTimeFieldTarget target, {required bool selectAll}) {
    final isHour = target == _SetTimeFieldTarget.hour;
    final activeCtrl = isHour ? _hourController : _minuteController;
    final inactiveCtrl = isHour ? _minuteController : _hourController;

    _activeField = target;
    _hourController.isFieldActive = isHour;
    _minuteController.isFieldActive = !isHour;

    if (!inactiveCtrl.selection.isCollapsed) {
      inactiveCtrl.selection = TextSelection.collapsed(
        offset: inactiveCtrl.text.length,
      );
    }

    if (selectAll && activeCtrl.text.isNotEmpty) {
      activeCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: activeCtrl.text.length,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _activeField == target &&
            activeCtrl.text.isNotEmpty &&
            selectAll) {
          activeCtrl.selection = TextSelection(
            baseOffset: 0,
            extentOffset: activeCtrl.text.length,
          );
        }
      });
    }
  }

  void _onHourFocusChanged() {
    if (_hourFocusNode.hasFocus && _activeField != _SetTimeFieldTarget.hour) {
      setState(() {
        _activateField(_SetTimeFieldTarget.hour, selectAll: true);
      });
    }
  }

  void _onMinuteFocusChanged() {
    if (_minuteFocusNode.hasFocus &&
        _activeField != _SetTimeFieldTarget.minute) {
      setState(() {
        _activateField(_SetTimeFieldTarget.minute, selectAll: true);
      });
    }
  }

  String _formatHourForMode(int hour24, bool is24Hour) {
    if (is24Hour) return hour24.toString();
    final h12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    return h12.toString();
  }

  void _applyPadKey(String key, {required String buttonId}) {
    final activeCtrl = _activeField == _SetTimeFieldTarget.hour
        ? _hourController
        : _minuteController;
    final currentText = activeCtrl.text;
    final sel = activeCtrl.selection;
    final hasRangeSelection =
        sel.isValid && !sel.isCollapsed && sel.end > sel.start;

    String nextText = currentText;
    if (key == _keyClear) {
      nextText = '';
    } else if (key == _keyBackspace) {
      if (hasRangeSelection) {
        final start = sel.start.clamp(0, currentText.length);
        final end = sel.end.clamp(0, currentText.length);
        nextText =
            currentText.substring(0, start) + currentText.substring(end);
      } else if (currentText.isNotEmpty) {
        nextText = currentText.substring(0, currentText.length - 1);
      }
    } else {
      // Digit '0'..'9'
      if (hasRangeSelection) {
        final start = sel.start.clamp(0, currentText.length);
        final end = sel.end.clamp(0, currentText.length);
        final candidate =
            currentText.substring(0, start) + key + currentText.substring(end);
        nextText = candidate.length <= 2
            ? candidate
            : candidate.substring(0, 2);
      } else if (currentText.length < 2) {
        nextText = '$currentText$key';
      } else {
        // Already 2 digits with collapsed cursor -> replace cleanly with newly typed digit
        nextText = key;
      }
    }

    setState(() {
      _tappedTimeButtons.add(buttonId);
      _validationError = null;
      activeCtrl.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
      );
    });
  }

  TimeOfDay? _resolveNumberPadTime(bool is24Hour) {
    final rawHour = int.tryParse(_hourController.text.trim());
    if (rawHour == null) return null;
    final minText = _minuteController.text.trim();
    final rawMin = int.tryParse(minText.isEmpty ? '0' : minText);
    if (rawMin == null || rawMin < 0 || rawMin > 59) return null;

    int hour24;
    if (is24Hour) {
      if (rawHour < 0 || rawHour > 23) return null;
      hour24 = rawHour;
    } else {
      if (rawHour < 1 || rawHour > 12) return null;
      if (_isPm && rawHour != 12) {
        hour24 = rawHour + 12;
      } else if (!_isPm && rawHour == 12) {
        hour24 = 0;
      } else {
        hour24 = rawHour;
      }
    }
    return TimeOfDay(hour: hour24, minute: rawMin);
  }

  void _confirmSelection(bool is24Hour) {
    final parsed = _resolveNumberPadTime(is24Hour);
    if (parsed != null) {
      RousegridKeyboardDismiss.hide(context);
      Navigator.of(context).pop(parsed);
    } else {
      setState(() {
        _validationError = is24Hour
            ? 'Enter hour 0–23 and minutes 00–59.'
            : 'Enter hour 1–12 and minutes 00–59.';
      });
    }
  }

  Widget _buildTimePadDigitButton({
    required String digit,
    required ThemeData theme,
    required bool isLight,
  }) {
    final buttonId = 'set_time_numpad_key_$digit';
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: ExcludeFocus(
            child: FilledButton.tonal(
              key: Key(buttonId),
              onPressed: () => _applyPadKey(digit, buttonId: buttonId),
              style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                isLight: isLight,
                isTapped: _tappedTimeButtons.contains(buttonId),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(
                digit,
                semanticsLabel: 'Time number pad digit $digit',
              ),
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
    final is24Hour = MediaQuery.alwaysUse24HourFormatOf(context);

    return Dialog(
      key: const Key('diemleaf_set_time_dialog'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colorScheme.outline, width: 1.0),
      ),
      backgroundColor: colorScheme.surface,
      child: Focus(
        focusNode: _dialogKeyFocusNode,
        onKeyEvent: _handleHardwareKeyEvent,
        child: Theme(
          data: theme.copyWith(
            textSelectionTheme: TextSelectionThemeData(
              cursorColor: colorScheme.onSurface,
              selectionColor: Colors.transparent,
              selectionHandleColor: colorScheme.onSurface,
            ),
          ),
          child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Set Time',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Hour & Minutes Textboxes (only Hour numbers highlighted on open)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('diemleaf_set_time_hour_textfield'),
                        controller: _hourController,
                        focusNode: _hourFocusNode,
                        keyboardType: TextInputType.none,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        textInputAction: TextInputAction.next,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(2),
                        ],
                        onTap: () {
                          setState(() {
                            _hourFocusNode.requestFocus();
                            _activateField(
                              _SetTimeFieldTarget.hour,
                              selectAll: true,
                            );
                          });
                        },
                        onChanged: (_) {
                          if (_validationError != null) {
                            setState(() => _validationError = null);
                          }
                        },
                        onSubmitted: (_) {
                          setState(() {
                            _minuteFocusNode.requestFocus();
                            _activateField(
                              _SetTimeFieldTarget.minute,
                              selectAll: true,
                            );
                          });
                        },
                        decoration: InputDecoration(
                          labelText: is24Hour ? 'Hour (0–23)' : 'Hour (1–12)',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        ':',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        key: const Key('diemleaf_set_time_minute_textfield'),
                        controller: _minuteController,
                        focusNode: _minuteFocusNode,
                        keyboardType: TextInputType.none,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        textInputAction: TextInputAction.done,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(2),
                        ],
                        onTap: () {
                          setState(() {
                            _minuteFocusNode.requestFocus();
                            _activateField(
                              _SetTimeFieldTarget.minute,
                              selectAll: true,
                            );
                          });
                        },
                        onChanged: (_) {
                          if (_validationError != null) {
                            setState(() => _validationError = null);
                          }
                        },
                        onSubmitted: (_) => _confirmSelection(is24Hour),
                        decoration: const InputDecoration(
                          labelText: 'Minutes (00–59)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),

                if (!is24Hour) ...[
                  const SizedBox(height: 12),
                  ExcludeFocus(
                    child: Wrap(
                      spacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        _MonochromeTogglePill(
                          pillKey: const Key('diemleaf_set_time_am_chip'),
                          label: !_isPm ? '✓ AM' : 'AM',
                          selected: !_isPm,
                          isLight: isLight,
                          onTap: () => setState(() => _isPm = false),
                        ),
                        _MonochromeTogglePill(
                          pillKey: const Key('diemleaf_set_time_pm_chip'),
                          label: _isPm ? '✓ PM' : 'PM',
                          selected: _isPm,
                          isLight: isLight,
                          onTap: () => setState(() => _isPm = true),
                        ),
                      ],
                    ),
                  ),
                ],

                if (_validationError != null) ...[
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _validationError!,
                      key: const Key('diemleaf_set_time_error_text'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // Dedicated Monochrome Number Pad (0–9, Clear, Backspace)
                Column(
                  key: const Key('diemleaf_set_time_number_pad'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        _buildTimePadDigitButton(
                          digit: '1',
                          theme: theme,
                          isLight: isLight,
                        ),
                        _buildTimePadDigitButton(
                          digit: '2',
                          theme: theme,
                          isLight: isLight,
                        ),
                        _buildTimePadDigitButton(
                          digit: '3',
                          theme: theme,
                          isLight: isLight,
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        _buildTimePadDigitButton(
                          digit: '4',
                          theme: theme,
                          isLight: isLight,
                        ),
                        _buildTimePadDigitButton(
                          digit: '5',
                          theme: theme,
                          isLight: isLight,
                        ),
                        _buildTimePadDigitButton(
                          digit: '6',
                          theme: theme,
                          isLight: isLight,
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        _buildTimePadDigitButton(
                          digit: '7',
                          theme: theme,
                          isLight: isLight,
                        ),
                        _buildTimePadDigitButton(
                          digit: '8',
                          theme: theme,
                          isLight: isLight,
                        ),
                        _buildTimePadDigitButton(
                          digit: '9',
                          theme: theme,
                          isLight: isLight,
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: ExcludeFocus(
                                child: OutlinedButton(
                                  key: const Key('set_time_numpad_key_clear'),
                                  onPressed: () => _applyPadKey(
                                    _keyClear,
                                    buttonId: 'set_time_numpad_key_clear',
                                  ),
                                  style:
                                      RousegridMonochromeTheme.tappedAwareButtonStyle(
                                        isLight: isLight,
                                        isTapped: _tappedTimeButtons.contains(
                                          'set_time_numpad_key_clear',
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                  child: const Text(
                                    'Clear',
                                    semanticsLabel: 'Clear active time field',
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        _buildTimePadDigitButton(
                          digit: '0',
                          theme: theme,
                          isLight: isLight,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: ExcludeFocus(
                                child: OutlinedButton(
                                  key: const Key(
                                    'set_time_numpad_key_backspace',
                                  ),
                                  onPressed: () => _applyPadKey(
                                    _keyBackspace,
                                    buttonId: 'set_time_numpad_key_backspace',
                                  ),
                                  style:
                                      RousegridMonochromeTheme.tappedAwareButtonStyle(
                                        isLight: isLight,
                                        isTapped: _tappedTimeButtons.contains(
                                          'set_time_numpad_key_backspace',
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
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
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: OutlinedButton(
                          key: const Key('diemleaf_set_time_cancel_button'),
                          style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                            isLight: isLight,
                            isTapped: _tappedTimeButtons.contains(
                              'diemleaf_set_time_cancel_button',
                            ),
                          ),
                          onPressed: () {
                            setState(
                              () => _tappedTimeButtons.add(
                                'diemleaf_set_time_cancel_button',
                              ),
                            );
                            RousegridKeyboardDismiss.hide(context);
                            Navigator.of(context).pop();
                          },
                          child: const Text('Cancel'),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: OutlinedButton(
                          key: const Key('diemleaf_set_time_ok_button'),
                          style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                            isLight: isLight,
                            isTapped: _tappedTimeButtons.contains(
                              'diemleaf_set_time_ok_button',
                            ),
                          ),
                          onPressed: () {
                            setState(
                              () => _tappedTimeButtons.add(
                                'diemleaf_set_time_ok_button',
                              ),
                            );
                            _confirmSelection(is24Hour);
                          },
                          child: const Text('OK'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonochromeTogglePill extends StatelessWidget {
  const _MonochromeTogglePill({
    required this.pillKey,
    required this.label,
    required this.selected,
    required this.isLight,
    required this.onTap,
  });

  final Key pillKey;
  final String label;
  final bool selected;
  final bool isLight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final states = <WidgetState>{if (selected) WidgetState.selected};
    final bg = RousegridMonochromeTheme.resolveDynamicButtonContainer(
      isLight: isLight,
      states: states,
    );
    final fg = RousegridMonochromeTheme.resolveDynamicButtonForeground(
      isLight: isLight,
      states: states,
    );
    final side = RousegridMonochromeTheme.resolveDynamicButtonSide(
      isLight: isLight,
      states: states,
    );

    return InkWell(
      key: pillKey,
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.fromBorderSide(side),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: fg,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
