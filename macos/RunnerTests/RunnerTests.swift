import Cocoa
import FlutterMacOS
import Testing
@testable import Rousegrid

struct RunnerTests {

  @Test func verifyBundleIdentityAndMenuBranding() {
    let bundle = Bundle.main
    #expect(bundle.bundleIdentifier == "com.crispvanelabs.rousegrid")
    let bundleName = (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? ""
    #expect(bundleName == "Rousegrid")
    #expect(!bundleName.contains("APP_NAME"))
  }

  @Test func verifyBundledPrivacyManifestIntegrity() throws {
    let privacyUrl = Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy")
    #expect(privacyUrl != nil)
    guard let url = privacyUrl else { return }

    let data = try Data(contentsOf: url)
    let rawPlist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    let dict = rawPlist as? [String: Any]
    #expect(dict != nil)

    let tracking = dict?["NSPrivacyTracking"] as? Bool
    #expect(tracking == false)

    let trackingDomains = dict?["NSPrivacyTrackingDomains"] as? [String]
    #expect(trackingDomains?.isEmpty == true)

    let apiTypes = dict?["NSPrivacyAccessedAPITypes"] as? [[String: Any]] ?? []
    let categories = Set(apiTypes.compactMap { $0["NSPrivacyAccessedAPIType"] as? String })
    #expect(categories.contains("NSPrivacyAccessedAPICategoryUserDefaults"))
    #expect(categories.contains("NSPrivacyAccessedAPICategoryFileTimestamp"))
  }

  @Test @MainActor func verifyMacAppStoreWindowReopenContract() {
    let delegate = AppDelegate()
    #expect(delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared) == false)
    #expect(delegate.applicationSupportsSecureRestorableState(NSApplication.shared) == true)
    #expect(delegate.applicationShouldHandleReopen(NSApplication.shared, hasVisibleWindows: true) == true)
  }

}
