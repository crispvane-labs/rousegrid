import 'dart:ffi' as ffi;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Immutable cross-platform snapshot of whether OS Focus Mode (`iOS`/`iPadOS`)
/// or `'Do Not Disturb'` (`Android`, `macOS`, `Windows`, `Linux`, and other
/// devices/platforms) is currently active.
///
/// When [isActive] is `true`, Rousegrid enforces a strict zero-interruption
/// limit: alarms do NOT sound, do NOT vibrate, and show NO visual notification
/// pop-up.
class FocusDndStatus {
  const FocusDndStatus({
    required this.isActive,
    this.modeLabel = 'Do Not Disturb',
  });

  final bool isActive;
  final String modeLabel;

  /// Returns the canonical platform terminology for the active OS (`Focus Mode`
  /// on iOS, `Do Not Disturb` on Android/iPadOS/macOS/Windows/other platforms).
  static String defaultModeLabelForPlatform([TargetPlatform? platform]) {
    final target = platform ?? defaultTargetPlatform;
    switch (target) {
      case TargetPlatform.iOS:
        return 'Focus Mode';
      case TargetPlatform.android:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return 'Do Not Disturb';
    }
  }

  factory FocusDndStatus.fromNativeMap(
    Map<String, dynamic>? map, {
    TargetPlatform? platform,
  }) {
    final fallbackLabel = defaultModeLabelForPlatform(platform);
    if (map == null || map.isEmpty) {
      return FocusDndStatus(
        isActive: probeWindowsFocusAssistIfApplicable(),
        modeLabel: fallbackLabel,
      );
    }
    final active = (map['isActive'] as bool?) ?? false;
    final rawLabel = (map['modeLabel'] as String?)?.trim() ?? '';
    return FocusDndStatus(
      isActive: active,
      modeLabel: rawLabel.isNotEmpty ? rawLabel : fallbackLabel,
    );
  }

  /// Native Win32 `SHQueryUserNotificationState` (`shell32.dll`) probe used on
  /// Windows desktops/tablets when Focus Assist / Do Not Disturb / Quiet Hours
  /// is turned on (`state != QUNS_ACCEPTS_NOTIFICATIONS` `5`).
  static bool probeWindowsFocusAssistIfApplicable() {
    if (kIsWeb || !Platform.isWindows) return false;
    ffi.Pointer<ffi.Int32>? statePtr;
    try {
      final shell32 = ffi.DynamicLibrary.open('shell32.dll');
      final shQuery = shell32.lookupFunction<
        ffi.Int32 Function(ffi.Pointer<ffi.Int32>),
        int Function(ffi.Pointer<ffi.Int32>)
      >('SHQueryUserNotificationState');
      // Allocate a single 4-byte stack-equivalent buffer via DynamicLibrary
      // msvcrt malloc/free so zero external ffi package is required.
      final msvcrt = ffi.DynamicLibrary.open('msvcrt.dll');
      final mallocFn = msvcrt.lookupFunction<
        ffi.Pointer<ffi.Void> Function(ffi.IntPtr),
        ffi.Pointer<ffi.Void> Function(int)
      >('malloc');
      final freeFn = msvcrt.lookupFunction<
        ffi.Void Function(ffi.Pointer<ffi.Void>),
        void Function(ffi.Pointer<ffi.Void>)
      >('free');
      final rawPtr = mallocFn(4);
      if (rawPtr.address == 0) return false;
      statePtr = rawPtr.cast<ffi.Int32>();
      try {
        final hr = shQuery(statePtr);
        if (hr != 0) return false;
        final quns = statePtr.value;
        // QUNS_ACCEPTS_NOTIFICATIONS == 5; states 2, 3, 4, 6 indicate
        // Busy / Fullscreen / Presentation / Quiet Hours (Do Not Disturb).
        return quns == 2 || quns == 3 || quns == 4 || quns == 6;
      } finally {
        freeFn(rawPtr);
      }
    } catch (_) {
      return false;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FocusDndStatus &&
          other.isActive == isActive &&
          other.modeLabel == modeLabel;

  @override
  int get hashCode => Object.hash(isActive, modeLabel);
}
