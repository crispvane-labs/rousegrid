import 'package:material_ui/material_ui.dart';

import '../../alarm/daily_alarm_schedule_model.dart';
import '../../alarm/device_timezone_info.dart';
import '../../shortcuts/shortcut_keys_model.dart';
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
  });

  final bool deleted;
  final DailyAlarmSchedule? schedule;
  final DiemleafAlarmAlertChoice? alertChoice;
}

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
        ),
      );
    },
  );
}

/// Lightweight command bus allowing homescreen keyboard shortcuts to invoke
/// actions inside [DiemleafInlineEditAlarmPanel].
class RousegridInlineEditAlarmCommandBus extends ChangeNotifier {
  RousegridShortcutAction? _pendingAction;

  RousegridShortcutAction? takePendingAction() {
    final next = _pendingAction;
    _pendingAction = null;
    return next;
  }

  void dispatch(RousegridShortcutAction action) {
    _pendingAction = action;
    notifyListeners();
  }
}

/// Inline homescreen 'Edit Alarm' editor integrated directly under
/// 'Daily Wake-Up Alarm' (Batch 6 Item 16/17).
class DiemleafInlineEditAlarmPanel extends StatelessWidget {
  const DiemleafInlineEditAlarmPanel({
    super.key,
    required this.presetController,
    required this.isRinging,
    this.commandBus,
  });

  final PresetMessageController presetController;
  final bool isRinging;
  final RousegridInlineEditAlarmCommandBus? commandBus;

  @override
  Widget build(BuildContext context) {
    final initialChoice = DiemleafAlarmAlertChoice.fromAlarmState(
      isEnabled: presetController.dailySchedule.isEnabled,
      outputMode: presetController.alarmOutputMode,
    );
    return AbsorbPointer(
      absorbing: isRinging,
      child: Opacity(
        opacity: isRinging ? 0.5 : 1.0,
        child: _DiemleafCalendarEventEditorSheet(
          presetController: presetController,
          initialSchedule: presetController.dailySchedule,
          initialAlertChoice: initialChoice,
          deviceTimeZoneInfo: presetController.deviceTimeZoneInfo,
          isEmbedded: true,
          commandBus: commandBus,
        ),
      ),
    );
  }
}

class _DiemleafCalendarEventEditorSheet extends StatefulWidget {
  const _DiemleafCalendarEventEditorSheet({
    required this.presetController,
    required this.initialSchedule,
    required this.initialAlertChoice,
    required this.deviceTimeZoneInfo,
    this.isEmbedded = false,
    this.commandBus,
  });

  final PresetMessageController presetController;
  final DailyAlarmSchedule initialSchedule;
  final DiemleafAlarmAlertChoice initialAlertChoice;
  final DeviceTimeZoneInfo deviceTimeZoneInfo;
  final bool isEmbedded;
  final RousegridInlineEditAlarmCommandBus? commandBus;

  @override
  State<_DiemleafCalendarEventEditorSheet> createState() =>
      _DiemleafCalendarEventEditorSheetState();
}

