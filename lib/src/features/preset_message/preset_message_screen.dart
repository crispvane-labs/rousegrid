import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../alarm/alarm_output_mode.dart';
import '../../alarm/alarm_schedule_coordinator.dart';
import '../../alarm/alarm_sequencer_controller.dart';
import '../../alarm/alert_time_limit_model.dart';
import '../../alarm/daily_alarm_schedule_model.dart';
import '../../interop/preset_markdown_codec.dart';
import '../../voice/language_detector.dart';
import '../calendar_alarm/edit_calendar_event_sheet.dart';
import '../settings/rousegrid_settings_screen.dart';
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
  late final TextEditingController _apiKeyTextController;
  late final FocusNode _stopAlarmFocusNode;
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
    if (_apiKeyTextController.text != widget.controller.userApiKey) {
      _apiKeyTextController.text = widget.controller.userApiKey;
    }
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
    _stopAlarmFocusNode.dispose();
    _apiKeyTextController.dispose();
    super.dispose();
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

  Future<void> _openEditCalendarEventAlarmSheet() async {
    RousegridKeyboardDismiss.hide(context);
    final ctrl = widget.controller;
    final initialChoice = DiemleafAlarmAlertChoice.fromAlarmState(
      isEnabled: ctrl.dailySchedule.isEnabled,
      outputMode: ctrl.alarmOutputMode,
    );
    final result = await showDiemleafEditCalendarEventSheet(
      context: context,
      presetController: ctrl,
      initialSchedule: ctrl.dailySchedule,
      initialAlertChoice: initialChoice,
      deviceTimeZoneInfo: ctrl.deviceTimeZoneInfo,
      allKnownTags: ctrl.allKnownAlarmAndPresetTags,
    );
    if (mounted) {
      RousegridKeyboardDismiss.hide(context);
    }
    if (result == null || !mounted) return;
    if (result.deleted) {
      await ctrl.deleteCalendarEventAlarmConfig();
    } else if (result.schedule != null && result.alertChoice != null) {
      await ctrl.applyCalendarEventAlarmConfig(
        schedule: result.schedule!,
        alertChoice: result.alertChoice!,
        recognizedDurationMinutes: result.recognizedDurationMinutes,
      );
    }
  }

  Widget _buildMarkdownNotesLiveSyncCard(
    ThemeData theme,
    ColorScheme colorScheme,
    PresetMessageController ctrl,
    bool isRinging,
  ) {
    final sync = ctrl.markdownSyncStatus;
    final isLight = theme.brightness == Brightness.light;
    return Card(
      key: const Key('markdown_live_sync_card'),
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
            Row(
              children: [
                Icon(Icons.folder_outlined, color: colorScheme.onSurface),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Markdown Notes Folder & Live Sync',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Folder: ${sync.activeFolderLabel}',
              key: const Key('markdown_active_folder_text'),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Single-instance file: ${PresetMarkdownCodec.canonicalFileName} '
              '(${ctrl.savedMessages.length} '
              '${ctrl.savedMessages.length == 1 ? 'message' : 'messages'})\n'
              'Bidirectional live sync active '
              '(${sync.pollIntervalMs} ms / < 1s polling'
              '${sync.lastPollMicros > 0 ? ' · ${sync.lastPollMicros} µs check' : ''}) '
              '— saves to your default device Documents folder or user-selected '
              'Google Drive, OneDrive, Dropbox, or iCloud Drive folder without duplicating.',
              key: const Key('markdown_sync_details_text'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (sync.warningMessage != null &&
                sync.warningMessage!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                sync.warningMessage!,
                key: const Key('markdown_sync_warning_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: const Key('markdown_choose_folder_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: ctrl.isButtonTapped(
                        'markdown_choose_folder_button',
                      ),
                    ),
                    onPressed: isRinging
                        ? null
                        : () {
                            ctrl.markButtonTapped(
                              'markdown_choose_folder_button',
                            );
                            ctrl.chooseMarkdownSyncFolder();
                          },
                    icon: const Icon(
                      Icons.drive_folder_upload_outlined,
                      size: 18,
                    ),
                    label: const Text('Choose Folder'),
                  ),
                ),
                if (sync.isCustomFolder)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('markdown_reset_folder_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: ctrl.isButtonTapped(
                          'markdown_reset_folder_button',
                        ),
                      ),
                      onPressed: isRinging
                          ? null
                          : () {
                              ctrl.markButtonTapped(
                                'markdown_reset_folder_button',
                              );
                              ctrl.resetMarkdownSyncFolderToDefault();
                            },
                      icon: const Icon(Icons.restore_outlined, size: 18),
                      label: const Text('Reset to Local Default'),
                    ),
                  ),
                Semantics(
                  button: true,
                  selected: ctrl.isMarkdownSyncNowTapped,
                  label: 'Sync Now',
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('markdown_sync_now_button'),
                      style: RousegridMonochromeTheme.markdownSyncNowButtonStyle(
                        isLight: theme.brightness == Brightness.light,
                        isTappedActive: ctrl.isMarkdownSyncNowTapped,
                      ),
                      onPressed: isRinging
                          ? null
                          : () {
                              ctrl.syncMarkdownPresetNow(
                                triggeredByUserTap: true,
                              );
                            },
                      icon: const Icon(Icons.sync, size: 18),
                      label: const Text('Sync Now'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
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

    return Card(
      key: const Key('idle_alarm_sequencer_card'),
      elevation: 0,
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outline, width: 1.0),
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
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Wake-Up Alarm Audio Loop',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Rings 2 non-verbal alarm sounds twice, then 2-second silence '
              'pause, then speaks your saved preset message aloud on a '
              'continuous loop, with a 2-second silence pause, then rings 2 '
              'non-verbal alarm sounds twice, then 2-second silence pause, '
              'then speaks your saved preset message aloud on a continuous '
              'loop, with a 2-second silence pause, then rings 2 non-verbal '
              'alarm sounds twice; repeat cycle until you stop it.',
              key: const Key('alarm_sequence_description_text'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  ctrl.deviceVolumePercent == 0
                      ? Icons.volume_off_outlined
                      : Icons.volume_up_outlined,
                  size: 18,
                  color: ctrl.deviceVolumePercent == 0 &&
                          ctrl.alarmOutputMode.playsAudio
                      ? colorScheme.error
                      : colorScheme.onSurface,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ctrl.deviceVolumePercent == 0 &&
                            ctrl.alarmOutputMode.playsAudio
                        ? 'Volume: Synced with phone volume (0% — muted; press Volume Up)'
                        : 'Volume: Synced with phone volume (${ctrl.deviceVolumePercent}%)',
                    key: const Key('synced_device_volume_text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: ctrl.deviceVolumePercent == 0 &&
                              ctrl.alarmOutputMode.playsAudio
                          ? colorScheme.error
                          : colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: FilledButton.icon(
                key: const Key('trigger_alarm_button'),
                style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                  isLight: theme.brightness == Brightness.light,
                  isTapped: ctrl.isButtonTapped('trigger_alarm_button'),
                ),
                onPressed: ctrl.isBusy
                    ? null
                    : () async {
                        ctrl.markButtonTapped('trigger_alarm_button');
                        RousegridKeyboardDismiss.hide(context);
                        // Save valid draft edits first if user typed without hitting Save;
                        // if draft is invalid, surface validation right on the alarm banner.
                        if (ctrl.hasUnsavedChanges) {
                          final ok = await ctrl.savePresetMessage();
                          if (!ok) return;
                        }
                        unawaited(
                          alarm.triggerAlarm(
                            presetMessage: ctrl.activeSavedMessage,
                            presetMessages: ctrl.activeAlarmMessages,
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
                        'Wake-Up Spoken Action Reminder',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Type the clear action message Rousegrid will speak aloud '
                      'through your phone’s speakers when morning brain fog hits.',
                      key: const Key('wakeup_header_helper_text'),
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
                                child: Row(
                                  children: [
                                    if (ctrl.dailySchedule.isPinned) ...[
                                      Container(
                                        key: const Key(
                                          'scheduled_event_pinned_badge',
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colorScheme.onSurface,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          border: Border.all(
                                            color: colorScheme.surface,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: Text(
                                          'Pinned',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colorScheme.surface,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Expanded(
                                      child: Semantics(
                                        header: true,
                                        child: Text(
                                          'Daily Wake-Up Alarm',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ],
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
                                    : _openEditCalendarEventAlarmSheet,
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
                                    : _openEditCalendarEventAlarmSheet,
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
                            'Schedule: ${ctrl.dailySchedule.repeatSummaryLabel}',
                            key: const Key('scheduled_repeat_summary_text'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (ctrl.dailySchedule.tags.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              ctrl.dailySchedule.tags
                                  .map((t) => '#$t')
                                  .join('  '),
                              key: const Key('scheduled_event_tags_text'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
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
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: OutlinedButton.icon(
                                  key: const Key('pick_wake_up_time_button'),
                                  style:
                                      RousegridMonochromeTheme.tappedAwareButtonStyle(
                                        isLight: isLight,
                                        isTapped: ctrl.isButtonTapped(
                                          'pick_wake_up_time_button',
                                        ),
                                      ),
                                  onPressed: alarm.isRinging
                                      ? null
                                      : () {
                                          ctrl.markButtonTapped(
                                            'pick_wake_up_time_button',
                                          );
                                          _openEditCalendarEventAlarmSheet();
                                        },
                                  icon: const Icon(Icons.edit_calendar_outlined),
                                  label: const Text('Edit Alarm'),
                                ),
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: FilledButton.tonalIcon(
                                  key: const Key('quick_arm_next_minute_button'),
                                  style:
                                      RousegridMonochromeTheme.tappedAwareButtonStyle(
                                        isLight: isLight,
                                        isTapped: ctrl.isButtonTapped(
                                          'quick_arm_next_minute_button',
                                        ),
                                      ),
                                  onPressed: alarm.isRinging
                                      ? null
                                      : () {
                                          ctrl.markButtonTapped(
                                            'quick_arm_next_minute_button',
                                          );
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
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    'Alarm Output Mode: '
                                    '${ctrl.alarmOutputMode.title}',
                                    key: const Key(
                                      'configured_output_mode_label',
                                    ),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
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
                              child: _MonochromeSelectableModeTile(
                                tileKey: Key(
                                  'output_mode_${mode.storageValue}',
                                ),
                                mode: mode,
                                selected: ctrl.alarmOutputMode == mode,
                                enabled: !alarm.isRinging,
                                onSelect: () {
                                  ctrl.setAlarmOutputMode(mode);
                                },
                              ),
                            ),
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

                  const SizedBox(height: 16),

                  // Saved Active Preset Summary (edit presets via Edit Alarm)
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
                            ctrl.savedMessages.length > 1
                                ? 'Currently Active Alarm Message (${ctrl.savedMessages.length - 1} archived)'
                                : 'Currently Active Alarm Message',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            ctrl.savedMessage,
                            key: const Key('saved_message_summary_text'),
                            textDirection:
                                LanguageDetector.detect(ctrl.savedMessage).isRtl
                                    ? TextDirection.rtl
                                    : TextDirection.ltr,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Feature 13: Diemleaf 'Markdown Notes Folder & Live Sync'
                  _buildMarkdownNotesLiveSyncCard(
                    theme,
                    colorScheme,
                    ctrl,
                    alarm.isRinging,
                  ),

                  const SizedBox(height: 16),

                  // Optional Apple 5.1.2(i) & EU AI Act Art. 50 Consented Studio Neural Pre-Synthesis
                  ExpansionTile(
                    key: const Key('studio_neural_expansion_tile'),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                    onExpansionChanged: (expanded) {
                      if (!expanded) {
                        RousegridKeyboardDismiss.hide(context);
                      }
                    },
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
                                  : (enabled) {
                                      if (!enabled) {
                                        RousegridKeyboardDismiss.hide(context);
                                      }
                                      ctrl.setCloudNeuralOptIn(enabled);
                                    },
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
                                textInputAction: TextInputAction.done,
                                onTapOutside:
                                    RousegridKeyboardDismiss.onTextFieldTapOutside,
                                onEditingComplete: () =>
                                    RousegridKeyboardDismiss.hide(context),
                                onChanged: ctrl.updateUserApiKeyDebounced,
                                decoration: const InputDecoration(
                                  labelText:
                                      'Your Gemini Free-Tier API Key (stored in device Keychain/Keystore)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: OutlinedButton.icon(
                                  key: const Key(
                                    'clear_cached_audio_inline_button',
                                  ),
                                  style:
                                      RousegridMonochromeTheme.tappedAwareButtonStyle(
                                        isLight: isLight,
                                        isTapped: ctrl.isButtonTapped(
                                          'clear_cached_audio_inline_button',
                                        ),
                                      ),
                                  onPressed: alarm.isRinging
                                      ? null
                                      : () {
                                          ctrl.markButtonTapped(
                                            'clear_cached_audio_inline_button',
                                          );
                                          _confirmAndClearLocalData();
                                        },
                                  icon: const Icon(Icons.delete_sweep_outlined),
                                  label: const Text(
                                    'Clear Cached Audio & Reset Local Data',
                                  ),
                                ),
                              ),
                            ),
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
      ),
    );
  }
}

class _MonochromeSelectableModeTile extends StatefulWidget {
  const _MonochromeSelectableModeTile({
    required this.tileKey,
    required this.mode,
    required this.selected,
    required this.enabled,
    required this.onSelect,
  });

  final Key tileKey;
  final AlarmOutputMode mode;
  final bool selected;
  final bool enabled;
  final VoidCallback onSelect;

  @override
  State<_MonochromeSelectableModeTile> createState() =>
      _MonochromeSelectableModeTileState();
}

class _MonochromeSelectableModeTileState
    extends State<_MonochromeSelectableModeTile> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final states = <WidgetState>{
      if (widget.selected) WidgetState.selected,
      if (_isPressed) WidgetState.pressed,
      if (!widget.enabled) WidgetState.disabled,
    };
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

    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: widget.selected,
      label: '${widget.mode.title}. ${widget.mode.description}',
      excludeSemantics: true,
      child: InkWell(
        key: widget.tileKey,
        borderRadius: BorderRadius.circular(10),
        onHighlightChanged: widget.enabled
            ? (highlighted) {
                if (_isPressed != highlighted) {
                  setState(() {
                    _isPressed = highlighted;
                  });
                }
              }
            : null,
        onTap: widget.enabled ? widget.onSelect : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
              border: Border.fromBorderSide(side),
            ),
            child: Row(
              children: [
                Icon(
                  widget.selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: fg,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.mode.title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        widget.mode.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: fg,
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
    );
  }
}
