import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../alarm/alarm_output_mode.dart';
import '../../alarm/alarm_schedule_coordinator.dart';
import '../../alarm/alarm_sequencer_controller.dart';
import '../../alarm/alert_time_limit_model.dart';
import '../../alarm/daily_alarm_schedule_model.dart';
import '../../shortcuts/shortcut_keys_model.dart';
import '../calendar_alarm/edit_calendar_event_sheet.dart';
import '../settings/rousegrid_settings_screen.dart';
import '../time_limit/max_time_limit_number_pad_dialog.dart';
import '../../theme/keyboard_dismiss_helper.dart';
import '../../theme/rousegrid_monochrome_theme.dart';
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

class _PresetMessageScreenState extends State<PresetMessageScreen>
    with WidgetsBindingObserver {
  late final FocusNode _stopAlarmFocusNode;
  final GlobalKey _inlineEditAlarmKey = GlobalKey();
  late final RousegridInlineEditAlarmCommandBus _editAlarmCommandBus;
  late final AlarmSequencerController _alarmController;
  late final bool _ownsAlarmController;
  late final AlarmScheduleCoordinator _scheduleCoordinator;
  late final bool _ownsScheduleCoordinator;
  bool _wasAlarmRinging = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _stopAlarmFocusNode = FocusNode(debugLabel: 'stop_alarm_button');
    _editAlarmCommandBus = RousegridInlineEditAlarmCommandBus();
    HardwareKeyboard.instance.addHandler(_handleHardwareKeyEvent);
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
    _wasAlarmRinging = _alarmController.isRinging;
    widget.controller.addListener(_syncFromController);
    _alarmController.addListener(_onAlarmStateChanged);
    _scheduleCoordinator.addListener(_onAlarmStateChanged);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleCoordinator.handleAppResumed();
      unawaited(widget.controller.refreshDeviceVolumeLevel());
      unawaited(widget.controller.refreshDeviceTimeZoneInfo());
      unawaited(widget.controller.refreshFocusOrDndStatus());
      unawaited(widget.controller.refreshArmedSchedulePermissionStatus());
      unawaited(widget.controller.syncMarkdownPresetNow());
    }
  }

  void _onAlarmStateChanged() {
    final nowRinging = _alarmController.isRinging;
    if (!_wasAlarmRinging && nowRinging) {
      RousegridKeyboardDismiss.hide();
      widget.controller.clearButtonTapped('stop_alarm_button');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _alarmController.isRinging) {
          _stopAlarmFocusNode.requestFocus();
        }
      });
    }
    _wasAlarmRinging = nowRinging;
    if (mounted) {
      setState(() {});
    }
  }

  void _syncFromController() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_syncFromController);
    _alarmController.removeListener(_onAlarmStateChanged);
    _scheduleCoordinator.removeListener(_onAlarmStateChanged);
    if (_ownsScheduleCoordinator) {
      _scheduleCoordinator.dispose();
    }
    if (_ownsAlarmController) {
      _alarmController.dispose();
    }
    HardwareKeyboard.instance.removeHandler(_handleHardwareKeyEvent);
    _editAlarmCommandBus.dispose();
    _stopAlarmFocusNode.dispose();
    super.dispose();
  }

  bool _handleHardwareKeyEvent(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;

    final bindings = widget.controller.shortcutBindings;
    if (bindings.isEmpty) return false;

    final primaryFocus = FocusManager.instance.primaryFocus;
    final isEditingText =
        primaryFocus?.context?.widget is EditableText ||
        (primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() !=
            null);

    final hw = HardwareKeyboard.instance;
    final matched = bindings.matchKeyEvent(
      event,
      isControlPressed: hw.isControlPressed,
      isMetaPressed: hw.isMetaPressed,
      isAltPressed: hw.isAltPressed,
      isShiftPressed: hw.isShiftPressed,
      isEditingText: isEditingText,
    );
    if (matched == null) return false;

    _executeShortcutAction(matched);
    return true;
  }

  void _executeShortcutAction(RousegridShortcutAction action) {
    final ctrl = widget.controller;
    if (action == RousegridShortcutAction.stopRingingAlarm) {
      if (_alarmController.isRinging) {
        _alarmController.stopAlarm();
      }
      return;
    }
    if (_alarmController.isRinging) return;

    switch (action) {
      case RousegridShortcutAction.openSettings:
        ctrl.markButtonTapped('menu_bar_settings_button');
        RousegridKeyboardDismiss.hide(context);
        unawaited(
          openRousegridSettingsScreen(
            context: context,
            controller: ctrl,
            isAlarmRingingGetter: () => _alarmController.isRinging,
            onRequestClearLocalData: (settingsContext) =>
                _confirmAndClearLocalData(dialogHostContext: settingsContext),
          ),
        );
        return;
      case RousegridShortcutAction.openTimeZoneSyncDialog:
        unawaited(_showRegionTimeZoneDstSyncDialog());
        return;
      case RousegridShortcutAction.openMaxAlertTimeLimit:
        unawaited(() async {
          final chosen = await showMaxTimeLimitNumberPadDialog(
            context: context,
            initialMinutes: ctrl.maxAlertMinutes,
          );
          if (chosen != null) {
            await ctrl.setMaxAlertMinutes(chosen);
          }
        }());
        return;
      case RousegridShortcutAction.syncMarkdownNow:
        unawaited(ctrl.syncMarkdownPresetNow(triggeredByUserTap: true));
        return;
      case RousegridShortcutAction.toggleLightDarkMode:
        final next = ctrl.themeModeName == 'dark' ? 'light' : 'dark';
        unawaited(ctrl.setThemeModeName(next));
        return;
      case RousegridShortcutAction.stopRingingAlarm:
        return;
      case RousegridShortcutAction.addArchivedPreset:
      case RousegridShortcutAction.toggleArchivedPresets:
      case RousegridShortcutAction.selectAlertNoAlert:
      case RousegridShortcutAction.selectAlertAudibleOnly:
      case RousegridShortcutAction.selectAlertAudibleAndVibration:
      case RousegridShortcutAction.selectAlertVibrationOnly:
      case RousegridShortcutAction.deleteAlarm:
      case RousegridShortcutAction.focusAlarmTitle:
      case RousegridShortcutAction.openRegionTimeZone:
      case RousegridShortcutAction.saveAlarm:
      case RousegridShortcutAction.openStartDatePicker:
      case RousegridShortcutAction.openStartTimePicker:
      case RousegridShortcutAction.addPresetMessage:
      case RousegridShortcutAction.clearPresetText:
      case RousegridShortcutAction.focusPresetMessage:
      case RousegridShortcutAction.saveActivePreset:
      case RousegridShortcutAction.focusPresetSearch:
      case RousegridShortcutAction.setActivePreset:
      case RousegridShortcutAction.toggleSearchOperators:
        _editAlarmCommandBus.dispatch(action);
        return;
    }
  }

  Future<void> _confirmAndClearLocalData({
    BuildContext? dialogHostContext,
  }) async {
    final hostContext = dialogHostContext ?? context;
    RousegridKeyboardDismiss.hide(hostContext);
    final confirmed = await showDialog<bool>(
      context: hostContext,
      builder: (dialogContext) {
        String? tappedAction;
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isLight = Theme.of(ctx).brightness == Brightness.light;
            return AlertDialog(
              key: const Key('confirm_clear_local_data_dialog'),
              title: const Text('Clear Cached Audio & Reset Local Data?'),
              content: const Text(
                'This deletes any cached neural voice WAV files, removes any stored '
                'API key from your device Keychain/Keystore, cancels armed daily '
                'alarms, and restores Rousegrid’s default reminder settings.',
              ),
              actions: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: TextButton(
                    key: const Key('cancel_clear_local_data_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: tappedAction == 'cancel',
                    ),
                    onPressed: () {
                      setDialogState(() => tappedAction = 'cancel');
                      Navigator.of(dialogContext).pop(false);
                    },
                    child: const Text('Cancel'),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton(
                    key: const Key('confirm_clear_local_data_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: tappedAction == 'confirm',
                    ),
                    onPressed: () {
                      setDialogState(() => tappedAction = 'confirm');
                      Navigator.of(dialogContext).pop(true);
                    },
                    child: const Text('Clear & Reset'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    if (confirmed == true && mounted) {
      await widget.controller.clearCachedAudioAndResetLocalData();
    }
    if (mounted) {
      RousegridKeyboardDismiss.hide(context);
    }
  }

  void _scrollToInlineEditAlarm() {
    RousegridKeyboardDismiss.hide(context);
    final ctx = _inlineEditAlarmKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _showRegionTimeZoneDstSyncDialog() async {
    RousegridKeyboardDismiss.hide(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final dialogTheme = Theme.of(context);
            final dialogScheme = dialogTheme.colorScheme;
            final dialogIsLight = dialogTheme.brightness == Brightness.light;
            final tzInfo = widget.controller.deviceTimeZoneInfo;
            return AlertDialog(
              key: const Key('region_timezone_dst_sync_dialog'),
              title: const Text('Region, Time Zone & Daylight Saving Sync'),
              content: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: dialogScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: dialogScheme.outline, width: 1.0),
                ),
                child: Text(
                  tzInfo.diemleafSyncSummary,
                  key: const Key('region_timezone_dst_sync_summary_text'),
                  style: dialogTheme.textTheme.bodyMedium?.copyWith(
                    color: dialogScheme.onSurface,
                  ),
                ),
              ),
              actions: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: const Key('sync_timezone_dst_now_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: dialogIsLight,
                      isTapped: widget.controller.isButtonTapped(
                        'sync_timezone_dst_now_button',
                      ),
                    ),
                    onPressed: () {
                      widget.controller.markButtonTapped(
                        'sync_timezone_dst_now_button',
                      );
                      widget.controller.syncRegionTimeZoneAndDstNow();
                    },
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Sync Now'),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton(
                    key: const Key('close_timezone_dst_dialog_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: dialogIsLight,
                      isTapped: widget.controller.isButtonTapped(
                        'close_timezone_dst_dialog_button',
                      ),
                    ),
                    onPressed: () {
                      widget.controller.markButtonTapped(
                        'close_timezone_dst_dialog_button',
                      );
                      Navigator.of(dialogContext).pop();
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
  }

  Widget _buildAlarmSequencerCard(ThemeData theme, ColorScheme colorScheme) {
    final alarm = _alarmController;
    final ctrl = widget.controller;

    if (alarm.isRinging) {
      return Card(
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
                    child: Semantics(
                      liveRegion: true,
                      container: true,
                      header: true,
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
                    border: Border.all(color: colorScheme.outline, width: 1.0),
                  ),
                  child: Text(
                    alarm.activeAlarmMessage,
                    key: const Key('active_alarm_spoken_message_text'),
                    textDirection: alarm.activeAlarmLanguage.isRtl
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                alarm.activeOutputMode == AlarmOutputMode.audibleAndVibration
                    ? 'Mode: ${alarm.activeOutputMode.title} · '
                        'Voice: ${alarm.activeAlarmLanguage.badgeLabel} · '
                        'Vibration pulses: ${alarm.vibrationPulseCount}'
                    : alarm.activeOutputMode.playsAudio
                        ? 'Mode: ${alarm.activeOutputMode.title} · '
                            'Voice: ${alarm.activeAlarmLanguage.badgeLabel}'
                        : 'Mode: Vibration Only (0 dB Silent Speaker) · '
                            'Vibration pulses: ${alarm.vibrationPulseCount}',
                key: const Key('active_alarm_output_mode_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onErrorContainer,
                ),
              ),
              if (alarm.activeOutputMode.playsAudio) ...[
                const SizedBox(height: 4),
                Text(
                  ctrl.deviceVolumePercent == 0
                      ? 'Audio volume: 0% (muted — press phone Volume Up button to hear audio)'
                      : 'Audio volume: ${ctrl.deviceVolumePercent}% '
                          '(synced with phone volume buttons)',
                  key: const Key('active_alarm_synced_volume_text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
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
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: FilledButton.icon(
                  key: const Key('stop_alarm_button'),
                  focusNode: _stopAlarmFocusNode,
                  autofocus: true,
                  style: ctrl.isButtonTapped('stop_alarm_button')
                      ? RousegridMonochromeTheme.tappedAwareButtonStyle(
                          isLight: theme.brightness == Brightness.light,
                          isTapped: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          textStyle: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      : ButtonStyle(
                          backgroundColor: WidgetStatePropertyAll<Color>(
                            colorScheme.error,
                          ),
                          foregroundColor: WidgetStatePropertyAll<Color>(
                            colorScheme.onError,
                          ),
                          iconColor: WidgetStatePropertyAll<Color>(
                            colorScheme.onError,
                          ),
                          side: WidgetStateProperty.resolveWith<BorderSide>((
                            states,
                          ) {
                            if (states.contains(WidgetState.pressed) ||
                                states.contains(WidgetState.focused)) {
                              return BorderSide(
                                color: colorScheme.onSurface,
                                width: 2.0,
                              );
                            }
                            return BorderSide(
                              color: colorScheme.outline,
                              width: 1.5,
                            );
                          }),
                          shape: WidgetStatePropertyAll<OutlinedBorder>(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          textStyle: WidgetStatePropertyAll<TextStyle?>(
                            theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                  onPressed: () {
                    ctrl.markButtonTapped('stop_alarm_button');
                    alarm.stopAlarm();
                  },
                  icon: const Icon(Icons.stop_circle, size: 28),
                  label: const Text('STOP ALARM'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final alarm = _alarmController;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final settingsTapped = ctrl.isButtonTapped('menu_bar_settings_button');
    final tzBadgeTapped = ctrl.isButtonTapped('scheduled_timezone_badge');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rousegrid'),
        centerTitle: false,
        actions: [
          // Unified single Diemleaf 'Settings' button integrating Help & Settings
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Semantics(
              button: true,
              selected: settingsTapped,
              label: 'Settings',
              child: Material(
                color: settingsTapped
                    ? colorScheme.onSurface
                    : colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: settingsTapped
                        ? colorScheme.surface
                        : colorScheme.outline,
                    width: settingsTapped ? 1.5 : 1.0,
                  ),
                ),
                child: InkWell(
                  key: const Key('menu_bar_settings_button'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    ctrl.markButtonTapped('menu_bar_settings_button');
                    RousegridKeyboardDismiss.hide(context);
                    await openRousegridSettingsScreen(
                      context: context,
                      controller: ctrl,
                      isAlarmRingingGetter: () => _alarmController.isRinging,
                      onRequestClearLocalData: (settingsContext) =>
                          _confirmAndClearLocalData(
                            dialogHostContext: settingsContext,
                          ),
                    );
                    if (mounted) {
                      RousegridKeyboardDismiss.hide();
                    }
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 56,
                      minHeight: 48,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Center(
                        child: Text(
                          'Settings',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: settingsTapped
                                ? colorScheme.surface
                                : colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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
      body: GestureDetector(
        key: const Key('homescreen_keyboard_dismiss_detector'),
        behavior: HitTestBehavior.translucent,
        onTap: () => RousegridKeyboardDismiss.hide(context),
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!alarm.isRinging) ...[
                    Semantics(
                      header: true,
                      child: Text(
                        'Wake-Up Spoken Reminder',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Type a message that Rousegrid will speak aloud '
                      'through your device\'s speakers when morning brain fog hits.',
                      key: const Key('wakeup_header_helper_text'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Active Ringing High-Contrast STOP Card (only visible while a scheduled alarm rings)
                  if (alarm.isRinging) ...[
                    _buildAlarmSequencerCard(theme, colorScheme),
                    const SizedBox(height: 14),
                  ],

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
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    'Daily Wake-Up Alarm',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (ctrl.dailySchedule.effectiveTitle !=
                              DailyAlarmSchedule.defaultTitle) ...[
                            const SizedBox(height: 2),
                            Text(
                              ctrl.dailySchedule.effectiveTitle,
                              key: const Key(
                                'scheduled_event_custom_title_text',
                              ),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Semantics(
                              button: !alarm.isRinging,
                              label:
                                  'Next alarm date: '
                                  '${_scheduleCoordinator.nextAlarmDateLabel}',
                              child: InkWell(
                                key: const Key('scheduled_date_tap_target'),
                                borderRadius: BorderRadius.circular(6),
                                onTap: alarm.isRinging
                                    ? null
                                    : _scrollToInlineEditAlarm,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    _scheduleCoordinator.nextAlarmDateLabel,
                                    key: const Key(
                                      'scheduled_date_display_text',
                                    ),
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          color: colorScheme.onSurface,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          LayoutBuilder(
                            builder: (context, timeRowConstraints) {
                              final textScale = MediaQuery.textScalerOf(
                                context,
                              ).scale(1.0);
                              final timeWidget = InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: alarm.isRinging
                                    ? null
                                    : _scrollToInlineEditAlarm,
                                child: Text(
                                  ctrl.dailySchedule.combinedTimeLabel,
                                  key: const Key(
                                    'scheduled_time_display_text',
                                  ),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              );
                              final timezoneBadge = Semantics(
                                button: true,
                                selected: tzBadgeTapped,
                                label:
                                    'Active alarm time zone: '
                                    '${ctrl.deviceTimeZoneInfo.compactBadgeLabel}. '
                                    'Tap for Region, Time Zone & Daylight Saving Sync.',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    ctrl.markButtonTapped(
                                      'scheduled_timezone_badge',
                                    );
                                    _showRegionTimeZoneDstSyncDialog();
                                  },
                                  child: Container(
                                    key: const Key('scheduled_timezone_badge'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tzBadgeTapped
                                          ? colorScheme.onSurface
                                          : colorScheme.surface,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: tzBadgeTapped
                                            ? colorScheme.surface
                                            : colorScheme.outline,
                                        width: tzBadgeTapped ? 1.5 : 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.public,
                                          size: 14,
                                          color: tzBadgeTapped
                                              ? colorScheme.surface
                                              : colorScheme.onSurface,
                                        ),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            ctrl
                                                .deviceTimeZoneInfo
                                                .compactBadgeLabel,
                                            key: const Key(
                                              'scheduled_timezone_display_text',
                                            ),
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: tzBadgeTapped
                                                      ? colorScheme.surface
                                                      : colorScheme.onSurface,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );

                              final useStackedWrap =
                                  timeRowConstraints.maxWidth < 340 ||
                                  textScale > 1.4;
                              if (useStackedWrap) {
                                return Wrap(
                                  spacing: 10,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [timeWidget, timezoneBadge],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  timeWidget,
                                  const SizedBox(width: 10),
                                  Flexible(child: timezoneBadge),
                                ],
                              );
                            },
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
                          const SizedBox(height: 4),
                          Text(
                            'Region, Time Zone & Daylight Saving Sync: '
                            '${ctrl.deviceTimeZoneInfo.dstStatusLabel}',
                            key: const Key('timezone_dst_sync_status_text'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ctrl.focusDndStatus.isActive
                                ? 'Focus / Do Not Disturb Limit: '
                                      '${ctrl.focusDndStatus.modeLabel} is ON — '
                                      'alarm will not sound, will not vibrate, '
                                      'and shows no notification pop-up'
                                : 'Focus / Do Not Disturb Limit: '
                                      'Muted automatically (no sound, vibration, '
                                      'or pop-up) if Focus Mode or Do Not Disturb is ON',
                            key: const Key('focus_dnd_limit_status_text'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: ctrl.focusDndStatus.isActive
                                  ? colorScheme.onSurface
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: ctrl.focusDndStatus.isActive
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          if (ctrl.osSchedulePermissionDenied) ...[
                            const SizedBox(height: 8),
                            Text(
                              'OS background notification/alarm permission is '
                              'turned off. Tap below to grant Alarms & '
                              'Notifications so wake-up alerts also trigger '
                              'over the lock screen while backgrounded.',
                              key: const Key('os_schedule_permission_warning'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: OutlinedButton.icon(
                                  key: const Key(
                                    'open_alarm_permission_settings_button',
                                  ),
                                  style:
                                      RousegridMonochromeTheme.tappedAwareButtonStyle(
                                        isLight: isLight,
                                        isTapped: ctrl.isButtonTapped(
                                          'open_alarm_permission_settings_button',
                                        ),
                                      ),
                                  onPressed: alarm.isRinging
                                      ? null
                                      : () {
                                          ctrl.markButtonTapped(
                                            'open_alarm_permission_settings_button',
                                          );
                                          ctrl.openOsAlarmPermissionSettings();
                                        },
                                  icon: const Icon(Icons.open_in_new, size: 18),
                                  label: const Text(
                                    'Open Alarm Permission Settings',
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (!alarm.isRinging) ...[
                            const Divider(height: 28),
                            DiemleafInlineEditAlarmPanel(
                              key: _inlineEditAlarmKey,
                              presetController: ctrl,
                              isRinging: alarm.isRinging,
                              commandBus: _editAlarmCommandBus,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (ctrl.statusBanner != null) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        key: const Key('status_banner_container'),
                        padding: const EdgeInsets.all(14),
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
                              color: ctrl.statusIsWarning
                                  ? colorScheme.error
                                  : colorScheme.onSurface,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                ctrl.statusBanner!,
                                key: const Key('status_banner_text'),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: ctrl.statusIsWarning
                                      ? colorScheme.error
                                      : colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
