import 'dart:convert';

import 'package:flutter/services.dart';

/// Every user-configurable shortcut action across all parts of Rousegrid.
///
/// Vanilla / first-startup default: **no shortcut keys are assigned** to any
/// action (`RousegridShortcutBindings.empty()`). Users assign or change
/// bindings in `Settings -> Shortcut Keys`.
enum RousegridShortcutAction {
  addArchivedPreset(
    id: 'archived_add_preset',
    label: 'Archived Preset Reminders: Add New Reminder',
    area: 'Archived Preset Reminders',
  ),
  toggleArchivedPresets(
    id: 'archived_toggle_panel',
    label: 'Archived Preset Reminders: Expand / Collapse',
    area: 'Archived Preset Reminders',
  ),
  selectAlertNoAlert(
    id: 'edit_alarm_alert_no_alert',
    label: 'Edit Alarm: Alert — No Alert',
    area: 'Edit Alarm',
  ),
  selectAlertAudibleOnly(
    id: 'edit_alarm_alert_audible_only',
    label: 'Edit Alarm: Alert — Notify with Alarm',
    area: 'Edit Alarm',
  ),
  selectAlertAudibleAndVibration(
    id: 'edit_alarm_alert_audible_and_vibration',
    label: 'Edit Alarm: Alert — Notify with Alarm & Vibration',
    area: 'Edit Alarm',
  ),
  selectAlertVibrationOnly(
    id: 'edit_alarm_alert_vibration_only',
    label: 'Edit Alarm: Alert — Notify with No Alarm (Vibration Only)',
    area: 'Edit Alarm',
  ),
  deleteAlarm(
    id: 'edit_alarm_delete',
    label: 'Edit Alarm: Delete Alarm',
    area: 'Edit Alarm',
  ),
  focusAlarmTitle(
    id: 'edit_alarm_focus_title',
    label: 'Edit Alarm: Focus Event Title',
    area: 'Edit Alarm',
  ),
  openRegionTimeZone(
    id: 'edit_alarm_region_timezone',
    label: 'Edit Alarm: Region / Time Zone',
    area: 'Edit Alarm',
  ),
  saveAlarm(
    id: 'edit_alarm_save',
    label: 'Edit Alarm: Save Alarm',
    area: 'Edit Alarm',
  ),
  openStartDatePicker(
    id: 'edit_alarm_start_date',
    label: 'Edit Alarm: Start Date',
    area: 'Edit Alarm',
  ),
  openStartTimePicker(
    id: 'edit_alarm_start_time',
    label: 'Edit Alarm: Start Time',
    area: 'Edit Alarm',
  ),
  openSettings(
    id: 'homescreen_open_settings',
    label: 'Homescreen: Open Settings',
    area: 'Homescreen',
  ),
  openTimeZoneSyncDialog(
    id: 'homescreen_open_timezone_sync',
    label: 'Homescreen: Open Time Zone & DST Sync',
    area: 'Homescreen',
  ),
  addPresetMessage(
    id: 'preset_add_message',
    label: 'Preset Reminder: Add New Reminder',
    area: 'Preset Spoken Reminder Message',
  ),
  clearPresetText(
    id: 'preset_clear_text',
    label: 'Preset Reminder: Clear Text',
    area: 'Preset Spoken Reminder Message',
  ),
  focusPresetMessage(
    id: 'preset_focus_message',
    label: 'Preset Reminder: Focus Message Textbox',
    area: 'Preset Spoken Reminder Message',
  ),
  saveActivePreset(
    id: 'preset_save_active',
    label: 'Preset Reminder: Save Active Reminder',
    area: 'Preset Spoken Reminder Message',
  ),
  focusPresetSearch(
    id: 'preset_focus_search',
    label: 'Preset Reminder: Search Preset Messages',
    area: 'Preset Spoken Reminder Message',
  ),
  setActivePreset(
    id: 'preset_set_active',
    label: 'Preset Reminder: Set Active',
    area: 'Preset Spoken Reminder Message',
  ),
  toggleSearchOperators(
    id: 'preset_toggle_search_operators',
    label: 'Preset Reminder: Toggle Search Operator Chips',
    area: 'Preset Spoken Reminder Message',
  ),
  stopRingingAlarm(
    id: 'ringing_alarm_stop',
    label: 'Ringing Alarm: Stop Alarm',
    area: 'Ringing Alarm',
  ),
  openMaxAlertTimeLimit(
    id: 'settings_max_alert_time_limit',
    label: 'Settings: Max Alert Time Limit',
    area: 'Settings',
  ),
  syncMarkdownNow(
    id: 'settings_sync_markdown_now',
    label: 'Settings: Sync Markdown Notes Now',
    area: 'Settings',
  ),
  toggleLightDarkMode(
    id: 'settings_toggle_light_dark_mode',
    label: 'Settings: Toggle Light / Dark Mode',
    area: 'Settings',
  );