class _DiemleafCalendarEventEditorSheetState
    extends State<_DiemleafCalendarEventEditorSheet> {
  late final TextEditingController _titleController;
  late final FocusNode _titleFocusNode;
  late final FocusNode _presetSearchFocusNode;
  late DateTime _startDate;
  late TimeOfDay _startTime;
  String? _selectedZoneId;

  late DiemleafAlarmAlertChoice _alertChoice;
  late DailyAlarmSchedule _lastSyncedSchedule;
  late DiemleafAlarmAlertChoice _lastSyncedAlertChoice;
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

    _titleController = TextEditingController(text: s.effectiveTitle);
    _titleFocusNode = FocusNode(debugLabel: 'calendar_event_title_focus');
    _presetSearchFocusNode = FocusNode(
      debugLabel: 'preset_messages_search_focus',
    );
    _startDate = DailyAlarmSchedule.parseIsoDate(s.startDateIso) ?? today;
    _startTime = TimeOfDay(hour: s.hour, minute: s.minute);
    _selectedZoneId = s.zoneId;

    _alertChoice = widget.initialAlertChoice;
    _lastSyncedSchedule = s;
    _lastSyncedAlertChoice = widget.initialAlertChoice;

    _presetSearchController = TextEditingController(
      text: widget.presetController.presetSearchQuery,
    );
    _syncEntryControllers();
    widget.presetController.addListener(_syncFromPresetController);
    widget.commandBus?.addListener(_handleShortcutBusCommand);
  }

  Future<void> _handleShortcutBusCommand() async {
    final action = widget.commandBus?.takePendingAction();
    if (action == null || !mounted) return;
    final ctrl = widget.presetController;
    final activeIdx = ctrl.activePresetIndex;
    switch (action) {
      case RousegridShortcutAction.focusAlarmTitle:
        _titleFocusNode.requestFocus();
        return;
      case RousegridShortcutAction.openStartDatePicker:
        _markSheetButtonTapped(
          'calendar_event_start_date_button',
          exclusiveGroup: 'start_date_time',
        );
        RousegridKeyboardDismiss.hide(context);
        final picked = await showDiemleafDatePickerDialog(
          context: context,
          initialDate: _startDate,
        );
        if (picked != null && mounted) {
          setState(() => _startDate = picked);
        }
        return;
      case RousegridShortcutAction.openStartTimePicker:
        _markSheetButtonTapped(
          'calendar_event_start_time_button',
          exclusiveGroup: 'start_date_time',
        );
        RousegridKeyboardDismiss.hide(context);
        final picked = await showDiemleafSetTimeDialog(
          context: context,
          initialTime: _startTime,
        );
        if (picked != null && mounted) {
          setState(() => _startTime = picked);
        }
        return;
      case RousegridShortcutAction.openRegionTimeZone:
        _markSheetButtonTapped('calendar_event_timezone_button');
        await _openZonePickerDialog();
        return;
      case RousegridShortcutAction.selectAlertNoAlert:
        setState(() => _alertChoice = DiemleafAlarmAlertChoice.noAlert);
        return;
      case RousegridShortcutAction.selectAlertAudibleOnly:
        setState(() => _alertChoice = DiemleafAlarmAlertChoice.notifyWithAlarm);
        return;
      case RousegridShortcutAction.selectAlertAudibleAndVibration:
        setState(
          () => _alertChoice =
              DiemleafAlarmAlertChoice.notifyWithAlarmAndVibration,
        );
        return;
      case RousegridShortcutAction.selectAlertVibrationOnly:
        setState(
          () => _alertChoice = DiemleafAlarmAlertChoice.notifyNoAlarm,
        );
        return;
      case RousegridShortcutAction.focusPresetSearch:
        _presetSearchFocusNode.requestFocus();
        return;
      case RousegridShortcutAction.toggleSearchOperators:
        setState(() {
          _showPresetSearchOperators = !_showPresetSearchOperators;
        });
        return;
      case RousegridShortcutAction.focusPresetMessage:
        if (activeIdx >= 0 && activeIdx < ctrl.draftEntries.length) {
          _entryFocusNodes[ctrl.draftEntries[activeIdx].id]?.requestFocus();
        }
        return;
      case RousegridShortcutAction.setActivePreset:
        _markSheetButtonTapped(
          'set_active_preset_button_$activeIdx',
          exclusiveGroup: 'primary_preset_actions',
        );
        await ctrl.setActivePresetAt(activeIdx);
        return;
      case RousegridShortcutAction.clearPresetText:
        _markSheetButtonTapped(
          'clear_preset_text_button_$activeIdx',
          exclusiveGroup: 'primary_preset_actions',
        );
        ctrl.updateDraftMessageAt(activeIdx, '');
        return;
      case RousegridShortcutAction.saveActivePreset:
        _markSheetButtonTapped(
          'save_preset_entry_button_$activeIdx',
          exclusiveGroup: 'primary_preset_actions',
        );
        await ctrl.savePresetEntryAt(activeIdx);
        return;
      case RousegridShortcutAction.addPresetMessage:
        if (!ctrl.isAtMaxPresetMessages) {
          _markSheetButtonTapped(
            'add_preset_message_button_$activeIdx',
            exclusiveGroup: 'primary_preset_actions',
          );
          final newId = ctrl.addPresetMessageAfter(activeIdx);
          if (newId != null && mounted) {
            setState(() => _archivedPresetsExpanded = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _entryFocusNodes[newId]?.requestFocus();
            });
          }
        }
        return;
      case RousegridShortcutAction.toggleArchivedPresets:
        setState(() {
          _archivedPresetsExpanded = !_archivedPresetsExpanded;
        });
        return;
      case RousegridShortcutAction.addArchivedPreset:
        if (!ctrl.isAtMaxPresetMessages) {
          _markSheetButtonTapped(
            'archived_presets_top_add_button',
            exclusiveGroup: 'archived_preset_actions',
          );
          final newId = ctrl.addArchivedPresetAtTop();
          if (newId != null && mounted) {
            setState(() => _archivedPresetsExpanded = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _entryFocusNodes[newId]?.requestFocus();
            });
          }
        }
        return;
      case RousegridShortcutAction.saveAlarm:
        _markSheetButtonTapped('calendar_event_save_button');
        await _handleSave();
        return;
      case RousegridShortcutAction.deleteAlarm:
        await ctrl.deleteCalendarEventAlarmConfig();
        return;
      case RousegridShortcutAction.openSettings:
      case RousegridShortcutAction.openTimeZoneSyncDialog:
      case RousegridShortcutAction.stopRingingAlarm:
      case RousegridShortcutAction.openMaxAlertTimeLimit:
      case RousegridShortcutAction.syncMarkdownNow:
      case RousegridShortcutAction.toggleLightDarkMode:
        return;
    }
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
    if (widget.isEmbedded) {
      final latestSchedule = widget.presetController.dailySchedule;
      final latestAlert = DiemleafAlarmAlertChoice.fromAlarmState(
        isEnabled: latestSchedule.isEnabled,
        outputMode: widget.presetController.alarmOutputMode,
      );
      if (latestSchedule != _lastSyncedSchedule ||
          latestAlert != _lastSyncedAlertChoice) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        if (_titleController.text != latestSchedule.effectiveTitle) {
          _titleController.value = TextEditingValue(
            text: latestSchedule.effectiveTitle,
            selection: TextSelection.collapsed(
              offset: latestSchedule.effectiveTitle.length,
            ),
          );
        }
        _startDate =
            DailyAlarmSchedule.parseIsoDate(latestSchedule.startDateIso) ??
            today;
        _startTime = TimeOfDay(
          hour: latestSchedule.hour,
          minute: latestSchedule.minute,
        );
        _selectedZoneId = latestSchedule.zoneId;
        _alertChoice = latestAlert;
        _lastSyncedSchedule = latestSchedule;
        _lastSyncedAlertChoice = latestAlert;
      }
    }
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
    widget.commandBus?.removeListener(_handleShortcutBusCommand);
    widget.presetController.removeListener(_syncFromPresetController);
    _titleFocusNode.dispose();
    _presetSearchFocusNode.dispose();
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
    super.dispose();
  }

  static String _formatTimeLabel(TimeOfDay t) {
    final period = t.hour >= 12 ? 'PM' : 'AM';
    final h12 = (t.hour % 12 == 0 ? 12 : t.hour % 12).toString().padLeft(
      2,
      '0',
    );
    final mm = t.minute.toString().padLeft(2, '0');
    return '$h12:$mm $period';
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

  Future<void> _handleSave() async {
    final cleanTitle = _titleController.text.trim().isEmpty
        ? DailyAlarmSchedule.defaultTitle
        : _titleController.text.trim();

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
      startDateIso: DailyAlarmSchedule.formatIsoDate(_startDate),
      zoneId: _selectedZoneId,
    );

    RousegridKeyboardDismiss.hide(context);
    if (widget.isEmbedded) {
      await widget.presetController.applyCalendarEventAlarmConfig(
        schedule: updated,
        alertChoice: _alertChoice,
      );
      if (mounted && _errorMessage != null) {
        setState(() => _errorMessage = null);
      }
      return;
    }
    Navigator.of(context).pop(
      CalendarEventAlarmEditResult(
        deleted: false,
        schedule: updated,
        alertChoice: _alertChoice,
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

    final editorColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: "Edit Alarm" (+ Close button only when shown as a modal sheet)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Edit Alarm',
                  key: const Key('edit_calendar_event_header_text'),
                  style: widget.isEmbedded
                      ? theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        )
                      : theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                ),
              ),
            ),
            if (!widget.isEmbedded)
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
            const SizedBox(height: 14),

            // 1. Edit event title
            TextField(
              key: const Key('calendar_event_title_textfield'),
              controller: _titleController,
              focusNode: _titleFocusNode,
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
                          exclusiveGroup: 'start_date_time',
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
                          exclusiveGroup: 'start_date_time',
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

            // 3. Region / Time Zone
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

            // 4. Alerts (Diemleaf 4-button high-contrast selector)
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

            // 5. Integrated Preset Spoken Reminder Message Section
            _buildIntegratedPresetRemindersSection(
              theme: theme,
              colorScheme: colorScheme,
              ctrl: ctrl,
            ),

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
                        onSelected: (val) async {
                          _markSheetButtonTapped(
                            'calendar_event_delete_button',
                          );
                          if (val == 'confirm_delete') {
                            RousegridKeyboardDismiss.hide(context);
                            if (widget.isEmbedded) {
                              await widget.presetController
                                  .deleteCalendarEventAlarmConfig();
                            } else {
                              Navigator.of(context).pop(
                                const CalendarEventAlarmEditResult(
                                  deleted: true,
                                ),
                              );
                            }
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
        );

    if (widget.isEmbedded) {
      return KeyedSubtree(
        key: const Key('inline_edit_alarm_panel'),
        child: editorColumn,
      );
    }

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
          child: editorColumn,
        ),
      ),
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
        const SizedBox(height: 12),

        // Search Preset Messages (Boolean & Operators) strictly above active Preset Spoken Reminder Message textbox
        TextField(
          key: const Key('preset_messages_search_textfield'),
          controller: _presetSearchController,
          focusNode: _presetSearchFocusNode,
          onTapOutside: RousegridKeyboardDismiss.onTextFieldTapOutside,
          onChanged: ctrl.setPresetSearchQuery,
          decoration: InputDecoration(
            labelText: 'Search Preset Messages (Boolean & Operators)',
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
            margin: EdgeInsets.zero,
            elevation: 0,
            color: colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colorScheme.outline, width: 1.0),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    key: const Key('archived_presets_top_row'),
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: OutlinedButton.icon(
                          key: const Key('archived_presets_top_add_button'),
                          style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                            isLight: isLight,
                            isTapped: _isSheetButtonTapped(
                              'archived_presets_top_add_button',
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                          onPressed: ctrl.isAtMaxPresetMessages
                              ? null
                              : () {
                                  _markSheetButtonTapped(
                                    'archived_presets_top_add_button',
                                    exclusiveGroup: 'archived_preset_actions',
                                  );
                                  if (ctrl.presetSearchQuery
                                      .trim()
                                      .isNotEmpty) {
                                    _presetSearchController.clear();
                                    ctrl.setPresetSearchQuery('');
                                  }
                                  final newId = ctrl.addArchivedPresetAtTop();
                                  if (newId == null) return;
                                  if (!_archivedPresetsExpanded) {
                                    setState(() {
                                      _archivedPresetsExpanded = true;
                                    });
                                  }
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (mounted) {
                                      _entryFocusNodes[newId]?.requestFocus();
                                    }
                                  });
                                },
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${ctrl.draftEntries.length} / '
                          '${PresetMessageModel.maxPresetMessages} presets',
                          key: const Key('archived_presets_top_count_text'),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (visibleArchivedIndices.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'No archived preset reminders yet. '
                        'Tap Add at the top row to create a new '
                        'Preset Spoken Reminder Message.',
                        key: const Key('archived_preset_reminders_empty_text'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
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
        if (!widget.isEmbedded && ctrl.statusBanner != null) ...[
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
    final entryController = _entryControllers[entry.id]!;
    final entryFocusNode = _entryFocusNodes[entry.id]!;
    final isSavedActive = ctrl.isEntrySavedAndActive(entryIndex);
    final isLight = theme.brightness == Brightness.light;
    final actionGroup = isPrimaryActiveSlot
        ? 'primary_preset_actions'
        : 'archived_preset_actions';
    final setActiveBtnId = 'set_active_preset_button_$entryIndex';
    final isSetActiveHighlighted = _tappedSheetGroups.containsKey(actionGroup)
        ? _isSheetButtonTapped(setActiveBtnId)
        : isSavedActive;
    final activeBtnStates = <WidgetState>{
      if (isSetActiveHighlighted) WidgetState.selected,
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
                  : 'Preset Spoken Reminder Message #${archivedDisplayPosition ?? entryIndex}',
              alignLabelWithHint: true,
              border: const OutlineInputBorder(),
              errorText: ctrl.validationErrorForEntry(entry.id),
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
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
                      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
                        EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      ),
                      backgroundColor: WidgetStatePropertyAll<Color>(activeBg),
                      foregroundColor: WidgetStatePropertyAll<Color>(activeFg),
                      iconColor: WidgetStatePropertyAll<Color>(activeFg),
                      side: WidgetStatePropertyAll<BorderSide>(activeSide),
                    ),
                    onPressed: ctrl.isBusy
                        ? null
                        : () async {
                            _markSheetButtonTapped(
                              setActiveBtnId,
                              exclusiveGroup: actionGroup,
                            );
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
                      size: 16,
                    ),
                    label: const Text('Set Active'),
                  ),
                ),
              ),
              if (isPrimaryActiveSlot)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton(
                    key: Key('clear_preset_text_button_$entryIndex'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: _isSheetButtonTapped(
                        'clear_preset_text_button_$entryIndex',
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                    ),
                    onPressed: ctrl.isBusy
                        ? null
                        : () {
                            _markSheetButtonTapped(
                              'clear_preset_text_button_$entryIndex',
                              exclusiveGroup: actionGroup,
                            );
                            ctrl.updateDraftMessageAt(entryIndex, '');
                            if (_errorMessage != null) {
                              setState(() => _errorMessage = null);
                            }
                          },
                    child: const Text('Clear Text'),
                  ),
                ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: OutlinedButton(
                  key: Key('save_preset_entry_button_$entryIndex'),
                  style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                    isLight: isLight,
                    isTapped: _isSheetButtonTapped(
                      'save_preset_entry_button_$entryIndex',
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                  ),
                  onPressed: ctrl.isBusy
                      ? null
                      : () async {
                          _markSheetButtonTapped(
                            'save_preset_entry_button_$entryIndex',
                            exclusiveGroup: actionGroup,
                          );
                          RousegridKeyboardDismiss.hide(context);
                          final ok = await ctrl.savePresetEntryAt(entryIndex);
                          if (ok && mounted && _errorMessage != null) {
                            setState(() => _errorMessage = null);
                          }
                        },
                  child: const Text('Save'),
                ),
              ),
              if (isPrimaryActiveSlot)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: Key('add_preset_message_button_$entryIndex'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: _isSheetButtonTapped(
                        'add_preset_message_button_$entryIndex',
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                    ),
                    onPressed: ctrl.isAtMaxPresetMessages
                        ? null
                        : () {
                            _markSheetButtonTapped(
                              'add_preset_message_button_$entryIndex',
                              exclusiveGroup: actionGroup,
                            );
                            final newId = ctrl.addPresetMessageAfter(
                              entryIndex,
                            );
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () {
                      _markSheetButtonTapped(
                        'delete_preset_message_button_$entryIndex',
                        exclusiveGroup: actionGroup,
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

class _MonochromeSelectableButton extends StatelessWidget {
  const _MonochromeSelectableButton({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.isLight,
    required this.onTap,
    this.alignStart = false,
  });

  final Key buttonKey;
  final String label;
  final bool selected;
  final bool isLight;
  final VoidCallback onTap;
  final bool alignStart;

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
    final displayText = selected ? '✓ $label' : label;

    return InkWell(
      key: buttonKey,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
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
