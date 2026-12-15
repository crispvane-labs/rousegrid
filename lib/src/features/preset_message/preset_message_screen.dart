import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../alarm/alarm_output_mode.dart';
import '../../alarm/alarm_schedule_coordinator.dart';
import '../../alarm/alarm_sequencer_controller.dart';
import '../../alarm/alert_time_limit_model.dart';
import '../../voice/preset_message_model.dart';
import '../help/help_center_dialog.dart';
import '../help/help_topics_repository.dart';
import '../time_limit/max_time_limit_number_pad_dialog.dart';
import 'preset_message_controller.dart';

class PresetMessageScreen extends StatefulWidget {
  const PresetMessageScreen({
    super.key,
    required this.controller,
    this.alarmController,
    this.scheduleCoordinator,
  });

  final PresetMessageController controller;
  final AlarmSequencerController? alarmController;
  final AlarmScheduleCoordinator? scheduleCoordinator;

  @override
  State<PresetMessageScreen> createState() => _PresetMessageScreenState();
}

class _PresetMessageScreenState extends State<PresetMessageScreen> {
  late final TextEditingController _messageTextController;
  late final TextEditingController _apiKeyTextController;
  late final AlarmSequencerController _alarmController;
  late final bool _ownsAlarmController;
  late final AlarmScheduleCoordinator _scheduleCoordinator;
  late final bool _ownsScheduleCoordinator;

  @override
  void initState() {
    super.initState();
    _messageTextController = TextEditingController(
      text: widget.controller.draftMessage,
    );
    _apiKeyTextController = TextEditingController(
      text: widget.controller.userApiKey,
    );
    if (widget.alarmController != null) {
      _alarmController = widget.alarmController!;
      _ownsAlarmController = false;
    } else {
      _alarmController = AlarmSequencerController(
        bridge: widget.controller.bridge,
      );
      _ownsAlarmController = true;
    }
    if (widget.scheduleCoordinator != null) {
      _scheduleCoordinator = widget.scheduleCoordinator!;
      _ownsScheduleCoordinator = false;
    } else {
      _scheduleCoordinator = AlarmScheduleCoordinator(
        presetController: widget.controller,
        alarmController: _alarmController,
      );
      _ownsScheduleCoordinator = true;
    }
    widget.controller.addListener(_syncFromController);
    _alarmController.addListener(_onAlarmStateChanged);
    _scheduleCoordinator.addListener(_onAlarmStateChanged);
  }

  void _onAlarmStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _syncFromController() {
    if (_messageTextController.text != widget.controller.draftMessage) {
      _messageTextController.value = TextEditingValue(
        text: widget.controller.draftMessage,
        selection: TextSelection.collapsed(
          offset: widget.controller.draftMessage.length,
        ),
      );
    }
    if (_apiKeyTextController.text != widget.controller.userApiKey) {
      _apiKeyTextController.text = widget.controller.userApiKey;
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromController);
    _alarmController.removeListener(_onAlarmStateChanged);
    _scheduleCoordinator.removeListener(_onAlarmStateChanged);
    if (_ownsScheduleCoordinator) {
      _scheduleCoordinator.dispose();
    }
    if (_ownsAlarmController) {
      _alarmController.dispose();
    }
    _messageTextController.dispose();
    _apiKeyTextController.dispose();
    super.dispose();
  }

  IconData _themeIcon(String mode) {
    switch (mode) {
      case 'light':
        return Icons.light_mode;
      case 'dark':
        return Icons.dark_mode;
      default:
        return Icons.brightness_auto;
    }
  }

  String _nextThemeMode(String current) {
    switch (current) {
      case 'system':
        return 'dark';
      case 'dark':
        return 'light';
      default:
        return 'system';
    }
  }

  String _themeTooltip(String mode) {
    switch (mode) {
      case 'light':
        return 'Light mode active (tap to switch theme)';
      case 'dark':
        return 'Dark mode active (tap to switch theme)';
      default:
        return 'System theme active (tap to switch Light/Dark mode)';
    }
  }

