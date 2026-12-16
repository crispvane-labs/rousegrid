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

/// Shows Diemleaf's `Set Time` dialog with:
/// - Visual clock hour/minute selector view + bottom-left keyboard icon button,
/// - Number-pad mode (`KeyboardType.number`) that automatically highlights
///   (`Select All`) all digits in the Hour textbox on open and auto-highlights
///   all digits in the Minutes (or Hour) textbox whenever tapped/focused.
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
  late int _dialHour24;
  late int _dialMinute;
  bool _selectingMinutesOnDial = false;
  bool _useNumberPad = false;
  late bool _isPm;
  String? _validationError;
  final Set<String> _tappedTimeButtons = <String>{};

  late final TextEditingController _hourController;
  late final TextEditingController _minuteController;
  late final FocusNode _hourFocusNode;
  late final FocusNode _minuteFocusNode;

  @override
  void initState() {
    super.initState();
    _dialHour24 = widget.initialTime.hour;
    _dialMinute = widget.initialTime.minute;
    _isPm = _dialHour24 >= 12;
    _hourController = TextEditingController();
    _minuteController = TextEditingController();
    _hourFocusNode = FocusNode(debugLabel: 'diemleaf_hour_focus');
    _minuteFocusNode = FocusNode(debugLabel: 'diemleaf_minute_focus');
    _hourFocusNode.addListener(_onHourFocusChanged);
    _minuteFocusNode.addListener(_onMinuteFocusChanged);
  }

  @override
  void dispose() {
    _hourFocusNode.removeListener(_onHourFocusChanged);
    _minuteFocusNode.removeListener(_onMinuteFocusChanged);
    _hourFocusNode.dispose();
    _minuteFocusNode.dispose();
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  void _selectAllInController(TextEditingController ctrl) {
    if (ctrl.text.isEmpty) return;
    ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: ctrl.text.length,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ctrl.text.isNotEmpty) {
        ctrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: ctrl.text.length,
        );
      }
    });
  }

  void _onHourFocusChanged() {
    if (_hourFocusNode.hasFocus) {
      _selectAllInController(_hourController);
    }
  }

  void _onMinuteFocusChanged() {
    if (_minuteFocusNode.hasFocus) {
      _selectAllInController(_minuteController);
    }
  }

  String _formatHourForMode(int hour24, bool is24Hour) {
    if (is24Hour) return hour24.toString();
    final h12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    return h12.toString();
  }

  void _toggleInputMode(bool is24Hour) {
    setState(() {
      if (!_useNumberPad) {
        _useNumberPad = true;
        _isPm = _dialHour24 >= 12;
        final hStr = _formatHourForMode(_dialHour24, is24Hour);
        final mStr = _dialMinute.toString().padLeft(2, '0');
        _hourController.value = TextEditingValue(
          text: hStr,
          selection: TextSelection(baseOffset: 0, extentOffset: hStr.length),
        );
        _minuteController.value = TextEditingValue(
          text: mStr,
          selection: TextSelection(baseOffset: 0, extentOffset: mStr.length),
        );
        _validationError = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _hourFocusNode.requestFocus();
            _selectAllInController(_hourController);
          }
        });
      } else {
        RousegridKeyboardDismiss.hide(context);
        final parsed = _resolveNumberPadTime(is24Hour);
        if (parsed != null) {
          _dialHour24 = parsed.hour;
          _dialMinute = parsed.minute;
          _isPm = _dialHour24 >= 12;
        }
        _useNumberPad = false;
        _validationError = null;
      }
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
    if (!_useNumberPad) {
      Navigator.of(
        context,
      ).pop(TimeOfDay(hour: _dialHour24, minute: _dialMinute));
      return;
    }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final colorScheme = theme.colorScheme;
    final is24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final displayHourStr = _formatHourForMode(
      _dialHour24,
      is24Hour,
    ).padLeft(2, '0');
    final displayMinStr = _dialMinute.toString().padLeft(2, '0');

    return Dialog(
      key: const Key('diemleaf_set_time_dialog'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colorScheme.outline, width: 1.0),
      ),
      backgroundColor: colorScheme.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Set Time',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              if (!_useNumberPad) ...[
                // Visual Clock View: digital Hour : Minute header + AM/PM + 12-step clock ring grid
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _MonochromeTogglePill(
                      pillKey: const Key('diemleaf_clock_hour_pill'),
                      label: displayHourStr,
                      selected: !_selectingMinutesOnDial,
                      isLight: isLight,
                      textStyle: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      onTap: () =>
                          setState(() => _selectingMinutesOnDial = false),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        ':',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _MonochromeTogglePill(
                      pillKey: const Key('diemleaf_clock_minute_pill'),
                      label: displayMinStr,
                      selected: _selectingMinutesOnDial,
                      isLight: isLight,
                      textStyle: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      onTap: () =>
                          setState(() => _selectingMinutesOnDial = true),
                    ),
                    if (!is24Hour) ...[
                      const SizedBox(width: 10),
                      Column(
                        children: [
                          _MonochromeTogglePill(
                            pillKey: const Key('diemleaf_clock_am_button'),
                            label: _dialHour24 < 12 ? '✓ AM' : 'AM',
                            selected: _dialHour24 < 12,
                            isLight: isLight,
                            compact: true,
                            onTap: () {
                              setState(() {
                                if (_dialHour24 >= 12) _dialHour24 -= 12;
                                _isPm = false;
                              });
                            },
                          ),
                          const SizedBox(height: 4),
                          _MonochromeTogglePill(
                            pillKey: const Key('diemleaf_clock_pm_button'),
                            label: _dialHour24 >= 12 ? '✓ PM' : 'PM',
                            selected: _dialHour24 >= 12,
                            isLight: isLight,
                            compact: true,
                            onTap: () {
                              setState(() {
                                if (_dialHour24 < 12) _dialHour24 += 12;
                                _isPm = true;
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                if (!_selectingMinutesOnDial)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final h in (is24Hour
                          ? List<int>.generate(24, (i) => i)
                          : const <int>[12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]))
                        Builder(
                          builder: (context) {
                            final target24 = is24Hour
                                ? h
                                : (_dialHour24 >= 12
                                      ? (h == 12 ? 12 : h + 12)
                                      : (h == 12 ? 0 : h));
                            final selected = _dialHour24 == target24;
                            return _MonochromeTogglePill(
                              pillKey: Key('diemleaf_clock_hour_option_$h'),
                              label: is24Hour
                                  ? h.toString().padLeft(2, '0')
                                  : '$h',
                              selected: selected,
                              isLight: isLight,
                              compact: true,
                              onTap: () {
                                setState(() {
                                  _dialHour24 = target24;
                                  _selectingMinutesOnDial = true;
                                });
                              },
                            );
                          },
                        ),
                    ],
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (int m = 0; m < 60; m += 5)
                        _MonochromeTogglePill(
                          pillKey: Key('diemleaf_clock_min_option_$m'),
                          label: m.toString().padLeft(2, '0'),
                          selected: _dialMinute == m,
                          isLight: isLight,
                          compact: true,
                          onTap: () => setState(() => _dialMinute = m),
                        ),
                    ],
                  ),
              ] else ...[
                // Number Pad Mode with automatic Select-All on Hour & Minutes textboxes
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('diemleaf_set_time_hour_textfield'),
                        controller: _hourController,
                        focusNode: _hourFocusNode,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(2),
                        ],
                        onTapOutside:
                            RousegridKeyboardDismiss.onTextFieldTapOutside,
                        onTap: () => _selectAllInController(_hourController),
                        onChanged: (_) {
                          if (_validationError != null) {
                            setState(() => _validationError = null);
                          }
                        },
                        onSubmitted: (_) {
                          _minuteFocusNode.requestFocus();
                          _selectAllInController(_minuteController);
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
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(2),
                        ],
                        onTapOutside:
                            RousegridKeyboardDismiss.onTextFieldTapOutside,
                        onTap: () => _selectAllInController(_minuteController),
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
                  Wrap(
                    spacing: 8,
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
                ],
                if (_validationError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _validationError!,
                    key: const Key('diemleaf_set_time_error_text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      key: const Key('diemleaf_set_time_toggle_mode_button'),
                      tooltip: _useNumberPad
                          ? 'Switch back to clock dial'
                          : 'Open number pad to type hour and minutes',
                      style: RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                        isLight: isLight,
                        isTapped:
                            _useNumberPad ||
                            _tappedTimeButtons.contains(
                              'diemleaf_set_time_toggle_mode_button',
                            ),
                      ),
                      onPressed: () {
                        _tappedTimeButtons.add(
                          'diemleaf_set_time_toggle_mode_button',
                        );
                        _toggleInputMode(is24Hour);
                      },
                      icon: Icon(
                        _useNumberPad
                            ? Icons.access_time
                            : Icons.keyboard_alt_outlined,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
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
                ],
              ),
            ],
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
    this.compact = false,
    this.textStyle,
  });

  final Key pillKey;
  final String label;
  final bool selected;
  final bool isLight;
  final VoidCallback onTap;
  final bool compact;
  final TextStyle? textStyle;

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
        constraints: BoxConstraints(
          minWidth: compact ? 44 : 56,
          minHeight: compact ? 40 : 48,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: compact ? 6 : 10,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.fromBorderSide(side),
        ),
        child: Text(
          label,
          style: (textStyle ?? Theme.of(context).textTheme.labelLarge)
              ?.copyWith(
                color: fg,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
        ),
      ),
    );
  }
}
