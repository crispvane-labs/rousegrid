import 'package:material_ui/material_ui.dart';

import '../../alarm/daily_alarm_schedule_model.dart';
import '../../alarm/device_timezone_info.dart';
import '../../nlp/diemleaf_time_nlp.dart';
import '../../theme/keyboard_dismiss_helper.dart';
import '../../theme/rousegrid_monochrome_theme.dart';
import '../../voice/language_detector.dart';
import '../../voice/preset_message_model.dart';
import '../preset_message/preset_message_controller.dart';
import 'diemleaf_date_time_dialogs.dart';

class CalendarEventAlarmEditResult {
  const CalendarEventAlarmEditResult({
    required this.deleted,
    this.schedule,
    this.alertChoice,
    this.recognizedDurationMinutes,
  });

  final bool deleted;
  final DailyAlarmSchedule? schedule;
  final DiemleafAlarmAlertChoice? alertChoice;
  final int? recognizedDurationMinutes;
}

const Color _diemleafYellowStarColor = Color(0xFFFFC107);

const List<MapEntry<int, String>> _weekRowDays = <MapEntry<int, String>>[
  MapEntry(DateTime.sunday, 'S'),
  MapEntry(DateTime.monday, 'M'),
  MapEntry(DateTime.tuesday, 'T'),
  MapEntry(DateTime.wednesday, 'W'),
  MapEntry(DateTime.thursday, 'T'),
  MapEntry(DateTime.friday, 'F'),
  MapEntry(DateTime.saturday, 'S'),
];

const List<MapEntry<int, String>> _monthLabels = <MapEntry<int, String>>[
  MapEntry(1, 'Jan'),
  MapEntry(2, 'Feb'),
  MapEntry(3, 'Mar'),
  MapEntry(4, 'Apr'),
  MapEntry(5, 'May'),
  MapEntry(6, 'Jun'),
  MapEntry(7, 'Jul'),
  MapEntry(8, 'Aug'),
  MapEntry(9, 'Sept'),
  MapEntry(10, 'Oct'),
  MapEntry(11, 'Nov'),
  MapEntry(12, 'Dec'),
];

const List<String> _commonIanaZones = <String>[
  'Australia/Melbourne',
  'Australia/Sydney',
  'Australia/Brisbane',
  'Australia/Adelaide',
  'Australia/Perth',
  'Pacific/Auckland',
  'Asia/Tokyo',
  'Asia/Seoul',
  'Asia/Shanghai',
  'Asia/Hong_Kong',
  'Asia/Taipei',
  'Asia/Singapore',
  'Asia/Kolkata',
  'Asia/Dubai',
  'Europe/London',
  'Europe/Paris',
  'Europe/Berlin',
  'Europe/Zurich',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'America/Toronto',
  'America/Vancouver',
  'America/Sao_Paulo',
  'UTC',
];

Future<CalendarEventAlarmEditResult?> showDiemleafEditCalendarEventSheet({
  required BuildContext context,
  required PresetMessageController presetController,
  required DailyAlarmSchedule initialSchedule,
  required DiemleafAlarmAlertChoice initialAlertChoice,
  required DeviceTimeZoneInfo deviceTimeZoneInfo,
  required List<String> allKnownTags,
}) {
  return showModalBottomSheet<CalendarEventAlarmEditResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      side: BorderSide(
        color: Theme.of(context).colorScheme.outline,
        width: 1.0,
      ),
    ),
    builder: (sheetContext) {
      return FractionallySizedBox(
        heightFactor: 0.94,
        child: _DiemleafCalendarEventEditorSheet(
          presetController: presetController,
          initialSchedule: initialSchedule,
          initialAlertChoice: initialAlertChoice,
          deviceTimeZoneInfo: deviceTimeZoneInfo,
          allKnownTags: allKnownTags,
        ),
      );
    },
  );
}

class _DiemleafCalendarEventEditorSheet extends StatefulWidget {
  const _DiemleafCalendarEventEditorSheet({
    required this.presetController,
    required this.initialSchedule,
    required this.initialAlertChoice,
    required this.deviceTimeZoneInfo,
    required this.allKnownTags,
  });

  final PresetMessageController presetController;
  final DailyAlarmSchedule initialSchedule;
  final DiemleafAlarmAlertChoice initialAlertChoice;
  final DeviceTimeZoneInfo deviceTimeZoneInfo;
  final List<String> allKnownTags;

  @override
  State<_DiemleafCalendarEventEditorSheet> createState() =>
      _DiemleafCalendarEventEditorSheetState();
}