  const RousegridShortcutAction({
    required this.id,
    required this.label,
    required this.area,
  });

  final String id;
  final String label;
  final String area;

  static RousegridShortcutAction? fromId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final action in values) {
      if (action.id == id) return action;
    }
    return null;
  }

  /// Strictly alphabetical (`A -> Z`) list of every shortcut action in the app.
  static List<RousegridShortcutAction> get alphabetical {
    final sorted = List<RousegridShortcutAction>.from(values);
    sorted.sort(
      (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
    );
    return List<RousegridShortcutAction>.unmodifiable(sorted);
  }
}

/// Immutable representation of a user-assigned keyboard shortcut combination.
class ShortcutKeyBinding {
  const ShortcutKeyBinding({
    required this.keyId,
    required this.keyLabel,
    this.control = false,
    this.meta = false,
    this.alt = false,
    this.shift = false,
  });

  final int keyId;
  final String keyLabel;
  final bool control;
  final bool meta;
  final bool alt;
  final bool shift;

  bool get hasModifier => control || meta || alt;

  /// Shortcuts without a modifier (e.g. plain 'S') are suppressed while a
  /// text field has focus so normal typing is never hijacked.
  bool get isSafeWhileEditingText =>
      hasModifier || keyId == LogicalKeyboardKey.escape.keyId;

  String get displayLabel {
    final parts = <String>[
      if (control) 'Ctrl',
      if (meta) 'Cmd',
      if (alt) 'Alt',
      if (shift) 'Shift',
      keyLabel,
    ];
    return parts.join('+');
  }

  /// Canonical signature used for conflict detection.
  String get signature =>
      '${control ? 1 : 0}:${meta ? 1 : 0}:${alt ? 1 : 0}:${shift ? 1 : 0}:$keyId';

  bool matchesEvent(
    KeyDownEvent event, {
    required bool isControlPressed,
    required bool isMetaPressed,
    required bool isAltPressed,
    required bool isShiftPressed,
  }) {
    return event.logicalKey.keyId == keyId &&
        control == isControlPressed &&
        meta == isMetaPressed &&
        alt == isAltPressed &&
        shift == isShiftPressed;
  }

  /// Captures a [KeyDownEvent] into a [ShortcutKeyBinding], returning `null`
  /// if the pressed key is a standalone modifier key.
  static ShortcutKeyBinding? fromKeyEvent(
    KeyDownEvent event, {
    required bool isControlPressed,
    required bool isMetaPressed,
    required bool isAltPressed,
    required bool isShiftPressed,
  }) {
    final key = event.logicalKey;
    if (isModifierKey(key)) return null;
    final label = formatLogicalKeyLabel(key);
    if (label.isEmpty) return null;
    return ShortcutKeyBinding(
      keyId: key.keyId,
      keyLabel: label,
      control: isControlPressed,
      meta: isMetaPressed,
      alt: isAltPressed,
      shift: isShiftPressed,
    );
  }

  static bool isModifierKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.control ||
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.meta ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight ||
        key == LogicalKeyboardKey.alt ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight ||
        key == LogicalKeyboardKey.shift ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.capsLock ||
        key == LogicalKeyboardKey.fn;
  }

  static String formatLogicalKeyLabel(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.space) return 'Space';
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return 'Enter';
    }
    if (key == LogicalKeyboardKey.escape) return 'Esc';
    if (key == LogicalKeyboardKey.tab) return 'Tab';
    if (key == LogicalKeyboardKey.backspace) return 'Backspace';
    if (key == LogicalKeyboardKey.delete) return 'Delete';
    if (key == LogicalKeyboardKey.arrowUp) return 'Up';
    if (key == LogicalKeyboardKey.arrowDown) return 'Down';
    if (key == LogicalKeyboardKey.arrowLeft) return 'Left';
    if (key == LogicalKeyboardKey.arrowRight) return 'Right';
    final raw = key.keyLabel.trim();
    if (raw.isEmpty) return '';
    if (raw.length == 1) return raw.toUpperCase();
    return raw;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'keyId': keyId,
    'keyLabel': keyLabel,
    'control': control,
    'meta': meta,
    'alt': alt,
    'shift': shift,
  };

  static ShortcutKeyBinding? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final keyId = raw['keyId'];
    final keyLabel = raw['keyLabel'];
    if (keyId is! int || keyLabel is! String || keyLabel.trim().isEmpty) {
      return null;
    }
    return ShortcutKeyBinding(
      keyId: keyId,
      keyLabel: keyLabel.trim(),
      control: raw['control'] == true,
      meta: raw['meta'] == true,
      alt: raw['alt'] == true,
      shift: raw['shift'] == true,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShortcutKeyBinding && other.signature == signature;
  }

  @override
  int get hashCode => signature.hashCode;
}

