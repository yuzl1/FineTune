import Foundation
import Testing
@testable import FineTune

@Suite("Fork audio settings defaults")
struct ForkSettingsDefaultsTests {
    @Test("Existing settings gain both new features enabled by default")
    func missingKeysDecodeEnabled() throws {
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))

        #expect(decoded.autoSwitchToBluetoothOutput)
        #expect(decoded.showLowBatteryAlerts)
    }

    @Test("New toggles round-trip through settings JSON")
    func togglesRoundTrip() throws {
        var settings = AppSettings()
        settings.autoSwitchToBluetoothOutput = false
        settings.showLowBatteryAlerts = false

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

        #expect(!decoded.autoSwitchToBluetoothOutput)
        #expect(!decoded.showLowBatteryAlerts)
    }
}