class _DiemleafCalendarEventEditorSheetState
    extends State<_DiemleafCalendarEventEditorSheet> {
  late bool _isPinned;
  late final TextEditingController _titleController;
  late DateTime _startDate;
  late TimeOfDay _startTime;
  late final TextEditingController _durationController;
  int? _recognizedDurationMinutes;
  late DateTime _endDate;
  late TimeOfDay _endTime;
  String? _selectedZoneId;

  late AlarmRepeatPreset _repeatPreset;
  late final TextEditingController _customIntervalController;
  late AlarmCustomUnit _customUnit;
  late Set<int> _customWeekDays;
  late AlarmMonthlySubMode _monthlySubMode;
  late Set<int> _customMonthDays;
  late Set<int> _customYearMonths;
  late bool _yearlyUseOrdinal;
  late AlarmOrdinalPosition _ordinalPosition;
  late AlarmRelativeDayUnit _relativeDayUnit;
  late AlarmRepeatEndMode _endMode;
  late DateTime _endUntilDate;
  late final TextEditingController _endOccurrencesController;

  late DiemleafAlarmAlertChoice _alertChoice;
  late List<String> _tags;
  late final TextEditingController _newTagController;
  String? _errorMessage;

  final Map<String, TextEditingController> _entryControllers =
      <String, TextEditingController>{};
  final Map<String, FocusNode> _entryFocusNodes = <String, FocusNode>{};
  late final TextEditingController _presetSearchController;
  bool _showPresetSearchOperators = false;
  bool _archivedPresetsExpanded = false;
  final Set<String> _tappedSheetButtons = <String>{};
  final Map<String, String> _tappedSheetGroups = <String, String>{};

  bool _isSheetButtonTapped(String id) =>
      _tappedSheetButtons.contains(id) ||
      widget.presetController.isButtonTapped(id);

  void _markSheetButtonTapped(String id, {String? exclusiveGroup}) {
    setState(() {
      if (exclusiveGroup != null) {
        final prev = _tappedSheetGroups[exclusiveGroup];
        if (prev != null && prev != id) {
          _tappedSheetButtons.remove(prev);
        }
        _tappedSheetGroups[exclusiveGroup] = id;
      }
      _tappedSheetButtons.add(id);
    });
  }

  static const List<MapEntry<String, String>> _presetOperatorChips = [
    MapEntry('AND', ' AND '),
    MapEntry('OR', ' OR '),
    MapEntry('NOT', 'NOT '),
    MapEntry('"phrase"', '"drink water"'),
    MapEntry('(group)', '(coffee OR 咖啡) '),
    MapEntry('-exclude', '-tea '),
    MapEntry('prefix*', 'water*'),
    MapEntry('AROUND(4)', 'coffee AROUND(4) water'),
    MapEntry('#tag', '#morning'),
    MapEntry('has:tag', 'has:tag'),
    MapEntry('lang:', 'lang:zh'),
  ];

  @override
  void initState() {
    super.initState();
    final s = widget.initialSchedule;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    _isPinned = s.isPinned;
    _titleController = TextEditingController(text: s.effectiveTitle);
    _startDate = DailyAlarmSchedule.parseIsoDate(s.startDateIso) ?? today;
    _startTime = TimeOfDay(hour: s.hour, minute: s.minute);
    _durationController = TextEditingController();
    _recognizedDurationMinutes = null;

    final defaultEndDt = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
      _startTime.hour,
      _startTime.minute,
    ).add(const Duration(minutes: 30));
    _endDate =
        DailyAlarmSchedule.parseIsoDate(s.endDateIso) ??
        DateTime(defaultEndDt.year, defaultEndDt.month, defaultEndDt.day);
    _endTime = DailyAlarmSchedule.isValidTime(s.endHour, s.endMinute)
        ? TimeOfDay(hour: s.endHour, minute: s.endMinute)
        : TimeOfDay(hour: defaultEndDt.hour, minute: defaultEndDt.minute);
    _recalculateEndFromStart();
    _selectedZoneId = s.zoneId;

    _repeatPreset = s.repeatPreset;
    _customIntervalController = TextEditingController(
      text: s.customInterval.toString(),
    );
    _customUnit = s.customUnit;
    _customWeekDays = s.customWeekDays.isEmpty
        ? <int>{_startDate.weekday}
        : Set<int>.from(s.customWeekDays);
    _monthlySubMode = s.monthlySubMode;
    _customMonthDays = s.customMonthDays.isEmpty
        ? <int>{_startDate.day}
        : Set<int>.from(s.customMonthDays);
    _customYearMonths = s.customYearMonths.isEmpty
        ? <int>{_startDate.month}
        : Set<int>.from(s.customYearMonths);
    _yearlyUseOrdinal = s.yearlyUseOrdinal;
    _ordinalPosition = s.ordinalPosition;
    _relativeDayUnit = s.relativeDayUnit;
    _endMode = s.endMode;
    _endUntilDate =
        DailyAlarmSchedule.parseIsoDate(s.endUntilDateIso) ??
        DateTime(_startDate.year, _startDate.month + 3, _startDate.day);
    _endOccurrencesController = TextEditingController(
      text: s.endOccurrences.toString(),
    );

    _alertChoice = widget.initialAlertChoice;
    _tags = List<String>.from(s.tags);
    _newTagController = TextEditingController();

    _presetSearchController = TextEditingController(
      text: widget.presetController.presetSearchQuery,
    );
    _syncEntryControllers();
    widget.presetController.addListener(_syncFromPresetController);
  }

  void _syncEntryControllers() {
    final entries = widget.presetController.draftEntries;
    final liveIds = entries.map((e) => e.id).toSet();

    final staleIds = _entryControllers.keys
        .where((id) => !liveIds.contains(id))
        .toList();
    for (final staleId in staleIds) {
      _entryControllers.remove(staleId)?.dispose();
      _entryFocusNodes.remove(staleId)?.dispose();
    }

    for (final entry in entries) {
      final existing = _entryControllers[entry.id];
      if (existing == null) {
        _entryControllers[entry.id] = TextEditingController(text: entry.text);
      } else if (existing.text != entry.text) {
        existing.value = TextEditingValue(
          text: entry.text,
          selection: TextSelection.collapsed(offset: entry.text.length),
        );
      }
      _entryFocusNodes.putIfAbsent(
        entry.id,
        () => FocusNode(debugLabel: 'edit_alarm_preset_entry_${entry.id}'),
      );
    }
  }

  void _syncFromPresetController() {
    _syncEntryControllers();
    final query = widget.presetController.presetSearchQuery;
    if (_presetSearchController.text != query) {
      _presetSearchController.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _insertPresetSearchOperator(String snippet) {
    final current = _presetSearchController.text;
    final next = current.isEmpty
        ? snippet.trimLeft()
        : (current.endsWith(' ') || snippet.startsWith(' ')
              ? '$current$snippet'
              : '$current $snippet');
    _presetSearchController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    widget.presetController.setPresetSearchQuery(next);
  }

  @override
  void dispose() {
    widget.presetController.removeListener(_syncFromPresetController);
    _presetSearchController.dispose();
    for (final c in _entryControllers.values) {
      c.dispose();
    }
    _entryControllers.clear();
    for (final f in _entryFocusNodes.values) {
      f.dispose();
    }
    _entryFocusNodes.clear();
    _titleController.dispose();
    _durationController.dispose();
    _customIntervalController.dispose();
    _endOccurrencesController.dispose();
    _newTagController.dispose();
    super.dispose();
  }

  static String _formatTimeLabel(TimeOfDay t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    final period = t.hour >= 12 ? 'PM' : 'AM';
    final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$hh:$mm ($h12:$mm $period)';
  }

  void _recalculateEndFromStart() {
    final startDt = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
      _startTime.hour,
      _startTime.minute,
    );
    if (_recognizedDurationMinutes != null) {
      final nextEnd = startDt.add(
        Duration(minutes: _recognizedDurationMinutes!),
      );
      _endDate = DateTime(nextEnd.year, nextEnd.month, nextEnd.day);
      _endTime = TimeOfDay(hour: nextEnd.hour, minute: nextEnd.minute);
      return;
    }
    final curEnd = DateTime(
      _endDate.year,
      _endDate.month,
      _endDate.day,
      _endTime.hour,
      _endTime.minute,
    );
    if (!curEnd.isAfter(startDt)) {
      final bumped = startDt.add(const Duration(minutes: 30));
      _endDate = DateTime(bumped.year, bumped.month, bumped.day);
      _endTime = TimeOfDay(hour: bumped.hour, minute: bumped.minute);
    }
  }

  void _onDurationChanged(String raw) {
    final filtered = PlainEnglishDurationParser.filterPlainEnglishInput(raw);
    if (filtered != raw) {
      _durationController.value = TextEditingValue(
        text: filtered,
        selection: TextSelection.collapsed(offset: filtered.length),
      );
    }
    final mins = PlainEnglishDurationParser.parseMinutes(filtered);
    setState(() {
      _recognizedDurationMinutes = mins;
      if (mins != null) {
        final startDt = DateTime(
          _startDate.year,
          _startDate.month,
          _startDate.day,
          _startTime.hour,
          _startTime.minute,
        );
        final endDt = startDt.add(Duration(minutes: mins));
        _endDate = DateTime(endDt.year, endDt.month, endDt.day);
        _endTime = TimeOfDay(hour: endDt.hour, minute: endDt.minute);
      }
      _errorMessage = null;
    });
  }

  String _zoneDisplayLabel() {
    final dev = widget.deviceTimeZoneInfo;
    if (_selectedZoneId == null || _selectedZoneId == dev.zoneId) {
      return dev.diemleafZoneDescription;
    }
    return '$_selectedZoneId (synced via local wall-clock)';
  }

  Future<void> _openZonePickerDialog() async {
    RousegridKeyboardDismiss.hide(context);
    final searchCtrl = TextEditingController();
    final devZone = widget.deviceTimeZoneInfo.zoneId;
    final zonePool = <String>{
      if (devZone.isNotEmpty) devZone,
      ..._commonIanaZones,
    }.toList()..sort();
    final dialogTapped = <String>{};

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final q = searchCtrl.text.trim().toLowerCase();
            final filtered = q.isEmpty
                ? zonePool
                : zonePool
                      .where((z) => z.toLowerCase().contains(q))
                      .toList();
            final theme = Theme.of(ctx);
            final isLight = theme.brightness == Brightness.light;
            return AlertDialog(
              key: const Key('diemleaf_timezone_picker_dialog'),
              title: const Text('Select Region / Time Zone'),
              content: SizedBox(
                width: 340,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: OutlinedButton(
                        key: const Key('diemleaf_sync_device_zone_button'),
                        style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                          isLight: isLight,
                          isTapped: dialogTapped.contains(
                            'diemleaf_sync_device_zone_button',
                          ),
                        ),
                        onPressed: () {
                          setDialogState(
                            () => dialogTapped.add(
                              'diemleaf_sync_device_zone_button',
                            ),
                          );
                          setState(() => _selectedZoneId = null);
                          Navigator.of(dialogCtx).pop();
                        },
                        child: Text('Sync with Device Clock ($devZone)'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('diemleaf_zone_search_textfield'),
                      controller: searchCtrl,
                      onTapOutside:
                          RousegridKeyboardDismiss.onTextFieldTapOutside,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Search city or region',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 220,
                      child: ListView.builder(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: filtered.length,
                        itemBuilder: (itemCtx, idx) {
                          final z = filtered[idx];
                          final activeZone = _selectedZoneId ?? devZone;
                          final isCurrent = z == activeZone;
                          final states = <WidgetState>{
                            if (isCurrent) WidgetState.selected,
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
                          return InkWell(
                            key: Key('diemleaf_zone_option_$z'),
                            onTap: () {
                              setState(
                                () => _selectedZoneId = z == devZone ? null : z,
                              );
                              Navigator.of(dialogCtx).pop();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              color: bg,
                              child: Text(
                                isCurrent ? '✓ $z' : z,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: fg,
                                  fontWeight: isCurrent
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton(
                    key: const Key('diemleaf_zone_close_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: dialogTapped.contains(
                        'diemleaf_zone_close_button',
                      ),
                    ),
                    onPressed: () {
                      setDialogState(
                        () => dialogTapped.add('diemleaf_zone_close_button'),
                      );
                      Navigator.of(dialogCtx).pop();
                    },
                    child: const Text('Close'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    searchCtrl.dispose();
    if (mounted) {
      RousegridKeyboardDismiss.hide(context);
    }
  }

  void _addTagFromInput() {
    final cleaned = _newTagController.text
        .trim()
        .replaceFirst(RegExp(r'^#+'), '')
        .replaceAll(RegExp(r'\s+'), '_');
    if (cleaned.isEmpty) return;
    setState(() {
      if (!_tags.contains(cleaned)) {
        _tags.add(cleaned);
      }
      _newTagController.clear();
    });
  }

  void _toggleTag(String tag) {
    setState(() {
      if (_tags.contains(tag)) {
        _tags.remove(tag);
      } else {
        _tags.add(tag);
      }
    });
  }

  Future<void> _handleSave() async {
    final cleanTitle = _titleController.text.trim().isEmpty
        ? DailyAlarmSchedule.defaultTitle
        : _titleController.text.trim();

    final startDt = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endDt = DateTime(
      _endDate.year,
      _endDate.month,
      _endDate.day,
      _endTime.hour,
      _endTime.minute,
    );
    if (endDt.isBefore(startDt)) {
      setState(() {
        _errorMessage = 'End date & time cannot be earlier than Start date & time.';
      });
      return;
    }

    int resolvedInterval = 1;
    if (_repeatPreset == AlarmRepeatPreset.custom) {
      final parsedInt = EnglishNumberWordNormalizer.parseNumberOrWords(
        _customIntervalController.text,
      );
      if (parsedInt == null || parsedInt < 1 || parsedInt > 999) {
        setState(() {
          _errorMessage =
              'Enter a custom repeat interval between 1 and 999 (digits or English words).';
        });
        return;
      }
      resolvedInterval = parsedInt;
    }

    int resolvedOccurrences = 5;
    if (_repeatPreset != AlarmRepeatPreset.none &&
        _endMode == AlarmRepeatEndMode.afterOccurrences) {
      final parsedOcc = EnglishNumberWordNormalizer.parseNumberOrWords(
        _endOccurrencesController.text,
      );
      if (parsedOcc == null ||
          parsedOcc < 1 ||
          parsedOcc > DailyAlarmSchedule.maxUserOccurrenceCount) {
        setState(() {
          _errorMessage =
              'Occurrences must be between 1 and ${DailyAlarmSchedule.maxUserOccurrenceCount} (digits or English words).';
        });
        return;
      }
      resolvedOccurrences = parsedOcc;
    }

    if (widget.presetController.hasUnsavedChanges) {
      final presetOk = await widget.presetController.savePresetMessage();
      if (!presetOk) {
        if (mounted) {
          setState(() {
            _errorMessage =
                'Please resolve the Preset Spoken Reminder Message validation error above before saving.';
          });
        }
        return;
      }
    }
    if (!mounted) return;

    final updated = DailyAlarmSchedule(
      hour: _startTime.hour,
      minute: _startTime.minute,
      isEnabled: _alertChoice.armsAlarm,
      title: cleanTitle,
      isPinned: _isPinned,
      startDateIso: DailyAlarmSchedule.formatIsoDate(_startDate),
      endDateIso: DailyAlarmSchedule.formatIsoDate(_endDate),
      endHour: _endTime.hour,
      endMinute: _endTime.minute,
      zoneId: _selectedZoneId,
      repeatPreset: _repeatPreset,
      customInterval: resolvedInterval,
      customUnit: _customUnit,
      customWeekDays: (_customWeekDays.toList()..sort()),
      monthlySubMode: _monthlySubMode,
      customMonthDays: (_customMonthDays.toList()..sort()),
      customYearMonths: (_customYearMonths.toList()..sort()),
      yearlyUseOrdinal: _yearlyUseOrdinal,
      ordinalPosition: _ordinalPosition,
      relativeDayUnit: _relativeDayUnit,
      endMode: _endMode,
      endUntilDateIso: _endMode == AlarmRepeatEndMode.onDate
          ? DailyAlarmSchedule.formatIsoDate(_endUntilDate)
          : null,
      endOccurrences: resolvedOccurrences,
      tags: List<String>.unmodifiable(_tags),
    );

    RousegridKeyboardDismiss.hide(context);
    Navigator.of(context).pop(
      CalendarEventAlarmEditResult(
        deleted: false,
        schedule: updated,
        alertChoice: _alertChoice,
        recognizedDurationMinutes: _recognizedDurationMinutes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final colorScheme = theme.colorScheme;
    final ctrl = widget.presetController;
    _syncEntryControllers();
    final combinedTagPool = <String>{
      ..._tags,
      ...widget.allKnownTags,
      ...ctrl.allKnownAlarmAndPresetTags,
    }.toList();

    final parsedInterval =
        EnglishNumberWordNormalizer.parseNumberOrWords(
          _customIntervalController.text,
        ) ??
        1;
    final parsedOccurrences = EnglishNumberWordNormalizer.parseNumberOrWords(
      _endOccurrencesController.text,
    );

    return GestureDetector(
      key: const Key('edit_alarm_keyboard_dismiss_detector'),
      behavior: HitTestBehavior.translucent,
      onTap: () => RousegridKeyboardDismiss.hide(context),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          key: const Key('edit_calendar_event_scroll_view'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: "Edit Alarm" + Close button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Edit Alarm',
                      key: const Key('edit_calendar_event_header_text'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    key: const Key('close_edit_calendar_event_button'),
                    tooltip: 'Close editor',
                    style: RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                      isLight: isLight,
                      isTapped: _isSheetButtonTapped(
                        'close_edit_calendar_event_button',
                      ),
                    ),
                    onPressed: () {
                      _markSheetButtonTapped(
                        'close_edit_calendar_event_button',
                      );
                      RousegridKeyboardDismiss.hide(context);
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 'Pinned' button above "Edit event title" row -> turns into yellow star when pinned
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: OutlinedButton(
                  key: const Key('calendar_event_pinned_button'),
                  style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                    isLight: isLight,
                    isTapped:
                        _isPinned ||
                        _isSheetButtonTapped('calendar_event_pinned_button'),
                  ),
                  onPressed: () {
                    RousegridKeyboardDismiss.hide(context);
                    setState(() {
                      _tappedSheetButtons.add('calendar_event_pinned_button');
                      _isPinned = !_isPinned;
                    });
                  },
                  child: _isPinned
                      ? Semantics(
                          label: 'Pinned (yellow star)',
                          child: const Icon(
                            Icons.star,
                            key: Key('calendar_event_pinned_star_icon'),
                            color: _diemleafYellowStarColor,
                            size: 28,
                          ),
                        )
                      : const Text('Pinned'),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 1. Edit event title
            TextField(
              key: const Key('calendar_event_title_textfield'),
              controller: _titleController,
              onTapOutside: RousegridKeyboardDismiss.onTextFieldTapOutside,
              onChanged: (_) {
                if (_errorMessage != null) {
                  setState(() => _errorMessage = null);
                }
              },
              decoration: const InputDecoration(
                labelText: 'Edit event title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // 2a. Start Date & 2b. Start Time
            Text(
              'Start',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('calendar_event_start_date_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: _isSheetButtonTapped(
                          'calendar_event_start_date_button',
                        ),
                      ),
                      onPressed: () async {
                        _markSheetButtonTapped(
                          'calendar_event_start_date_button',
                        );
                        RousegridKeyboardDismiss.hide(context);
                        final picked = await showDiemleafDatePickerDialog(
                          context: context,
                          initialDate: _startDate,
                        );
                        if (mounted) {
                          RousegridKeyboardDismiss.hide();
                        }
                        if (picked != null && mounted) {
                          setState(() {
                            _startDate = picked;
                            _recalculateEndFromStart();
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_month_outlined, size: 18),
                      label: Text(
                        DailyAlarmSchedule.formatMediumDate(_startDate),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('calendar_event_start_time_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: _isSheetButtonTapped(
                          'calendar_event_start_time_button',
                        ),
                      ),
                      onPressed: () async {
                        _markSheetButtonTapped(
                          'calendar_event_start_time_button',
                        );
                        RousegridKeyboardDismiss.hide(context);
                        final picked = await showDiemleafSetTimeDialog(
                          context: context,
                          initialTime: _startTime,
                        );
                        if (mounted) {
                          RousegridKeyboardDismiss.hide();
                        }
                        if (picked != null && mounted) {
                          setState(() {
                            _startTime = picked;
                            _recalculateEndFromStart();
                          });
                        }
                      },
                      icon: const Icon(Icons.access_time_outlined, size: 18),
                      label: Text(
                        _formatTimeLabel(_startTime),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 3. Duration: empty textbox accepting plain English words only -> auto-updates End Date/Time
            TextField(
              key: const Key('calendar_event_duration_textfield'),
              controller: _durationController,
              onTapOutside: RousegridKeyboardDismiss.onTextFieldTapOutside,
              onChanged: _onDurationChanged,
              decoration: InputDecoration(
                labelText: 'Duration (plain English words)',
                hintText: 'e.g. one hour, forty five minutes',
                helperText: _recognizedDurationMinutes != null
                    ? 'Auto-updated end date/time (+$_recognizedDurationMinutes minutes)'
                    : 'Type duration in English words to auto-calculate end date & time',
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // 4a. End Date & 4b. End Time
            Text(
              'End',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('calendar_event_end_date_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: _isSheetButtonTapped(
                          'calendar_event_end_date_button',
                        ),
                      ),
                      onPressed: () async {
                        _markSheetButtonTapped(
                          'calendar_event_end_date_button',
                        );
                        RousegridKeyboardDismiss.hide(context);
                        final picked = await showDiemleafDatePickerDialog(
                          context: context,
                          initialDate: _endDate,
                        );
                        if (picked != null && mounted) {
                          setState(() {
                            _endDate = picked;
                            _errorMessage = null;
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_month_outlined, size: 18),
                      label: Text(
                        DailyAlarmSchedule.formatMediumDate(_endDate),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('calendar_event_end_time_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: _isSheetButtonTapped(
                          'calendar_event_end_time_button',
                        ),
                      ),
                      onPressed: () async {
                        _markSheetButtonTapped(
                          'calendar_event_end_time_button',
                        );
                        RousegridKeyboardDismiss.hide(context);
                        final picked = await showDiemleafSetTimeDialog(
                          context: context,
                          initialTime: _endTime,
                        );
                        if (picked != null && mounted) {
                          setState(() {
                            _endTime = picked;
                            _errorMessage = null;
                          });
                        }
                      },
                      icon: const Icon(Icons.access_time_outlined, size: 18),
                      label: Text(
                        _formatTimeLabel(_endTime),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 5. Region / Time Zone
            Text(
              'Region / Time Zone',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: OutlinedButton(
                key: const Key('calendar_event_timezone_button'),
                style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                  isLight: isLight,
                  isTapped: _isSheetButtonTapped(
                    'calendar_event_timezone_button',
                  ),
                ),
                onPressed: () {
                  _markSheetButtonTapped('calendar_event_timezone_button');
                  _openZonePickerDialog();
                },
                child: Row(
                  children: [
                    const Icon(Icons.public, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_zoneDisplayLabel())),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 6. Repeat
            Text(
              'Repeat',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            _DiemleafDropdownButton<AlarmRepeatPreset>(
              buttonKey: const Key('calendar_event_repeat_dropdown'),
              selectedLabel: _repeatPreset.label,
              options: AlarmRepeatPreset.values,
              optionLabel: (p) => p.label,
              onSelect: (picked) => setState(() => _repeatPreset = picked),
            ),

            if (_repeatPreset != AlarmRepeatPreset.none) ...[
              const SizedBox(height: 12),
              Card(
                key: const Key('calendar_event_repeat_config_card'),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colorScheme.outline, width: 1.0),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_repeatPreset == AlarmRepeatPreset.custom) ...[
                        Text(
                          'Repeats every',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            SizedBox(
                              width: 110,
                              child: TextField(
                                key: const Key(
                                  'calendar_event_custom_interval_textfield',
                                ),
                                controller: _customIntervalController,
                                onTapOutside:
                                    RousegridKeyboardDismiss.onTextFieldTapOutside,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  hintText: '1 or two',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _DiemleafDropdownButton<AlarmCustomUnit>(
                                buttonKey: const Key(
                                  'calendar_event_custom_unit_dropdown',
                                ),
                                selectedLabel: parsedInterval == 1
                                    ? _customUnit.singular
                                    : _customUnit.plural,
                                options: AlarmCustomUnit.values,
                                optionLabel: (u) => parsedInterval == 1
                                    ? u.singular
                                    : u.plural,
                                onSelect: (u) =>
                                    setState(() => _customUnit = u),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Weekly sub-feature: S M T W T F S spaced rounded-corner cubes
                        if (_customUnit == AlarmCustomUnit.week)
                          Row(
                            children: [
                              for (int i = 0; i < _weekRowDays.length; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: Builder(
                                    builder: (context) {
                                      final entry = _weekRowDays[i];
                                      final selected = _customWeekDays.contains(
                                        entry.key,
                                      );
                                      return _MonochromeSelectableCube(
                                        cubeKey: Key(
                                          'calendar_event_weekday_cube_${entry.key}',
                                        ),
                                        label: entry.value,
                                        selected: selected,
                                        isLight: isLight,
                                        height: 44,
                                        onTap: () {
                                          setState(() {
                                            if (selected &&
                                                _customWeekDays.length > 1) {
                                              _customWeekDays.remove(entry.key);
                                            } else {
                                              _customWeekDays.add(entry.key);
                                            }
                                          });
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),

                        // Monthly sub-feature: Calendar dates (1..31) or Relative weekday
                        if (_customUnit == AlarmCustomUnit.month) ...[
                          Row(
                            children: [
                              Expanded(
                                child: _MonochromeSelectableButton(
                                  buttonKey: const Key(
                                    'calendar_event_monthly_dates_chip',
                                  ),
                                  label: 'Calendar dates',
                                  selected:
                                      _monthlySubMode ==
                                      AlarmMonthlySubMode.eachDayNumbers,
                                  isLight: isLight,
                                  onTap: () => setState(() {
                                    _monthlySubMode =
                                        AlarmMonthlySubMode.eachDayNumbers;
                                  }),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _MonochromeSelectableButton(
                                  buttonKey: const Key(
                                    'calendar_event_monthly_ordinal_chip',
                                  ),
                                  label: 'Relative weekday',
                                  selected:
                                      _monthlySubMode ==
                                      AlarmMonthlySubMode.onTheOrdinal,
                                  isLight: isLight,
                                  onTap: () => setState(() {
                                    _monthlySubMode =
                                        AlarmMonthlySubMode.onTheOrdinal;
                                  }),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (_monthlySubMode ==
                              AlarmMonthlySubMode.eachDayNumbers)
                            Column(
                              children: [
                                for (int r = 0; r < 5; r++)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        for (int c = 0; c < 7; c++) ...[
                                          if (c > 0) const SizedBox(width: 4),
                                          Expanded(
                                            child: Builder(
                                              builder: (context) {
                                                final d = r * 7 + c + 1;
                                                if (d > 31) {
                                                  return const SizedBox(
                                                    height: 38,
                                                  );
                                                }
                                                final sel = _customMonthDays
                                                    .contains(d);
                                                return _MonochromeSelectableCube(
                                                  cubeKey: Key(
                                                    'calendar_event_monthday_$d',
                                                  ),
                                                  label: '$d',
                                                  selected: sel,
                                                  isLight: isLight,
                                                  height: 38,
                                                  onTap: () {
                                                    setState(() {
                                                      if (sel &&
                                                          _customMonthDays
                                                                  .length >
                                                              1) {
                                                        _customMonthDays.remove(
                                                          d,
                                                        );
                                                      } else {
                                                        _customMonthDays.add(d);
                                                      }
                                                    });
                                                  },
                                                );
                                              },
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            )
                          else
                            _buildOrdinalPatternRow(),
                        ],

                        // Yearly sub-feature: Active months Jan..Dec + optional relative weekday
                        if (_customUnit == AlarmCustomUnit.year) ...[
                          Text(
                            'Active months',
                            style: theme.textTheme.labelMedium,
                          ),
                          const SizedBox(height: 6),
                          for (int r = 0; r < 4; r++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  for (int c = 0; c < 3; c++) ...[
                                    if (c > 0) const SizedBox(width: 6),
                                    Expanded(
                                      child: Builder(
                                        builder: (context) {
                                          final mEntry =
                                              _monthLabels[r * 3 + c];
                                          final sel = _customYearMonths
                                              .contains(mEntry.key);
                                          return _MonochromeSelectableCube(
                                            cubeKey: Key(
                                              'calendar_event_yearmonth_${mEntry.key}',
                                            ),
                                            label: sel
                                                ? '✓ ${mEntry.value}'
                                                : mEntry.value,
                                            selected: sel,
                                            isLight: isLight,
                                            height: 42,
                                            onTap: () {
                                              setState(() {
                                                if (sel &&
                                                    _customYearMonths.length >
                                                        1) {
                                                  _customYearMonths.remove(
                                                    mEntry.key,
                                                  );
                                                } else {
                                                  _customYearMonths.add(
                                                    mEntry.key,
                                                  );
                                                }
                                              });
                                            },
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Use relative weekday pattern'),
                            value: _yearlyUseOrdinal,
                            onChanged: (v) =>
                                setState(() => _yearlyUseOrdinal = v),
                          ),
                          if (_yearlyUseOrdinal) _buildOrdinalPatternRow(),
                        ],
                        const Divider(height: 22),
                      ],

                      // Ends: Never | On <date> | After <Z> occurrences
                      Text(
                        'Ends',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        key: const Key('calendar_event_ends_never_row'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(
                          () => _endMode = AlarmRepeatEndMode.never,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Semantics(
                            inMutuallyExclusiveGroup: true,
                            selected: _endMode == AlarmRepeatEndMode.never,
                            child: Row(
                              children: [
                                Icon(
                                  _endMode == AlarmRepeatEndMode.never
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_unchecked,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Text('Never'),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(
                              () => _endMode = AlarmRepeatEndMode.onDate,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Semantics(
                                inMutuallyExclusiveGroup: true,
                                selected: _endMode == AlarmRepeatEndMode.onDate,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _endMode == AlarmRepeatEndMode.onDate
                                          ? Icons.radio_button_checked
                                          : Icons.radio_button_unchecked,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    const Text('On'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: OutlinedButton.icon(
                              key: const Key(
                                'calendar_event_ends_on_date_button',
                              ),
                              style:
                                  RousegridMonochromeTheme.tappedAwareButtonStyle(
                                    isLight: isLight,
                                    isTapped: _isSheetButtonTapped(
                                      'calendar_event_ends_on_date_button',
                                    ),
                                  ),
                              onPressed: () async {
                                _markSheetButtonTapped(
                                  'calendar_event_ends_on_date_button',
                                );
                                setState(
                                  () => _endMode = AlarmRepeatEndMode.onDate,
                                );
                                final picked =
                                    await showDiemleafDatePickerDialog(
                                      context: context,
                                      initialDate: _endUntilDate,
                                    );
                                if (picked != null && mounted) {
                                  setState(() => _endUntilDate = picked);
                                }
                              },
                              icon: const Icon(
                                Icons.calendar_month_outlined,
                                size: 18,
                              ),
                              label: Text(
                                DailyAlarmSchedule.formatMediumDate(
                                  _endUntilDate,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(
                              () => _endMode =
                                  AlarmRepeatEndMode.afterOccurrences,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Semantics(
                                inMutuallyExclusiveGroup: true,
                                selected:
                                    _endMode ==
                                    AlarmRepeatEndMode.afterOccurrences,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _endMode ==
                                              AlarmRepeatEndMode
                                                  .afterOccurrences
                                          ? Icons.radio_button_checked
                                          : Icons.radio_button_unchecked,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    const Text('After'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              key: const Key(
                                'calendar_event_occurrences_textfield',
                              ),
                              controller: _endOccurrencesController,
                              onTapOutside:
                                  RousegridKeyboardDismiss.onTextFieldTapOutside,
                              onTap: () => setState(
                                () => _endMode =
                                    AlarmRepeatEndMode.afterOccurrences,
                              ),
                              onChanged: (_) => setState(() {
                                _endMode = AlarmRepeatEndMode.afterOccurrences;
                              }),
                              decoration: const InputDecoration(
                                hintText: '5 or five',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const Text('occurrences'),
                        ],
                      ),
                      if (_endMode == AlarmRepeatEndMode.afterOccurrences) ...[
                        const SizedBox(height: 4),
                        Text(
                          parsedOccurrences == null
                              ? 'Enter a number or English word (1–${DailyAlarmSchedule.maxUserOccurrenceCount}, e.g. 5 or five)'
                              : (parsedOccurrences < 1 ||
                                        parsedOccurrences >
                                            DailyAlarmSchedule
                                                .maxUserOccurrenceCount
                                    ? 'Limit: must be between 1 and ${DailyAlarmSchedule.maxUserOccurrenceCount} occurrences'
                                    : 'Stops strictly after $parsedOccurrences ${parsedOccurrences == 1 ? 'occurrence' : 'occurrences'}'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color:
                                (parsedOccurrences != null &&
                                    parsedOccurrences >= 1 &&
                                    parsedOccurrences <=
                                        DailyAlarmSchedule
                                            .maxUserOccurrenceCount)
                                ? colorScheme.onSurface
                                : colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),

            // 7. Alerts (Diemleaf 4-button high-contrast selector)
            Text(
              'Alerts',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (final choice in DiemleafAlarmAlertChoice.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _MonochromeSelectableButton(
                  buttonKey: Key(
                    'calendar_event_alert_${choice.storageKey.toLowerCase()}',
                  ),
                  label: choice.label,
                  selected: _alertChoice == choice,
                  isLight: isLight,
                  alignStart: true,
                  onTap: () => setState(() => _alertChoice = choice),
                ),
              ),
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 12),

            // 8. Integrated Preset Spoken Reminder Message Section
            _buildIntegratedPresetRemindersSection(
              theme: theme,
              colorScheme: colorScheme,
              ctrl: ctrl,
            ),

            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 12),

            // 9. Tags System
            Text(
              'Tags',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('calendar_event_new_tag_textfield'),
                    controller: _newTagController,
                    onTapOutside:
                        RousegridKeyboardDismiss.onTextFieldTapOutside,
                    onSubmitted: (_) => _addTagFromInput(),
                    decoration: const InputDecoration(
                      labelText: 'Add tag (e.g. morning, water)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton(
                    key: const Key('calendar_event_add_tag_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: _isSheetButtonTapped(
                        'calendar_event_add_tag_button',
                      ),
                    ),
                    onPressed: () {
                      _markSheetButtonTapped('calendar_event_add_tag_button');
                      _addTagFromInput();
                    },
                    child: const Text('Add'),
                  ),
                ),
              ],
            ),
            if (combinedTagPool.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final tag in combinedTagPool)
                    Builder(
                      builder: (context) {
                        final isSelected = _tags.contains(tag);
                        return _MonochromeSelectableButton(
                          buttonKey: Key('calendar_event_tag_chip_$tag'),
                          label: isSelected ? '✓ #$tag' : '#$tag',
                          selected: isSelected,
                          isLight: isLight,
                          showLeadingCheck: false,
                          compact: true,
                          onTap: () => _toggleTag(tag),
                        );
                      },
                    ),
                ],
              ),
            ],

            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                key: const Key('calendar_event_error_text'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],

            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 12),

            // 9. Two-step fail-safe Delete button ("Delete" -> pop-up "Confirm Deletion") + Save button
            Row(
              children: [
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final isDeleteTapped = _isSheetButtonTapped(
                        'calendar_event_delete_button',
                      );
                      final deleteStates = <WidgetState>{
                        if (isDeleteTapped) WidgetState.selected,
                      };
                      final deleteBg =
                          RousegridMonochromeTheme.resolveDynamicButtonContainer(
                            isLight: isLight,
                            states: deleteStates,
                          );
                      final deleteFg =
                          RousegridMonochromeTheme.resolveDynamicButtonForeground(
                            isLight: isLight,
                            states: deleteStates,
                          );
                      final deleteSide =
                          RousegridMonochromeTheme.resolveDynamicButtonSide(
                            isLight: isLight,
                            states: deleteStates,
                          );
                      return PopupMenuButton<String>(
                        key: const Key('calendar_event_delete_button'),
                        onOpened: () => _markSheetButtonTapped(
                          'calendar_event_delete_button',
                        ),
                        onSelected: (val) {
                          _markSheetButtonTapped(
                            'calendar_event_delete_button',
                          );
                          if (val == 'confirm_delete') {
                            RousegridKeyboardDismiss.hide(context);
                            Navigator.of(context).pop(
                              const CalendarEventAlarmEditResult(deleted: true),
                            );
                          }
                        },
                        itemBuilder: (ctx) => <PopupMenuEntry<String>>[
                          PopupMenuItem<String>(
                            key: const Key(
                              'calendar_event_confirm_delete_item',
                            ),
                            value: 'confirm_delete',
                            child: Text(
                              'Confirm Deletion',
                              style: TextStyle(
                                color: colorScheme.error,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 50),
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: deleteBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.fromBorderSide(deleteSide),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: deleteFg,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Delete',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: deleteFg,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 50),
                    child: OutlinedButton(
                      key: const Key('calendar_event_save_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: _isSheetButtonTapped(
                          'calendar_event_save_button',
                        ),
                        minimumSize: const Size(48, 50),
                      ),
                      onPressed: () {
                        _markSheetButtonTapped('calendar_event_save_button');
                        _handleSave();
                      },
                      child: const Text('Save'),
                    ),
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

  Widget _buildOrdinalPatternRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pattern position & day type',
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _DiemleafDropdownButton<AlarmOrdinalPosition>(
                buttonKey: const Key('calendar_event_ordinal_pos_dropdown'),
                selectedLabel: _ordinalPosition.label,
                options: AlarmOrdinalPosition.values,
                optionLabel: (o) => o.label,
                onSelect: (o) => setState(() => _ordinalPosition = o),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _DiemleafDropdownButton<AlarmRelativeDayUnit>(
                buttonKey: const Key('calendar_event_relative_day_dropdown'),
                selectedLabel: _relativeDayUnit.label,
                options: AlarmRelativeDayUnit.values,
                optionLabel: (u) => u.label,
                onSelect: (u) => setState(() => _relativeDayUnit = u),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildIntegratedPresetRemindersSection({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required PresetMessageController ctrl,
  }) {
    final entries = ctrl.draftEntries;
    final visibleIndices = ctrl.filteredDraftEntryIndices;
    final hasActiveSearch = ctrl.presetSearchQuery.trim().isNotEmpty;
    final activeIdx = ctrl.activePresetIndex;
    final showActiveTextbox = visibleIndices.contains(activeIdx);
    final visibleArchivedIndices = <int>[
      for (final idx in visibleIndices)
        if (idx != activeIdx) idx,
    ];
    final totalArchivedCount = ctrl.archivedPresetIndices.length;
    final isArchivedOpen =
        _archivedPresetsExpanded ||
        (hasActiveSearch && visibleArchivedIndices.isNotEmpty);

    final isLight = theme.brightness == Brightness.light;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Preset Spoken Reminder Message',
            key: const Key('edit_alarm_preset_section_header'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Quick Multilingual Preset Chips (English & Mandarin)
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            MonochromeTrackableActionChip(
              chipKey: const Key('preset_chip_english'),
              tooltip: 'Load English morning coffee reminder example',
              avatarIcon: Icons.record_voice_over,
              label: 'English Coffee Reminder',
              isTapped: _isSheetButtonTapped('preset_chip_english'),
              onPressed: () {
                _markSheetButtonTapped(
                  'preset_chip_english',
                  exclusiveGroup: 'quick_preset_chips',
                );
                ctrl.applyExamplePreset(
                  PresetMessageModel.defaultEnglishCoffeeMessage,
                );
              },
            ),
            MonochromeTrackableActionChip(
              chipKey: const Key('preset_chip_mandarin'),
              tooltip: 'Load Mandarin Chinese morning coffee reminder example',
              avatarIcon: Icons.translate,
              label: '中文早起提醒 (Mandarin)',
              isTapped: _isSheetButtonTapped('preset_chip_mandarin'),
              onPressed: () {
                _markSheetButtonTapped(
                  'preset_chip_mandarin',
                  exclusiveGroup: 'quick_preset_chips',
                );
                ctrl.applyExamplePreset(
                  PresetMessageModel.defaultMandarinCoffeeMessage,
                );
              },
            ),
            MonochromeTrackableActionChip(
              chipKey: const Key('preset_chip_clear'),
              tooltip: 'Clear reminder textbox',
              avatarIcon: Icons.clear,
              label: 'Clear Text',
              isTapped: _isSheetButtonTapped('preset_chip_clear'),
              onPressed: () {
                _markSheetButtonTapped(
                  'preset_chip_clear',
                  exclusiveGroup: 'quick_preset_chips',
                );
                ctrl.updateDraftMessage('');
              },
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Search Preset Messages (Boolean & Operators) strictly above active Preset Spoken Reminder Message textbox
        TextField(
          key: const Key('preset_messages_search_textfield'),
          controller: _presetSearchController,
          onTapOutside: RousegridKeyboardDismiss.onTextFieldTapOutside,
          onChanged: ctrl.setPresetSearchQuery,
          decoration: InputDecoration(
            labelText: 'Search Preset Messages (Boolean & Operators)',
            hintText:
                'e.g., (coffee OR 咖啡) AND NOT tea, "drink water", water AROUND(4) first, lang:zh',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (ctrl.presetSearchQuery.isNotEmpty)
                  IconButton(
                    key: const Key('clear_preset_search_button'),
                    tooltip: 'Clear preset message search',
                    style: RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                      isLight: isLight,
                      isTapped: _isSheetButtonTapped(
                        'clear_preset_search_button',
                      ),
                    ),
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _markSheetButtonTapped('clear_preset_search_button');
                      _presetSearchController.clear();
                      ctrl.setPresetSearchQuery('');
                    },
                  ),
                IconButton(
                  key: const Key('toggle_preset_search_operators_button'),
                  tooltip: 'Toggle search operator quick-insert chips',
                  style: RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                    isLight: isLight,
                    isTapped:
                        _showPresetSearchOperators ||
                        _isSheetButtonTapped(
                          'toggle_preset_search_operators_button',
                        ),
                  ),
                  icon: Icon(
                    _showPresetSearchOperators ? Icons.expand_less : Icons.tune,
                  ),
                  onPressed: () {
                    setState(() {
                      _tappedSheetButtons.add(
                        'toggle_preset_search_operators_button',
                      );
                      _showPresetSearchOperators = !_showPresetSearchOperators;
                    });
                  },
                ),
              ],
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        if (_showPresetSearchOperators) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in _presetOperatorChips)
                MonochromeTrackableActionChip(
                  chipKey: Key('preset_search_operator_chip_${chip.key}'),
                  label: chip.key,
                  isTapped: _isSheetButtonTapped(
                    'preset_search_operator_chip_${chip.key}',
                  ),
                  onPressed: () {
                    _markSheetButtonTapped(
                      'preset_search_operator_chip_${chip.key}',
                      exclusiveGroup: 'preset_operator_chips',
                    );
                    _insertPresetSearchOperator(chip.value);
                  },
                ),
            ],
          ),
        ],
        if (hasActiveSearch) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              'Showing ${visibleIndices.length} of ${entries.length} '
              'preset ${entries.length == 1 ? 'message' : 'messages'}',
              key: const Key('preset_search_results_count_text'),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),

        if (visibleIndices.isEmpty)
          Card(
            key: const Key('preset_search_empty_state_card'),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colorScheme.outline),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No preset messages match "${ctrl.presetSearchQuery.trim()}".',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('clear_preset_search_empty_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: _isSheetButtonTapped(
                          'clear_preset_search_empty_button',
                        ),
                      ),
                      onPressed: () {
                        _markSheetButtonTapped(
                          'clear_preset_search_empty_button',
                        );
                        _presetSearchController.clear();
                        ctrl.setPresetSearchQuery('');
                      },
                      icon: const Icon(Icons.clear, size: 18),
                      label: const Text('Clear Search Filter'),
                    ),
                  ),
                ],
              ),
            ),
          ),

        if (showActiveTextbox)
          _buildPresetEntryEditor(
            theme: theme,
            colorScheme: colorScheme,
            ctrl: ctrl,
            entryIndex: activeIdx,
            isPrimaryActiveSlot: true,
            archivedDisplayPosition: null,
          ),

        _buildArchivedPresetRemindersAccordionButton(
          theme: theme,
          colorScheme: colorScheme,
          archivedCount: hasActiveSearch
              ? visibleArchivedIndices.length
              : totalArchivedCount,
          expanded: isArchivedOpen,
          onTap: () {
            if (isArchivedOpen) {
              RousegridKeyboardDismiss.hide(context);
            }
            setState(() {
              _archivedPresetsExpanded = !_archivedPresetsExpanded;
            });
          },
        ),
        if (isArchivedOpen) ...[
          const SizedBox(height: 10),
          Card(
            key: const Key('archived_preset_reminders_panel'),
            elevation: 0,
            color: colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colorScheme.outline, width: 1.0),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: visibleArchivedIndices.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'No archived preset reminders yet. '
                        'Tap Add above to save additional '
                        'preset reminders here.',
                        key: const Key('archived_preset_reminders_empty_text'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          int pos = 0;
                          pos < visibleArchivedIndices.length;
                          pos++
                        )
                          _buildPresetEntryEditor(
                            theme: theme,
                            colorScheme: colorScheme,
                            ctrl: ctrl,
                            entryIndex: visibleArchivedIndices[pos],
                            isPrimaryActiveSlot: false,
                            archivedDisplayPosition: pos + 1,
                          ),
                      ],
                    ),
            ),
          ),
        ],
        const SizedBox(height: 14),

        // Associated Preset Action Buttons (Save Preset Message, Preview Voice, Stop Preview)
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: FilledButton.icon(
                key: const Key('save_preset_button'),
                style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                  isLight: isLight,
                  isTapped: _isSheetButtonTapped('save_preset_button'),
                  minimumSize: const Size(48, 52),
                ),
                onPressed: ctrl.isBusy
                    ? null
                    : () async {
                        _markSheetButtonTapped('save_preset_button');
                        RousegridKeyboardDismiss.hide(context);
                        final ok = await ctrl.savePresetMessage();
                        if (ok && mounted && _archivedPresetsExpanded) {
                          setState(() {
                            _archivedPresetsExpanded = false;
                          });
                        }
                      },
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Save Preset Message'),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: FilledButton.tonalIcon(
                key: const Key('preview_voice_button'),
                style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                  isLight: isLight,
                  isTapped:
                      ctrl.isPlayingPreview ||
                      _isSheetButtonTapped('preview_voice_button'),
                  minimumSize: const Size(48, 52),
                ),
                onPressed: ctrl.isBusy
                    ? null
                    : () {
                        _markSheetButtonTapped('preview_voice_button');
                        RousegridKeyboardDismiss.hide(context);
                        ctrl.previewVoiceOnSpeaker();
                      },
                icon: const Icon(Icons.volume_up),
                label: const Text('Preview Voice'),
              ),
            ),
            if (ctrl.isPlayingPreview)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: OutlinedButton.icon(
                  key: const Key('stop_preview_button'),
                  style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                    isLight: isLight,
                    isTapped: _isSheetButtonTapped('stop_preview_button'),
                    minimumSize: const Size(48, 52),
                  ),
                  onPressed: () {
                    _markSheetButtonTapped('stop_preview_button');
                    ctrl.stopVoicePreview();
                  },
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('Stop Preview'),
                ),
              ),
          ],
        ),
        if (ctrl.statusBanner != null) ...[
          const SizedBox(height: 12),
          Container(
            key: const Key('edit_alarm_preset_status_banner'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: ctrl.statusIsWarning
                    ? colorScheme.error
                    : colorScheme.outline,
                width: 1.5,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  ctrl.statusIsWarning
                      ? Icons.wifi_off
                      : Icons.verified_outlined,
                  size: 18,
                  color: ctrl.statusIsWarning
                      ? colorScheme.error
                      : colorScheme.onSurface,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ctrl.statusBanner!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: ctrl.statusIsWarning
                          ? colorScheme.error
                          : colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPresetEntryEditor({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required PresetMessageController ctrl,
    required int entryIndex,
    required bool isPrimaryActiveSlot,
    required int? archivedDisplayPosition,
  }) {
    final entry = ctrl.draftEntries[entryIndex];
    final entryDetected = LanguageDetector.detect(entry.text);
    final entryRuneCount = entry.text.runes.length;
    final entryController = _entryControllers[entry.id]!;
    final entryFocusNode = _entryFocusNodes[entry.id]!;
    final isSavedActive = ctrl.isEntrySavedAndActive(entryIndex);
    final isLight = theme.brightness == Brightness.light;
    final activeBtnStates = <WidgetState>{
      if (isSavedActive) WidgetState.selected,
    };
    final activeBg = RousegridMonochromeTheme.resolveDynamicButtonContainer(
      isLight: isLight,
      states: activeBtnStates,
    );
    final activeFg = RousegridMonochromeTheme.resolveDynamicButtonForeground(
      isLight: isLight,
      states: activeBtnStates,
    );
    final activeSide = RousegridMonochromeTheme.resolveDynamicButtonSide(
      isLight: isLight,
      states: activeBtnStates,
    );

    return Padding(
      key: Key('preset_message_entry_block_${entry.id}'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: isPrimaryActiveSlot
                ? const Key('preset_message_textfield')
                : Key('preset_message_textfield_$entryIndex'),
            controller: entryController,
            focusNode: entryFocusNode,
            textDirection: entryDetected.isRtl
                ? TextDirection.rtl
                : TextDirection.ltr,
            minLines: 3,
            maxLines: 6,
            onTapOutside: RousegridKeyboardDismiss.onTextFieldTapOutside,
            onTap: () => ctrl.setActiveEntryIndex(entryIndex),
            onChanged: (val) {
              ctrl.updateDraftMessageAt(entryIndex, val);
              if (_errorMessage != null) {
                setState(() => _errorMessage = null);
              }
            },
            decoration: InputDecoration(
              labelText: isPrimaryActiveSlot
                  ? 'Preset Spoken Reminder Message'
                  : 'Archived Preset Reminder #${archivedDisplayPosition ?? entryIndex}',
              hintText:
                  'e.g., Do not drink coffee first thing — drink water first. / 刚睡醒请先不要喝咖啡。',
              alignLabelWithHint: true,
              border: const OutlineInputBorder(),
              helperText:
                  '$entryRuneCount / ${PresetMessageModel.maxCharacters} characters · '
                  '${ctrl.draftEntries.length} / ${PresetMessageModel.maxPresetMessages} presets',
              errorText: ctrl.validationErrorForEntry(entry.id),
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              Semantics(
                button: true,
                selected: isSavedActive,
                label: isSavedActive
                    ? 'Set Active (currently active preset)'
                    : 'Set Active',
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: Key('set_active_preset_button_$entryIndex'),
                    style: ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll<Color>(activeBg),
                      foregroundColor: WidgetStatePropertyAll<Color>(activeFg),
                      iconColor: WidgetStatePropertyAll<Color>(activeFg),
                      side: WidgetStatePropertyAll<BorderSide>(activeSide),
                    ),
                    onPressed: ctrl.isBusy
                        ? null
                        : () async {
                            RousegridKeyboardDismiss.hide(context);
                            final ok = await ctrl.setActivePresetAt(entryIndex);
                            if (ok &&
                                mounted &&
                                !isPrimaryActiveSlot &&
                                _archivedPresetsExpanded) {
                              setState(() {
                                _archivedPresetsExpanded = false;
                              });
                            }
                          },
                    icon: Icon(
                      isSavedActive
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 18,
                    ),
                    label: const Text('Set Active'),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: OutlinedButton.icon(
                  key: Key('add_preset_message_button_$entryIndex'),
                  style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                    isLight: isLight,
                    isTapped: _isSheetButtonTapped(
                      'add_preset_message_button_$entryIndex',
                    ),
                  ),
                  onPressed: ctrl.isAtMaxPresetMessages
                      ? null
                      : () {
                          _markSheetButtonTapped(
                            'add_preset_message_button_$entryIndex',
                          );
                          final newId = ctrl.addPresetMessageAfter(entryIndex);
                          if (newId == null) return;
                          if (!_archivedPresetsExpanded) {
                            setState(() {
                              _archivedPresetsExpanded = true;
                            });
                          }
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) {
                              _entryFocusNodes[newId]?.requestFocus();
                            }
                          });
                        },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ),
              if (!isPrimaryActiveSlot && ctrl.draftEntries.length > 1)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: Key('delete_preset_message_button_$entryIndex'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: _isSheetButtonTapped(
                        'delete_preset_message_button_$entryIndex',
                      ),
                    ),
                    onPressed: () {
                      _markSheetButtonTapped(
                        'delete_preset_message_button_$entryIndex',
                      );
                      ctrl.deletePresetMessageAt(entryIndex);
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Delete'),
                  ),
                ),
            ],
          ),
          if (ctrl.isAtMaxPresetMessages) ...[
            const SizedBox(height: 6),
            Text(
              'Maximum of ${PresetMessageModel.maxPresetMessages} Preset Spoken '
              'Reminder Messages reached (${ctrl.draftEntries.length} / '
              '${PresetMessageModel.maxPresetMessages}). Delete an archived '
              'reminder to add another.',
              key: Key('max_preset_messages_limit_note_$entryIndex'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildArchivedPresetRemindersAccordionButton({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required int archivedCount,
    required bool expanded,
    required VoidCallback onTap,
  }) {
    final bgColor = expanded ? colorScheme.onSurface : colorScheme.surface;
    final fgColor = expanded ? colorScheme.surface : colorScheme.onSurface;
    final borderColor = expanded ? colorScheme.onSurface : colorScheme.outline;

    return Semantics(
      button: true,
      toggled: expanded,
      label: 'Archived Preset Reminders ($archivedCount)',
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: borderColor,
            width: expanded ? 1.5 : 1.0,
          ),
        ),
        child: InkWell(
          key: const Key('archived_preset_reminders_button'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 20, color: fgColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Archived Preset Reminders',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: fgColor,
                        fontWeight: expanded
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    key: const Key('archived_preset_reminders_count_badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: expanded
                          ? colorScheme.surface
                          : colorScheme.onSurface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$archivedCount',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: expanded
                            ? colorScheme.onSurface
                            : colorScheme.surface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: fgColor,
                    size: 22,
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

class _DiemleafDropdownButton<T> extends StatefulWidget {
  const _DiemleafDropdownButton({
    required this.buttonKey,
    required this.selectedLabel,
    required this.options,
    required this.optionLabel,
    required this.onSelect,
  });

  final Key buttonKey;
  final String selectedLabel;
  final List<T> options;
  final String Function(T) optionLabel;
  final void Function(T) onSelect;

  @override
  State<_DiemleafDropdownButton<T>> createState() =>
      _DiemleafDropdownButtonState<T>();
}

class _DiemleafDropdownButtonState<T>
    extends State<_DiemleafDropdownButton<T>> {
  bool _isTapped = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final states = <WidgetState>{if (_isTapped) WidgetState.selected};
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
    return PopupMenuButton<T>(
      key: widget.buttonKey,
      onOpened: () => setState(() => _isTapped = true),
      onSelected: (opt) {
        setState(() => _isTapped = true);
        widget.onSelect(opt);
      },
      itemBuilder: (ctx) => <PopupMenuEntry<T>>[
        for (final opt in widget.options)
          PopupMenuItem<T>(
            value: opt,
            child: Text(
              widget.optionLabel(opt) == widget.selectedLabel
                  ? '✓ ${widget.optionLabel(opt)}'
                  : widget.optionLabel(opt),
            ),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.fromBorderSide(side),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.selectedLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: fg,
                    fontWeight: _isTapped ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.arrow_drop_down, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonochromeSelectableButton extends StatelessWidget {
  const _MonochromeSelectableButton({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.isLight,
    required this.onTap,
    this.alignStart = false,
    this.showLeadingCheck = true,
    this.compact = false,
  });

  final Key buttonKey;
  final String label;
  final bool selected;
  final bool isLight;
  final VoidCallback onTap;
  final bool alignStart;
  final bool showLeadingCheck;
  final bool compact;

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
    final displayText = (selected && showLeadingCheck) ? '✓ $label' : label;

    return InkWell(
      key: buttonKey,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: compact ? 40 : 48),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 16,
          vertical: compact ? 8 : 12,
        ),
        alignment: alignStart
            ? AlignmentDirectional.centerStart
            : Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.fromBorderSide(side),
        ),
        child: Text(
          displayText,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: fg,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _MonochromeSelectableCube extends StatelessWidget {
  const _MonochromeSelectableCube({
    required this.cubeKey,
    required this.label,
    required this.selected,
    required this.isLight,
    required this.height,
    required this.onTap,
  });

  final Key cubeKey;
  final String label;
  final bool selected;
  final bool isLight;
  final double height;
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
      key: cubeKey,
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.fromBorderSide(side),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: fg,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
