/// Three user-selectable alarm output modes for Feature 4:
/// 1. Audible Only
/// 2. Audible + Vibration
/// 3. Vibration Only
enum AlarmOutputMode {
  audibleOnly,
  audibleAndVibration,
  vibrationOnly;

  static AlarmOutputMode fromStorage(String? raw) {
    switch (raw) {
      case 'audible_and_vibration':
        return AlarmOutputMode.audibleAndVibration;
      case 'vibration_only':
        return AlarmOutputMode.vibrationOnly;
      case 'audible_only':
      default:
        return AlarmOutputMode.audibleOnly;
    }
  }

  String get storageValue {
    switch (this) {
      case AlarmOutputMode.audibleOnly:
        return 'audible_only';
      case AlarmOutputMode.audibleAndVibration:
        return 'audible_and_vibration';
      case AlarmOutputMode.vibrationOnly:
        return 'vibration_only';
    }
  }

  bool get playsAudio =>
      this == AlarmOutputMode.audibleOnly ||
      this == AlarmOutputMode.audibleAndVibration;

  bool get triggersVibration =>
      this == AlarmOutputMode.audibleAndVibration ||
      this == AlarmOutputMode.vibrationOnly;

  String get title {
    switch (this) {
      case AlarmOutputMode.audibleOnly:
        return 'Audible Only';
      case AlarmOutputMode.audibleAndVibration:
        return 'Audible + Vibration';
      case AlarmOutputMode.vibrationOnly:
        return 'Vibration Only';
    }
  }

  String get description {
    switch (this) {
      case AlarmOutputMode.audibleOnly:
        return 'Sounds audibly via speaker only (no vibration).';
      case AlarmOutputMode.audibleAndVibration:
        return 'Sounds both audibly via speaker and with vibration pulses.';
      case AlarmOutputMode.vibrationOnly:
        return 'Sounds via silent vibration only (0 dB speaker audio).';
    }
  }
}