  Widget _buildAlarmSequencerCard(ThemeData theme, ColorScheme colorScheme) {
    final alarm = _alarmController;
    final ctrl = widget.controller;

    if (alarm.isRinging) {
      return Semantics(
        liveRegion: true,
        container: true,
        label: 'Wake-up alarm ringing. '
            '${alarm.phase.statusLabel(spokenLoopCount: alarm.spokenLoopCount, outputMode: alarm.activeOutputMode)}',
        child: Card(
          key: const Key('active_alarm_ringing_card'),
          elevation: 2,
          color: colorScheme.errorContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colorScheme.error, width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.alarm_on,
                      size: 28,
                      color: colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        alarm.phase.statusLabel(
                          spokenLoopCount: alarm.spokenLoopCount,
                          outputMode: alarm.activeOutputMode,
                        ),
                        key: const Key('alarm_phase_status_text'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Directionality(
                  textDirection: alarm.activeAlarmLanguage.isRtl
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      alarm.activeAlarmMessage,
                      key: const Key('active_alarm_spoken_message_text'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  alarm.activeOutputMode.playsAudio
                      ? 'Mode: ${alarm.activeOutputMode.title} · '
                          'Voice: ${alarm.activeAlarmLanguage.badgeLabel}'
                      : 'Mode: Vibration Only (0 dB Silent Speaker) · '
                          'Vibration pulses: ${alarm.vibrationPulseCount}',
                  key: const Key('active_alarm_output_mode_text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Auto-stop time limit: '
                  '${AlertTimeLimitModel.summaryLabel(alarm.activeMaxAlertMinutes)} · '
                  '${AlertTimeLimitModel.formatCountdown(alarm.remainingSeconds)} remaining',
                  key: const Key('alarm_countdown_text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 64,
                  child: FilledButton.icon(
                    key: const Key('stop_alarm_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: colorScheme.error,
                      foregroundColor: colorScheme.onError,
                      textStyle: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: () {
                      alarm.stopAlarm();
                    },
                    icon: const Icon(Icons.stop_circle, size: 28),
                    label: const Text('STOP ALARM'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      key: const Key('idle_alarm_sequencer_card'),
      elevation: 0,
      color: colorScheme.primaryContainer.withAlpha(115),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.primary.withAlpha(120)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.notifications_active, color: colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Wake-Up Alarm Audio Loop',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Sequence: Rings 2 non-verbal alarm sounds twice, then speaks '
              'your saved preset message aloud on a continuous loop with a '
              '2-second silence pause between repetitions until you stop it.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 56,
              child: FilledButton.icon(
                key: const Key('trigger_alarm_button'),
                onPressed: ctrl.isBusy
                    ? null
                    : () async {
                        // Save valid draft edits first if user typed without hitting Save;
                        // if draft is invalid, surface validation right on the alarm banner.
                        if (ctrl.hasUnsavedChanges) {
                          final ok = await ctrl.savePresetMessage();
                          if (!ok) return;
                        }
                        unawaited(
                          alarm.triggerAlarm(
                            presetMessage: ctrl.savedMessage,
                            maxAlertMinutes: ctrl.maxAlertMinutes,
                            outputMode: ctrl.alarmOutputMode,
                            onBeforeStart: ctrl.markPreviewInterruptedByAlarm,
                          ),
                        );
                      },
                icon: const Icon(Icons.play_circle_fill),
                label: const Text('Trigger Wake-Up Alarm Now'),
              ),
            ),
            if (alarm.errorBanner != null) ...[
              const SizedBox(height: 12),
              Text(
                alarm.errorBanner!,
                key: const Key('alarm_error_banner_text'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (alarm.lastCompletedSummary != null) ...[
              const SizedBox(height: 10),
              Text(
                alarm.lastCompletedSummary!,
                key: const Key('alarm_stopped_summary_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final alarm = _alarmController;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final detected = ctrl.detectedLanguage;
    final runeCount = ctrl.draftMessage.runes.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rousegrid'),
        centerTitle: false,
        actions: [
          // Alphabetized menu bar row: Help, Settings (Master Blueprint Section 2.5)
          Semantics(
            button: true,
            label: 'Help menu',
            child: PopupMenuButton<String>(
              key: const Key('menu_bar_help_button'),
              tooltip: 'Help',
              constraints: const BoxConstraints(minWidth: 260),
              onSelected: (selectedId) {
                if (selectedId == '__search_help__') {
                  showRousegridHelpDialog(context: context);
                } else if (selectedId == 'insert_search_operator') {
                  showRousegridHelpDialog(
                    context: context,
                    initialTopicId: selectedId,
                    showOperatorChipsExpanded: true,
                  );
                } else {
                  showRousegridHelpDialog(
                    context: context,
                    initialTopicId: selectedId,
                  );
                }
              },
              itemBuilder: (menuContext) {
                final topics = HelpTopicsRepository.entriesForPlatform(
                  theme.platform,
                );
                return <PopupMenuEntry<String>>[
                  const PopupMenuItem<String>(
                    key: Key('help_menu_item_search_help'),
                    value: '__search_help__',
                    child: Row(
                      children: [
                        Icon(Icons.search, size: 18),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Search Help',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  for (final topic in topics)
                    PopupMenuItem<String>(
                      key: Key('help_menu_item_${topic.id}'),
                      value: topic.id,
                      child: Text(topic.title),
                    ),
                ];
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    child: Text(
                      'Help',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Settings menu',
            child: PopupMenuButton<String>(
              key: const Key('menu_bar_settings_button'),
              tooltip: _themeTooltip(ctrl.themeModeName),
              onSelected: (value) {
                if (value == 'switch_light_dark') {
                  ctrl.setThemeModeName(_nextThemeMode(ctrl.themeModeName));
                }
              },
              itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  key: const Key('theme_mode_toggle_button'),
                  value: 'switch_light_dark',
                  child: Row(
                    children: [
                      Icon(_themeIcon(ctrl.themeModeName), size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Switch Light/Dark modes (${ctrl.themeModeName})',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    child: Text(
                      'Settings',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!alarm.isRinging) ...[
                    Text(
                      'Wake-Up Spoken Action Reminder',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Type the clear action message Rousegrid will speak aloud '
                      'through your phone’s speakers when morning brain fog hits. '
                      'The lifelike female voice automatically adapts to the '
                      'language you type.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Feature 2: Deterministic Wake-Up Alarm Loop & High-Contrast STOP Card
                  _buildAlarmSequencerCard(theme, colorScheme),
                  const SizedBox(height: 14),

                  // Feature 5: Daily Wake-Up Alarm Time Scheduler
                  Card(
                    key: const Key('daily_alarm_schedule_card'),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.schedule,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Daily Wake-Up Alarm',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      ctrl.dailySchedule.combinedTimeLabel,
                                      key: const Key(
                                        'scheduled_time_display_text',
                                      ),
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Semantics(
                                toggled: ctrl.dailySchedule.isEnabled,
                                label: 'Enable daily wake-up alarm',
                                child: SizedBox(
                                  width: 56,
                                  height: 48,
                                  child: Switch(
                                    key: const Key('daily_alarm_enable_switch'),
                                    value: ctrl.dailySchedule.isEnabled,
                                    onChanged: alarm.isRinging
                                        ? null
                                        : (enabled) {
                                            ctrl.updateDailyAlarmSchedule(
                                              isEnabled: enabled,
                                            );
                                          },
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _scheduleCoordinator.countdownLabel,
                            key: const Key('scheduled_countdown_text'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: ctrl.dailySchedule.isEnabled
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: ctrl.dailySchedule.isEnabled
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          if (ctrl.osSchedulePermissionDenied) ...[
                            const SizedBox(height: 8),
                            Text(
                              'OS background notification/alarm permission is '
                              'turned off. Enable Notifications/Alarms in '
                              'System Settings so alarms also trigger while '
                              'backgrounded.',
                              key: const Key('os_schedule_permission_warning'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              SizedBox(
                                height: 48,
                                child: OutlinedButton.icon(
                                  key: const Key('pick_wake_up_time_button'),
                                  onPressed: alarm.isRinging
                                      ? null
                                      : () async {
                                          final picked = await showTimePicker(
                                            context: context,
                                            initialTime: TimeOfDay(
                                              hour: ctrl.dailySchedule.hour,
                                              minute: ctrl.dailySchedule.minute,
                                            ),
                                          );
                                          if (picked != null) {
                                            await ctrl.updateDailyAlarmSchedule(
                                              hour: picked.hour,
                                              minute: picked.minute,
                                              isEnabled: true,
                                            );
                                          }
                                        },
                                  icon: const Icon(Icons.access_time),
                                  label: const Text('Set Wake-Up Time'),
                                ),
                              ),
                              SizedBox(
                                height: 48,
                                child: FilledButton.tonalIcon(
                                  key: const Key('quick_arm_next_minute_button'),
                                  onPressed: alarm.isRinging
                                      ? null
                                      : () {
                                          final nextMin = DateTime.now().add(
                                            const Duration(minutes: 1),
                                          );
                                          ctrl.updateDailyAlarmSchedule(
                                            hour: nextMin.hour,
                                            minute: nextMin.minute,
                                            isEnabled: true,
                                          );
                                        },
                                  icon: const Icon(Icons.bolt),
                                  label: const Text('Arm +1 Min (Quick Test)'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Feature 3: Maximum Alert Time Limit via In-App Number Pad (Default: 30 mins)
                  Card(
                    key: const Key('max_time_limit_card'),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.timer_outlined,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Max Alert Time Limit: '
                                  '${AlertTimeLimitModel.summaryLabel(ctrl.maxAlertMinutes)}',
                                  key: const Key('configured_time_limit_label'),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Automatically stops the audio alert after this '
                            'time limit if not stopped manually.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 48,
                            child: OutlinedButton.icon(
                              key: const Key('open_number_pad_button'),
                              onPressed: alarm.isRinging
                                  ? null
                                  : () async {
                                      final chosen =
                                          await showMaxTimeLimitNumberPadDialog(
                                            context: context,
                                            initialMinutes:
                                                ctrl.maxAlertMinutes,
                                          );
                                      if (chosen != null) {
                                        await ctrl.setMaxAlertMinutes(chosen);
                                      }
                                    },
                              icon: const Icon(Icons.dialpad),
                              label: const Text(
                                'Set Max Time Limit (Number Pad)',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Feature 4: 3-Way Alarm Output Mode Toggle
                  Card(
                    key: const Key('alarm_output_mode_card'),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.vibration,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Alarm Output Mode: '
                                  '${ctrl.alarmOutputMode.title}',
                                  key: const Key('configured_output_mode_label'),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ctrl.alarmOutputMode.description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final mode in AlarmOutputMode.values)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Semantics(
                                button: true,
                                selected: ctrl.alarmOutputMode == mode,
                                label:
                                    '${mode.title}. ${mode.description}',
                                child: InkWell(
                                  key: Key('output_mode_${mode.storageValue}'),
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: alarm.isRinging
                                      ? null
                                      : () {
                                          ctrl.setAlarmOutputMode(mode);
                                        },
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 52,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ctrl.alarmOutputMode == mode
                                            ? colorScheme.secondaryContainer
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: ctrl.alarmOutputMode == mode
                                              ? colorScheme.primary
                                              : colorScheme.outlineVariant,
                                          width: ctrl.alarmOutputMode == mode
                                              ? 1.8
                                              : 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            ctrl.alarmOutputMode == mode
                                                ? Icons.radio_button_checked
                                                : Icons.radio_button_off,
                                            color: ctrl.alarmOutputMode == mode
                                                ? colorScheme.primary
                                                : colorScheme.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  mode.title,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                                Text(
                                                  mode.description,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onSurfaceVariant,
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
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Quick Multilingual Preset Chips (English & Mandarin)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      Semantics(
                        button: true,
                        label: 'Load English morning coffee reminder example',
                        child: ActionChip(
                          key: const Key('preset_chip_english'),
                          avatar: const Icon(Icons.record_voice_over, size: 18),
                          label: const Text('English Coffee Reminder'),
                          onPressed: alarm.isRinging
                              ? null
                              : () {
                                  ctrl.applyExamplePreset(
                                    PresetMessageModel
                                        .defaultEnglishCoffeeMessage,
                                  );
                                },
                        ),
                      ),
                      Semantics(
                        button: true,
                        label:
                            'Load Mandarin Chinese morning coffee reminder example',
                        child: ActionChip(
                          key: const Key('preset_chip_mandarin'),
                          avatar: const Icon(Icons.translate, size: 18),
                          label: const Text('中文早起提醒 (Mandarin)'),
                          onPressed: alarm.isRinging
                              ? null
                              : () {
                                  ctrl.applyExamplePreset(
                                    PresetMessageModel
                                        .defaultMandarinCoffeeMessage,
                                  );
                                },
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Clear reminder textbox',
                        child: ActionChip(
                          key: const Key('preset_chip_clear'),
                          avatar: const Icon(Icons.clear, size: 18),
                          label: const Text('Clear Text'),
                          onPressed: alarm.isRinging
                              ? null
                              : () {
                                  ctrl.updateDraftMessage('');
                                },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Preset Message Textbox
                  Directionality(
                    textDirection: detected.isRtl
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    child: TextField(
                      key: const Key('preset_message_textfield'),
                      controller: _messageTextController,
                      enabled: !alarm.isRinging,
                      minLines: 3,
                      maxLines: 6,
                      onChanged: ctrl.updateDraftMessage,
                      decoration: InputDecoration(
                        labelText: 'Preset Spoken Reminder Message',
                        hintText:
                            'e.g., Do not drink coffee first thing — drink water first. / 刚睡醒请先不要喝咖啡。',
                        alignLabelWithHint: true,
                        border: const OutlineInputBorder(),
                        helperText:
                            '$runeCount / ${PresetMessageModel.maxCharacters} characters',
                        errorText: ctrl.validationError,
                        errorMaxLines: 3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Detected Language & Female Voice Personalization Card
                  Card(
                    key: const Key('detected_language_card'),
                    elevation: 0,
                    color: colorScheme.surfaceContainerHighest,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.graphic_eq,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Auto-Personalized Voice: ${detected.badgeLabel}',
                                  key: const Key('detected_language_label'),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            detected.femaleVoiceProfile,
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Engine tier: ${ctrl.activeTier.label}',
                            key: const Key('active_voice_tier_label'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Primary Action Buttons (>= 48x48 dp WCAG 2.2 AA touch targets)
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          key: const Key('save_preset_button'),
                          onPressed: (ctrl.isBusy || alarm.isRinging)
                              ? null
                              : () {
                                  ctrl.savePresetMessage();
                                },
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Save Preset Message'),
                        ),
                      ),
                      SizedBox(
                        height: 52,
                        child: FilledButton.tonalIcon(
                          key: const Key('preview_voice_button'),
                          onPressed: (ctrl.isBusy || alarm.isRinging)
                              ? null
                              : () {
                                  ctrl.previewVoiceOnSpeaker();
                                },
                          icon: const Icon(Icons.volume_up),
                          label: const Text('Preview Female Voice'),
                        ),
                      ),
                      if (ctrl.isPlayingPreview && !alarm.isRinging)
                        SizedBox(
                          height: 52,
                          child: OutlinedButton.icon(
                            key: const Key('stop_preview_button'),
                            onPressed: ctrl.stopVoicePreview,
                            icon: const Icon(Icons.stop_circle_outlined),
                            label: const Text('Stop Preview'),
                          ),
                        ),
                    ],
                  ),

                  if (ctrl.statusBanner != null) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        key: const Key('status_banner_container'),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: ctrl.statusIsWarning
                              ? colorScheme.tertiaryContainer
                              : colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              ctrl.statusIsWarning
                                  ? Icons.wifi_off
                                  : Icons.verified_outlined,
                              color: ctrl.statusIsWarning
                                  ? colorScheme.onTertiaryContainer
                                  : colorScheme.onSecondaryContainer,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                ctrl.statusBanner!,
                                key: const Key('status_banner_text'),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: ctrl.statusIsWarning
                                      ? colorScheme.onTertiaryContainer
                                      : colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Saved Active Preset Summary
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ctrl.hasUnsavedChanges
                                ? 'Currently Saved Alarm Message (unsaved edits above)'
                                : 'Currently Saved Alarm Message',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            ctrl.savedMessage,
                            key: const Key('saved_message_summary_text'),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Optional Apple 5.1.2(i) & EU AI Act Art. 50 Consented Studio Neural Pre-Synthesis
                  ExpansionTile(
                    key: const Key('studio_neural_expansion_tile'),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: Text(
                      'Optional: Custom Text Studio Neural Voice (Kore) Pre-Cache',
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: Text(
                      '100% offline by default. Enable only if you wish to pre-cache '
                      'custom text with your own free-tier Gemini TTS API key.',
                      style: theme.textTheme.bodySmall,
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              key: const Key('cloud_neural_consent_switch'),
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Explicit Consent for Neural Voice Pre-Synthesis',
                              ),
                              subtitle: const Text(
                                'AI disclosure: When enabled, custom reminder text you '
                                'save is sent directly to Google Gemini TTS using your '
                                'key to cache a local 24 kHz Kore female WAV file for '
                                'offline alarm playback.',
                              ),
                              value: ctrl.cloudNeuralOptIn,
                              onChanged: alarm.isRinging
                                  ? null
                                  : ctrl.setCloudNeuralOptIn,
                            ),
                            if (ctrl.cloudNeuralOptIn) ...[
                              const SizedBox(height: 8),
                              TextField(
                                key: const Key('user_api_key_textfield'),
                                controller: _apiKeyTextController,
                                enabled: !alarm.isRinging,
                                obscureText: true,
                                enableSuggestions: false,
                                autocorrect: false,
                                onChanged: ctrl.setUserApiKey,
                                decoration: const InputDecoration(
                                  labelText:
                                      'Your Gemini Free-Tier API Key (stored locally only)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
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
