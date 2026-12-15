import AudioToolbox
import AVFoundation
import CryptoKit
import Flutter
import Intents
import Security
import UIKit
import UniformTypeIdentifiers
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

final class RousegridIosVoiceBridge: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate, UNUserNotificationCenterDelegate, UIDocumentPickerDelegate {
  private var audioPlayer: AVAudioPlayer?
  private weak var activeUtterance: AVSpeechUtterance?
  private let speechSynthesizer = AVSpeechSynthesizer()
  private enum PickerOperation {
    case none
    case markdownFolder
    case exportBackup(tempUrl: URL)
    case importBackup
  }

  private var pendingPlaybackCompletion: FlutterResult?
  private var pendingFolderPickResult: FlutterResult?
  private var pendingFolderPickSeedMarkdown: String = ""
  private var pendingPickerOperation: PickerOperation = .none
  private var pendingPortabilityResult: FlutterResult?
  private weak var methodChannel: FlutterMethodChannel?
  private var pendingNativeAlarmLaunch: Bool = false
  private var volumeObservation: NSKeyValueObservation?
  private var markdownPollTimer: DispatchSourceTimer?
  private let markdownQueue = DispatchQueue(label: "com.crispvanelabs.rousegrid.md_sync", qos: .utility)
  private var lastMarkdownDigest: String = ""
  private var lastMarkdownPollMicros: Int = 0
  private var lastMarkdownSyncedMs: Int?
  private var fallbackSecrets: [String: String] = [:]
  private static let keychainService = "com.crispvanelabs.rousegrid"
  private static let alarmLoopSoundFilename = "rousegrid_alarm_loop.wav"
  private static let markdownCanonicalFilename = "Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md"
  private static let markdownBookmarkKey = "rousegrid.markdown_folder_bookmark.v1"
  private static let markdownFolderLabelKey = "rousegrid.markdown_folder_label.v1"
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
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleSystemClockOrTimeZoneChange(_:)),
      name: NSNotification.Name.NSSystemTimeZoneDidChange,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleSystemClockOrTimeZoneChange(_:)),
      name: UIApplication.significantTimeChangeNotification,
      object: nil
    )
  }

  deinit {
    markdownPollTimer?.cancel()
    volumeObservation?.invalidate()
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

  @objc private func handleSystemClockOrTimeZoneChange(_ notification: Notification) {
    NSTimeZone.resetSystemTimeZone()
    let snapshot = currentTimeZoneInfoMap()
    DispatchQueue.main.async { [weak self] in
      self?.methodChannel?.invokeMethod("onDeviceTimeZoneChanged", arguments: snapshot)
    }
  }

  private func currentFocusOrDndStatusMap() -> [String: Any] {
    let label = UIDevice.current.userInterfaceIdiom == .pad ? "Do Not Disturb" : "Focus Mode"
    var isFocused = false
    if #available(iOS 15.0, *) {
      let center = INFocusStatusCenter.default
      if center.authorizationStatus == .authorized,
         let focused = center.focusStatus.isFocused {
        isFocused = focused
      }
    }
    return [
      "isActive": isFocused,
      "modeLabel": label,
    ]
  }

  private func currentTimeZoneInfoMap() -> [String: Any] {
    let tz = TimeZone.autoupdatingCurrent
    let now = Date()
    let isDst = tz.isDaylightSavingTime(for: now)
    let observesDst = isDst || tz.nextDaylightSavingTimeTransition(after: now) != nil
    return [
      "zoneId": tz.identifier,
      "abbreviation": tz.abbreviation(for: now) ?? "",
      "utcOffsetMinutes": tz.secondsFromGMT(for: now) / 60,
      "isDaylightSaving": isDst,
      "observesDaylightSaving": observesDst,
    ]
  }

  func attach(to channel: FlutterMethodChannel) {
    self.methodChannel = channel
    UNUserNotificationCenter.current().delegate = self
    let session = AVAudioSession.sharedInstance()
    try? session.setActive(true)
    volumeObservation = session.observe(\.outputVolume, options: [.new]) { [weak self] observed, _ in
      let level = Double(observed.outputVolume)
      DispatchQueue.main.async {
        self?.methodChannel?.invokeMethod("onDeviceVolumeChanged", arguments: level)
      }
    }
    startMarkdownLivePolling()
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
      if (currentFocusOrDndStatusMap()["isActive"] as? Bool) != true {
        AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
      }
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

    case "openOsAlarmPermissionSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        DispatchQueue.main.async {
          UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
      }
      result(nil)

    case "getDeviceVolumeLevel":
      result(Double(AVAudioSession.sharedInstance().outputVolume))

    case "getDeviceTimeZoneInfo":
      result(currentTimeZoneInfoMap())

    case "getFocusOrDndStatus":
      result(currentFocusOrDndStatusMap())

    case "getMarkdownSyncStatus":
      result(buildMarkdownStatusMap(markdownContent: nil))

    case "writeMarkdownPresetMessages":
      guard let markdown = args["markdown"] as? String, !markdown.isEmpty else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing markdown", details: nil))
        return
      }
      markdownQueue.async { [weak self] in
        guard let self = self else { return }
        let status = self.writeMarkdownLocked(markdown)
        DispatchQueue.main.async { result(status) }
      }

    case "syncMarkdownPresetNow":
      let seed = args["seedMarkdown"] as? String
      markdownQueue.async { [weak self] in
        guard let self = self else { return }
        let status = self.syncMarkdownNowLocked(seed: seed)
        DispatchQueue.main.async { result(status) }
      }

    case "chooseMarkdownSyncFolder":
      if #available(iOS 14.0, *) {
        guard let rootVc = UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene })
          .flatMap({ $0.windows })
          .first(where: { $0.isKeyWindow })?.rootViewController else {
          result(nil)
          return
        }
        pendingPickerOperation = .markdownFolder
        pendingFolderPickResult = result
        pendingFolderPickSeedMarkdown = (args["seedMarkdown"] as? String) ?? ""
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = self
        picker.allowsMultipleSelection = false
        rootVc.present(picker, animated: true)
      } else {
        result(nil)
      }

    case "resetMarkdownSyncFolderToDefault":
      let markdown = (args["markdown"] as? String) ?? ""
      UserDefaults.standard.removeObject(forKey: Self.markdownBookmarkKey)
      UserDefaults.standard.removeObject(forKey: Self.markdownFolderLabelKey)
      markdownQueue.async { [weak self] in
        guard let self = self else { return }
        let status = self.writeMarkdownLocked(markdown)
        DispatchQueue.main.async { result(status) }
      }

    case "exportOfflineBackup":
      guard let jsonContent = args["jsonContent"] as? String, !jsonContent.isEmpty else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing backup payload", details: nil))
        return
      }
      let suggestedName = ((args["suggestedFileName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "rousegrid-backup.json"
      if #available(iOS 14.0, *) {
        guard let rootVc = UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene })
          .flatMap({ $0.windows })
          .first(where: { $0.isKeyWindow })?.rootViewController else {
          result(nil)
          return
        }
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent((suggestedName as NSString).lastPathComponent)
        do {
          try jsonContent.data(using: .utf8)?.write(to: tempUrl, options: [.atomic])
          pendingPickerOperation = .exportBackup(tempUrl: tempUrl)
          pendingPortabilityResult = result
          let picker = UIDocumentPickerViewController(forExporting: [tempUrl], asCopy: true)
          picker.delegate = self
          rootVc.present(picker, animated: true)
        } catch {
          result(FlutterError(code: "IO_ERROR", message: error.localizedDescription, details: nil))
        }
      } else {
        result(nil)
      }

    case "importOfflineBackup":
      if #available(iOS 14.0, *) {
        guard let rootVc = UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene })
          .flatMap({ $0.windows })
          .first(where: { $0.isKeyWindow })?.rootViewController else {
          result(nil)
          return
        }
        pendingPickerOperation = .importBackup
        pendingPortabilityResult = result
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json, .plainText])
        picker.delegate = self
        picker.allowsMultipleSelection = false
        rootVc.present(picker, animated: true)
      } else {
        result(nil)
      }

    case "consumePendingAlarmTrigger":
      if (currentFocusOrDndStatusMap()["isActive"] as? Bool) == true {
        pendingNativeAlarmLaunch = false
        result(false)
        return
      }
      let wasPending = pendingNativeAlarmLaunch
      pendingNativeAlarmLaunch = false
      result(wasPending)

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

  private func sha256Hex(_ text: String) -> String {
    let digest = SHA256.hash(data: Data(text.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  private func resolveActiveMarkdownFolderUrl() -> (url: URL, isCustom: Bool, stopAccess: Bool) {
    if let data = UserDefaults.standard.data(forKey: Self.markdownBookmarkKey) {
      var stale = false
      if let folderUrl = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) {
        let accessed = folderUrl.startAccessingSecurityScopedResource()
        return (folderUrl, true, accessed)
      }
    }
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
    return (docs, false, false)
  }

  private func buildMarkdownStatusMap(markdownContent: String?) -> [String: Any?] {
    let isCustom = UserDefaults.standard.data(forKey: Self.markdownBookmarkKey) != nil
    let label = isCustom
      ? (UserDefaults.standard.string(forKey: Self.markdownFolderLabelKey) ?? "Cloud / Custom Folder")
      : "Documents (Default Device Documents Folder)"
    return [
      "activeFolderLabel": label,
      "fileName": Self.markdownCanonicalFilename,
      "isCustomFolder": isCustom,
      "isLiveSyncActive": markdownPollTimer != nil,
      "pollIntervalMs": 500,
      "lastPollMicros": lastMarkdownPollMicros,
      "lastSyncedEpochMs": lastMarkdownSyncedMs,
      "markdownContent": markdownContent,
    ]
  }

  private func writeMarkdownLocked(_ markdown: String) -> [String: Any?] {
    let resolved = resolveActiveMarkdownFolderUrl()
    defer {
      if resolved.stopAccess {
        resolved.url.stopAccessingSecurityScopedResource()
      }
    }
    let fileUrl = resolved.url.appendingPathComponent(Self.markdownCanonicalFilename)
    try? Data(markdown.utf8).write(to: fileUrl, options: [.atomic])
    lastMarkdownDigest = sha256Hex(markdown)
    lastMarkdownSyncedMs = Int(Date().timeIntervalSince1970 * 1000)
    return buildMarkdownStatusMap(markdownContent: markdown)
  }

  private func syncMarkdownNowLocked(seed: String?) -> [String: Any?] {
    let startNs = DispatchTime.now().uptimeNanoseconds
    let resolved = resolveActiveMarkdownFolderUrl()
    defer {
      if resolved.stopAccess {
        resolved.url.stopAccessingSecurityScopedResource()
      }
    }
    let fileUrl = resolved.url.appendingPathComponent(Self.markdownCanonicalFilename)
    let text = try? String(contentsOf: fileUrl, encoding: .utf8)
    lastMarkdownPollMicros = Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000)
    if let content = text, !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      lastMarkdownDigest = sha256Hex(content)
      lastMarkdownSyncedMs = Int(Date().timeIntervalSince1970 * 1000)
      return buildMarkdownStatusMap(markdownContent: content)
    }
    if let fallback = seed, !fallback.isEmpty {
      return writeMarkdownLocked(fallback)
    }
    return buildMarkdownStatusMap(markdownContent: nil)
  }

  private func startMarkdownLivePolling() {
    guard markdownPollTimer == nil else { return }
    let timer = DispatchSource.makeTimerSource(queue: markdownQueue)
    timer.schedule(deadline: .now() + .milliseconds(500), repeating: .milliseconds(500))
    timer.setEventHandler { [weak self] in
      guard let self = self else { return }
      let startNs = DispatchTime.now().uptimeNanoseconds
      let resolved = self.resolveActiveMarkdownFolderUrl()
      defer {
        if resolved.stopAccess {
          resolved.url.stopAccessingSecurityScopedResource()
        }
      }
      let fileUrl = resolved.url.appendingPathComponent(Self.markdownCanonicalFilename)
      guard let text = try? String(contentsOf: fileUrl, encoding: .utf8),
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        self.lastMarkdownPollMicros = Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000)
        return
      }
      self.lastMarkdownPollMicros = Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000)
      let digest = self.sha256Hex(text)
      if digest != self.lastMarkdownDigest {
        self.lastMarkdownDigest = digest
        self.lastMarkdownSyncedMs = Int(Date().timeIntervalSince1970 * 1000)
        let payload = self.buildMarkdownStatusMap(markdownContent: text)
        DispatchQueue.main.async {
          self.methodChannel?.invokeMethod("onMarkdownPresetSynced", arguments: payload)
        }
      }
    }
    markdownPollTimer = timer
    timer.resume()
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let op = pendingPickerOperation
    pendingPickerOperation = .none
    switch op {
    case .exportBackup(let tempUrl):
      try? FileManager.default.removeItem(at: tempUrl)
      let cb = pendingPortabilityResult
      pendingPortabilityResult = nil
      cb?(!urls.isEmpty)
      return

    case .importBackup:
      let cb = pendingPortabilityResult
      pendingPortabilityResult = nil
      guard let fileUrl = urls.first else {
        cb?(nil)
        return
      }
      let accessed = fileUrl.startAccessingSecurityScopedResource()
      defer {
        if accessed {
          fileUrl.stopAccessingSecurityScopedResource()
        }
      }
      do {
        let data = try Data(contentsOf: fileUrl)
        if data.count > 2 * 1024 * 1024 {
          cb?(FlutterError(code: "PAYLOAD_TOO_LARGE", message: "Selected backup exceeds 2 MB limit.", details: nil))
          return
        }
        guard let text = String(data: data, encoding: .utf8) else {
          cb?(FlutterError(code: "ENCODING_ERROR", message: "Backup file must be valid UTF-8.", details: nil))
          return
        }
        cb?(text)
      } catch {
        cb?(FlutterError(code: "IO_ERROR", message: error.localizedDescription, details: nil))
      }
      return

    case .markdownFolder, .none:
      break
    }

    let callback = pendingFolderPickResult
    let seed = pendingFolderPickSeedMarkdown
    pendingFolderPickResult = nil
    pendingFolderPickSeedMarkdown = ""
    guard let folderUrl = urls.first else {
      callback?(nil)
      return
    }
    let accessed = folderUrl.startAccessingSecurityScopedResource()
    if let bookmark = try? folderUrl.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
      UserDefaults.standard.set(bookmark, forKey: Self.markdownBookmarkKey)
      UserDefaults.standard.set("Cloud / Custom Folder: \(folderUrl.lastPathComponent)", forKey: Self.markdownFolderLabelKey)
    }
    if accessed {
      folderUrl.stopAccessingSecurityScopedResource()
    }
    markdownQueue.async { [weak self] in
      guard let self = self else { return }
      let status = self.syncMarkdownNowLocked(seed: seed)
      DispatchQueue.main.async { callback?(status) }
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let op = pendingPickerOperation
    pendingPickerOperation = .none
    if case .exportBackup(let tempUrl) = op {
      try? FileManager.default.removeItem(at: tempUrl)
    }
    if let portCb = pendingPortabilityResult {
      pendingPortabilityResult = nil
      portCb(nil)
      return
    }
    let callback = pendingFolderPickResult
    pendingFolderPickResult = nil
    pendingFolderPickSeedMarkdown = ""
    callback?(nil)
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
      if #available(iOS 15.0, *) {
        // Strictly use .active (never .timeSensitive or .critical) so iOS Focus Mode
        // and iPadOS Do Not Disturb suppress banner pop-up, sound, and vibration.
        content.interruptionLevel = .active
      }
      if playSound {
        if self.ensureNotificationAlarmLoopWav() {
          content.sound = UNNotificationSound(named: UNNotificationSoundName(Self.alarmLoopSoundFilename))
        } else {
          content.sound = .default
        }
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

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if (currentFocusOrDndStatusMap()["isActive"] as? Bool) == true {
      pendingNativeAlarmLaunch = false
      stopAllOutput()
      completionHandler([])
      return
    }
    if notification.request.identifier == "rousegrid.daily_wakeup_alarm" {
      pendingNativeAlarmLaunch = true
      DispatchQueue.main.async { [weak self] in
        self?.methodChannel?.invokeMethod("onNativeAlarmTriggered", arguments: nil)
      }
      completionHandler([.banner, .list])
      return
    }
    completionHandler([.banner, .list, .sound])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.notification.request.identifier == "rousegrid.daily_wakeup_alarm" {
      pendingNativeAlarmLaunch = true
      DispatchQueue.main.async { [weak self] in
        self?.methodChannel?.invokeMethod("onNativeAlarmTriggered", arguments: nil)
      }
    }
    completionHandler()
  }

  private func ensureNotificationAlarmLoopWav() -> Bool {
    guard let libDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else {
      return false
    }
    let soundsDir = libDir.appendingPathComponent("Sounds", isDirectory: true)
    try? FileManager.default.createDirectory(at: soundsDir, withIntermediateDirectories: true)
    var soundUrl = soundsDir.appendingPathComponent(Self.alarmLoopSoundFilename)
    if FileManager.default.fileExists(atPath: soundUrl.path) {
      return true
    }

    let sampleRate = 24000
    let toneASamples = Int(0.28 * Double(sampleRate))
    let gapSamples = Int(0.12 * Double(sampleRate))
    let toneBSamples = Int(0.36 * Double(sampleRate))
    let pauseSamples = Int(0.64 * Double(sampleRate))
    let cycleSamples = toneASamples + gapSamples + toneBSamples + pauseSamples
    let repeatCycles = 16 // 22.4s (< 30s Apple UNNotificationSound limit)
    let totalSamples = cycleSamples * repeatCycles
    let dataBytesCount = totalSamples * 2

    var wav = Data(count: 44 + dataBytesCount)
    wav.withUnsafeMutableBytes { rawBuf in
      guard let base = rawBuf.baseAddress else { return }
      let bytes = base.assumingMemoryBound(to: UInt8.self)
      bytes[0] = 0x52; bytes[1] = 0x49; bytes[2] = 0x46; bytes[3] = 0x46
      var chunkSize = UInt32(36 + dataBytesCount).littleEndian
      memcpy(bytes.advanced(by: 4), &chunkSize, 4)
      bytes[8] = 0x57; bytes[9] = 0x41; bytes[10] = 0x56; bytes[11] = 0x45
      bytes[12] = 0x66; bytes[13] = 0x6D; bytes[14] = 0x74; bytes[15] = 0x20
      var subchunk1Size = UInt32(16).littleEndian
      var audioFormat = UInt16(1).littleEndian
      var numChannels = UInt16(1).littleEndian
      var sr = UInt32(sampleRate).littleEndian
      var byteRate = UInt32(sampleRate * 2).littleEndian
      var blockAlign = UInt16(2).littleEndian
      var bitsPerSample = UInt16(16).littleEndian
      memcpy(bytes.advanced(by: 16), &subchunk1Size, 4)
      memcpy(bytes.advanced(by: 20), &audioFormat, 2)
      memcpy(bytes.advanced(by: 22), &numChannels, 2)
      memcpy(bytes.advanced(by: 24), &sr, 4)
      memcpy(bytes.advanced(by: 28), &byteRate, 4)
      memcpy(bytes.advanced(by: 32), &blockAlign, 2)
      memcpy(bytes.advanced(by: 34), &bitsPerSample, 2)
      bytes[36] = 0x64; bytes[37] = 0x61; bytes[38] = 0x74; bytes[39] = 0x61
      var subchunk2Size = UInt32(dataBytesCount).littleEndian
      memcpy(bytes.advanced(by: 40), &subchunk2Size, 4)

      let pcmPtr = base.advanced(by: 44).assumingMemoryBound(to: Int16.self)
      var singleCycle = [Int16](repeating: 0, count: cycleSamples)

      func fillBell(offset: Int, count: Int, freq: Double, decay: Double) {
        let attack = Int(0.015 * Double(sampleRate))
        let release = Int(0.025 * Double(sampleRate))
        for i in 0..<count {
          let t = Double(i) / Double(sampleRate)
          var env = exp(-decay * t)
          if i < attack {
            env *= 0.5 * (1.0 - cos(.pi * Double(i) / Double(attack)))
          } else if i > count - release {
            env *= max(0.0, min(1.0, Double(count - i) / Double(release)))
          }
          let wave = 0.78 * sin(2.0 * .pi * freq * t) + 0.22 * sin(4.0 * .pi * freq * t)
          let sample = Int32((wave * env * 0.68 * 32767.0).rounded())
          singleCycle[offset + i] = Int16(clamping: sample).littleEndian
        }
      }

      fillBell(offset: 0, count: toneASamples, freq: 587.33, decay: 4.8)
      fillBell(offset: toneASamples + gapSamples, count: toneBSamples, freq: 880.00, decay: 4.2)

      for c in 0..<repeatCycles {
        let dst = pcmPtr.advanced(by: c * cycleSamples)
        singleCycle.withUnsafeBufferPointer { src in
          if let srcBase = src.baseAddress {
            dst.update(from: srcBase, count: cycleSamples)
          }
        }
      }
    }

    do {
      try wav.write(to: soundUrl, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      var resourceValues = URLResourceValues()
      resourceValues.isExcludedFromBackup = true
      try? soundUrl.setResourceValues(resourceValues)
      return true
    } catch {
      return false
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
    pendingNativeAlarmLaunch = false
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
        for url in entries where (url.lastPathComponent.hasPrefix("kore_") || url.lastPathComponent == Self.alarmLoopSoundFilename) && url.pathExtension == "wav" {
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
