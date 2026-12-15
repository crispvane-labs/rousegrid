import AudioToolbox
import AVFoundation
import Flutter
import Security
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let voiceBridge = RousegridIosVoiceBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "RousegridVoiceBridge") {
      let channel = FlutterMethodChannel(
        name: "com.crispvanelabs.rousegrid/voice",
        binaryMessenger: registrar.messenger()
      )
      voiceBridge.attach(to: channel)
    }
  }
}

final class RousegridIosVoiceBridge: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
  private var audioPlayer: AVAudioPlayer?
  private weak var activeUtterance: AVSpeechUtterance?
  private let speechSynthesizer = AVSpeechSynthesizer()
  private var pendingPlaybackCompletion: FlutterResult?
  private var fallbackSecrets: [String: String] = [:]
  private static let keychainService = "com.crispvanelabs.rousegrid"
  private static let maxWavBytes = 10 * 1024 * 1024
  private static let cacheFilenamePattern = "^kore_[A-Za-z0-9_-]+_[0-9a-f]{16}\\.wav$"

  private static let knownFemaleVoiceTokens: [String] = [
    "tingting", "meijia", "sinji", "shanshan", "karen", "zoe", "ava",
    "allison", "samantha", "serena", "nicky", "kyoko", "o-ren", "yuna",
    "monica", "paulina", "amelie", "audrey", "anna", "helena", "damayanti",
    "kanya", "lekha", "milena", "linh", "laila",
  ]

  override init() {
    super.init()
    speechSynthesizer.delegate = self
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleAudioInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance()
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  @objc private func handleAudioInterruption(_ notification: Notification) {
    guard let info = notification.userInfo,
          let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: rawType) else {
      return
    }
    if type == .began {
      stopAllOutput()
    }
  }

  func attach(to channel: FlutterMethodChannel) {
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call: call, result: result)
    }
  }

  private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let waitForCompletion = (args["waitForCompletion"] as? Bool) ?? false

    switch call.method {
    case "loadString":
      guard let key = args["key"] as? String, isAllowedStorageKey(key) else {
        result(nil)
        return
      }
      result(UserDefaults.standard.string(forKey: key))

    case "saveString":
      guard let key = args["key"] as? String, isAllowedStorageKey(key),
            let value = args["value"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Invalid or disallowed storage key", details: nil))
        return
      }
      if value.isEmpty {
        UserDefaults.standard.removeObject(forKey: key)
      } else {
        UserDefaults.standard.set(value, forKey: key)
      }
      result(nil)

    case "loadSecret":
      guard let key = args["key"] as? String, isAllowedStorageKey(key) else {
        result(nil)
        return
      }
      result(readKeychainSecret(forKey: key))

    case "saveSecret":
      guard let key = args["key"] as? String, isAllowedStorageKey(key),
            let value = args["value"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Invalid or disallowed secret key", details: nil))
        return
      }
      writeKeychainSecret(value, forKey: key)
      UserDefaults.standard.removeObject(forKey: key)
      result(nil)

    case "clearLocalData":
      clearAllLocalData()
      result(nil)

    case "hasCachedWav":
      guard let filename = args["filename"] as? String,
            let url = safeCacheUrl(for: filename) else {
        result(false)
        return
      }
      result(FileManager.default.fileExists(atPath: url.path))

    case "writeCachedWav":
      guard let filename = args["filename"] as? String,
            let typedData = args["bytes"] as? FlutterStandardTypedData,
            typedData.data.count <= Self.maxWavBytes,
            var url = safeCacheUrl(for: filename) else {
        result(FlutterError(code: "INVALID_ARGS", message: "Invalid WAV payload", details: nil))
        return
      }
      do {
        try typedData.data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? url.setResourceValues(resourceValues)
        result(url.path)
      } catch {
        result(FlutterError(code: "IO_ERROR", message: error.localizedDescription, details: nil))
      }

    case "playWavBytes":
      guard let typedData = args["bytes"] as? FlutterStandardTypedData,
            typedData.data.count <= Self.maxWavBytes else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing or oversized WAV bytes", details: nil))
        return
      }
      do {
        try configureSpeakerSession()
        stopAllOutput()
        let player = try AVAudioPlayer(data: typedData.data)
        player.delegate = self
        player.prepareToPlay()
        if waitForCompletion {
          pendingPlaybackCompletion = result
        }
        let started = player.play()
        audioPlayer = player
        if !waitForCompletion {
          result(nil)
        } else if !started {
          completePendingPlayback()
        }
      } catch {
        result(FlutterError(code: "AUDIO_ERROR", message: error.localizedDescription, details: nil))
      }

    case "playCachedWav":
      guard let filename = args["filename"] as? String,
            let url = safeCacheUrl(for: filename),
            FileManager.default.fileExists(atPath: url.path) else {
        result(FlutterError(code: "NOT_FOUND", message: "Cached WAV not found", details: nil))
        return
      }
      do {
        try configureSpeakerSession()
        stopAllOutput()
        let player = try AVAudioPlayer(contentsOf: url)
        player.delegate = self
        player.prepareToPlay()
        if waitForCompletion {
          pendingPlaybackCompletion = result
        }
        let started = player.play()
        audioPlayer = player
        if !waitForCompletion {
          result(nil)
        } else if !started {
          completePendingPlayback()
        }
      } catch {
        result(FlutterError(code: "AUDIO_ERROR", message: error.localizedDescription, details: nil))
      }

    case "speakOnDeviceFemale":
      guard let text = args["text"] as? String,
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            let bcp47Tag = args["bcp47Tag"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing text or bcp47Tag", details: nil))
        return
      }
      do {
        try configureSpeakerSession()
        stopAllOutput()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = selectBestFemaleVoice(bcp47Tag: bcp47Tag)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.96
        utterance.pitchMultiplier = 1.03
        utterance.volume = 1.0
        if waitForCompletion {
          pendingPlaybackCompletion = result
        }
        activeUtterance = utterance
        speechSynthesizer.speak(utterance)
        if !waitForCompletion {
          result(nil)
        }
      } catch {
        result(FlutterError(code: "SPEECH_ERROR", message: error.localizedDescription, details: nil))
      }

    case "triggerVibrationPulse":
      AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
      let generator = UINotificationFeedbackGenerator()
      generator.notificationOccurred(.warning)
      result(nil)

    case "stopVibration":
      result(nil)

    case "stopPlayback":
      stopAllOutput()
      result(nil)

    case "scheduleNativeDailyAlarm":
      guard let hour = args["hour"] as? Int,
            let minute = args["minute"] as? Int,
            (0...23).contains(hour),
            (0...59).contains(minute) else {
        result(FlutterError(code: "INVALID_ARGS", message: "Invalid hour or minute", details: nil))
        return
      }
      let message = (args["message"] as? String) ?? "Wake-up action reminder"
      let playSound = (args["playSound"] as? Bool) ?? true
      scheduleDailyNotification(hour: hour, minute: minute, message: message, playSound: playSound, result: result)

    case "cancelNativeDailyAlarm":
      UNUserNotificationCenter.current().removePendingNotificationRequests(
        withIdentifiers: ["rousegrid.daily_wakeup_alarm"]
      )
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard audioPlayer === player else { return }
    audioPlayer = nil
    deactivateSpeakerSessionIfIdle()
    completePendingPlayback()
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    guard audioPlayer === player else { return }
    audioPlayer = nil
    deactivateSpeakerSessionIfIdle()
    completePendingPlayback()
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    guard activeUtterance === utterance else { return }
    activeUtterance = nil
    deactivateSpeakerSessionIfIdle()
    completePendingPlayback()
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    guard activeUtterance === utterance else { return }
    activeUtterance = nil
    deactivateSpeakerSessionIfIdle()
    completePendingPlayback()
  }

  private func completePendingPlayback() {
    if let callback = pendingPlaybackCompletion {
      pendingPlaybackCompletion = nil
      callback(nil)
    }
  }

  private func scheduleDailyNotification(
    hour: Int,
    minute: Int,
    message: String,
    playSound: Bool,
    result: @escaping FlutterResult
  ) {
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
      if !granted {
        DispatchQueue.main.async {
          result(["osScheduled": false, "permissionDenied": true])
        }
        return
      }
      center.removePendingNotificationRequests(withIdentifiers: ["rousegrid.daily_wakeup_alarm"])

      let content = UNMutableNotificationContent()
      content.title = "Rousegrid Wake-Up Reminder"
      content.body = message
      if playSound {
        content.sound = .default
      }

      var comps = DateComponents()
      comps.hour = hour
      comps.minute = minute
      let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
      let req = UNNotificationRequest(
        identifier: "rousegrid.daily_wakeup_alarm",
        content: content,
        trigger: trigger
      )
      center.add(req) { error in
        DispatchQueue.main.async {
          result([
            "osScheduled": error == nil,
            "permissionDenied": false,
          ])
        }
      }
    }
  }

  private func configureSpeakerSession() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
    try session.setActive(true)
  }

  private func deactivateSpeakerSessionIfIdle() {
    if audioPlayer == nil && !speechSynthesizer.isSpeaking {
      try? AVAudioSession.sharedInstance().setActive(
        false,
        options: [.notifyOthersOnDeactivation]
      )
    }
  }

  private func stopAllOutput() {
    activeUtterance = nil
    if let player = audioPlayer {
      player.delegate = nil
      if player.isPlaying {
        player.stop()
      }
    }
    audioPlayer = nil
    if speechSynthesizer.isSpeaking {
      speechSynthesizer.stopSpeaking(at: .immediate)
    }
    deactivateSpeakerSessionIfIdle()
    completePendingPlayback()
  }

  private func isAllowedStorageKey(_ key: String) -> Bool {
    return key.hasPrefix("rousegrid.") && key.count <= 128
  }

  private func readKeychainSecret(forKey key: String) -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
      kSecAttrAccount as String: key,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecSuccess, let data = item as? Data {
      return String(data: data, encoding: .utf8)
    }
    return fallbackSecrets[key]
  }

  private func writeKeychainSecret(_ secret: String, forKey key: String) {
    let deleteQuery: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
      kSecAttrAccount as String: key,
    ]
    SecItemDelete(deleteQuery as CFDictionary)
    fallbackSecrets.removeValue(forKey: key)
    let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
      return
    }
    let addQuery: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
      kSecAttrAccount as String: key,
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let status = SecItemAdd(addQuery as CFDictionary, nil)
    if status != errSecSuccess {
      fallbackSecrets[key] = trimmed
    }
  }

  private func clearAllLocalData() {
    stopAllOutput()
    UNUserNotificationCenter.current().removePendingNotificationRequests(
      withIdentifiers: ["rousegrid.daily_wakeup_alarm"]
    )
    for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("rousegrid.") {
      UserDefaults.standard.removeObject(forKey: key)
    }
    let deleteQuery: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
    ]
    SecItemDelete(deleteQuery as CFDictionary)
    fallbackSecrets.removeAll()
    if let libDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first {
      let soundsDir = libDir.appendingPathComponent("Sounds", isDirectory: true)
      if let entries = try? FileManager.default.contentsOfDirectory(at: soundsDir, includingPropertiesForKeys: nil) {
        for url in entries where url.lastPathComponent.hasPrefix("kore_") && url.pathExtension == "wav" {
          try? FileManager.default.removeItem(at: url)
        }
      }
    }
  }

  private func safeCacheUrl(for filename: String) -> URL? {
    let clean = (filename as NSString).lastPathComponent
    guard clean == filename,
          filename.range(of: Self.cacheFilenamePattern, options: .regularExpression) != nil else {
      return nil
    }
    guard let libDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else {
      return nil
    }
    let soundsDir = libDir.appendingPathComponent("Sounds", isDirectory: true)
    try? FileManager.default.createDirectory(at: soundsDir, withIntermediateDirectories: true)
    return soundsDir.appendingPathComponent(clean)
  }

  private func selectBestFemaleVoice(bcp47Tag: String) -> AVSpeechSynthesisVoice? {
    let normalizedTag = bcp47Tag.lowercased()
    let primaryLang = normalizedTag.split(separator: "-").first.map(String.init) ?? "en"

    let candidates = AVSpeechSynthesisVoice.speechVoices().filter { voice in
      let vLang = voice.language.lowercased()
      return vLang == normalizedTag || vLang.hasPrefix("\(primaryLang)-") || vLang == primaryLang
    }

    if candidates.isEmpty {
      return AVSpeechSynthesisVoice(language: bcp47Tag) ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    return candidates.max { lhs, rhs in
      scoreVoice(lhs, targetTag: normalizedTag) < scoreVoice(rhs, targetTag: normalizedTag)
    }
  }

  private func scoreVoice(_ voice: AVSpeechSynthesisVoice, targetTag: String) -> Int {
    var score = 0
    if voice.language.lowercased() == targetTag {
      score += 25
    }
    if #available(iOS 13.0, *) {
      switch voice.gender {
      case .female:
        score += 100
      case .male:
        score -= 100
      default:
        break
      }
    }
    let lowerName = voice.name.lowercased()
    let lowerId = voice.identifier.lowercased()
    if Self.knownFemaleVoiceTokens.contains(where: { lowerName.contains($0) || lowerId.contains($0) }) {
      score += 80
    }
    if #available(iOS 16.0, *) {
      if voice.quality == .premium {
        score += 60
      }
    }
    if voice.quality == .enhanced {
      score += 35
    }
    return score
  }
}