/// Immutable collection of user-assigned shortcut bindings.
///
/// Vanilla / first-startup default is [RousegridShortcutBindings.empty], where
/// zero shortcut keys are assigned to any element or function.
class RousegridShortcutBindings {
  const RousegridShortcutBindings._(this._map);

  const RousegridShortcutBindings.empty()
    : _map = const <RousegridShortcutAction, ShortcutKeyBinding>{};

  final Map<RousegridShortcutAction, ShortcutKeyBinding> _map;

  bool get isEmpty => _map.isEmpty;
  int get assignedCount => _map.length;

  ShortcutKeyBinding? bindingFor(RousegridShortcutAction action) =>
      _map[action];

  String displayLabelFor(RousegridShortcutAction action) =>
      _map[action]?.displayLabel ?? 'Unassigned';

  /// Formats a human-readable, strictly alphabetical (`A -> Z`) guide listing
  /// all shortcut keys for all parts of Rousegrid, reflecting live bindings
  /// (or `Unassigned` on vanilla installation / first startup).
  String formatAlphabeticalGuideText() {
    final buffer = StringBuffer()
      ..writeln(
        'All shortcut keys across every part of Rousegrid (listed '
        'alphabetically). Default on vanilla installation / first startup: '
        'Unassigned (no shortcut keys assigned). Assign or change any '
        'shortcut in Settings -> Shortcut Keys.',
      )
      ..writeln();
    for (final action in RousegridShortcutAction.alphabetical) {
      buffer.writeln('• ${action.label} — ${displayLabelFor(action)}');
    }
    return buffer.toString().trimRight();
  }

  /// Returns an existing action that already uses [binding] (excluding
  /// [excluding]), or `null` if no conflict exists.
  RousegridShortcutAction? findConflict(
    ShortcutKeyBinding binding, {
    RousegridShortcutAction? excluding,
  }) {
    for (final entry in _map.entries) {
      if (entry.key == excluding) continue;
      if (entry.value.signature == binding.signature) {
        return entry.key;
      }
    }
    return null;
  }

  /// Returns the matching action for a [KeyDownEvent], or `null` if unassigned
  /// or suppressed while typing inside a text field.
  RousegridShortcutAction? matchKeyEvent(
    KeyDownEvent event, {
    required bool isControlPressed,
    required bool isMetaPressed,
    required bool isAltPressed,
    required bool isShiftPressed,
    required bool isEditingText,
  }) {
    if (_map.isEmpty) return null;
    for (final entry in _map.entries) {
      final binding = entry.value;
      if (isEditingText && !binding.isSafeWhileEditingText) {
        continue;
      }
      if (binding.matchesEvent(
        event,
        isControlPressed: isControlPressed,
        isMetaPressed: isMetaPressed,
        isAltPressed: isAltPressed,
        isShiftPressed: isShiftPressed,
      )) {
        return entry.key;
      }
    }
    return null;
  }

  RousegridShortcutBindings assign(
    RousegridShortcutAction action,
    ShortcutKeyBinding binding,
  ) {
    final next = Map<RousegridShortcutAction, ShortcutKeyBinding>.from(_map);
    next.removeWhere(
      (existingAction, existingBinding) =>
          existingAction != action &&
          existingBinding.signature == binding.signature,
    );
    next[action] = binding;
    return RousegridShortcutBindings._(
      Map<RousegridShortcutAction, ShortcutKeyBinding>.unmodifiable(next),
    );
  }

  RousegridShortcutBindings clear(RousegridShortcutAction action) {
    if (!_map.containsKey(action)) return this;
    final next = Map<RousegridShortcutAction, ShortcutKeyBinding>.from(_map)
      ..remove(action);
    return RousegridShortcutBindings._(
      Map<RousegridShortcutAction, ShortcutKeyBinding>.unmodifiable(next),
    );
  }

  String toJsonString() {
    final encoded = <String, Object?>{};
    for (final entry in _map.entries) {
      encoded[entry.key.id] = entry.value.toJson();
    }
    return jsonEncode(encoded);
  }

  static RousegridShortcutBindings fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const RousegridShortcutBindings.empty();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const RousegridShortcutBindings.empty();
      }
      var result = const RousegridShortcutBindings.empty();
      for (final entry in decoded.entries) {
        final action = RousegridShortcutAction.fromId(entry.key?.toString());
        final binding = ShortcutKeyBinding.fromJson(entry.value);
        if (action != null && binding != null) {
          result = result.assign(action, binding);
        }
      }
      return result;
    } catch (_) {
      return const RousegridShortcutBindings.empty();
    }
  }
}
