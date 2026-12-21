import Foundation
import Testing
@testable import FineTune

@Suite("BluetoothBatteryReportParser")
struct BluetoothBatteryReportParserTests {
    @Test("Parses connected earbud, charging case, and generic battery levels")
    func parsesConnectedDevices() throws {
        let json = """
        {
          "SPBluetoothDataType": [
            {
              "device_connected": [
                {
                  "兆路的AirPods": {
                    "device_address": "ac:c9:06:3e:c4:0c",
                    "device_batteryLevelLeft": "12%",
                    "device_batteryLevelRight": "14.4%",
                    "device_batteryLevelCase": "40%"
                  }
                },
                {
                  "Sony WH-1000XM5": {
                    "device_address": "AA:BB:CC:DD:EE:FF",
                    "device_batteryLevel": "9%"
                  }
                }
              ],
              "device_not_connected": [
                {
                  "Duke-yz AirPods": {
                    "device_address": "F8:4D:89:56:1B:15",
                    "device_batteryLevelLeft": "5%"
                  }
                }
              ]
            }
          ]
        }
        """

        let devices = BluetoothBatteryReportParser.parse(Data(json.utf8))

        #expect(devices.count == 2)
        let airpods = try #require(devices.first { $0.name == "兆路的AirPods" })
        #expect(airpods.address == "AC:C9:06:3E:C4:0C")
        #expect(airpods.levels[.left] == 12)
        #expect(airpods.levels[.right] == 14)
        #expect(airpods.levels[.chargingCase] == 40)
        #expect(airpods.levels[.single] == nil)

        let sony = try #require(devices.first { $0.name == "Sony WH-1000XM5" })
        #expect(sony.levels[.single] == 9)
    }

    @Test("Ignores malformed percentages and out-of-range values")
    func ignoresInvalidPercentages() {
        #expect(BluetoothBatteryReportParser.parsePercentage("101%") == nil)
        #expect(BluetoothBatteryReportParser.parsePercentage("-1%") == nil)
        #expect(BluetoothBatteryReportParser.parsePercentage("charging") == nil)
        #expect(BluetoothBatteryReportParser.parsePercentage("0%") == 0)
        #expect(BluetoothBatteryReportParser.parsePercentage("87.6%") == 88)
    }
}

@Suite("BluetoothLowBatteryAlertTracker")
struct BluetoothLowBatteryAlertTrackerTests {
    private func device(address: String = "AA:BB:CC:DD:EE:FF", left: Int? = nil, right: Int? = nil, caseLevel: Int? = nil, single: Int? = nil) -> BluetoothBatteryDevice {
        var levels: [BluetoothBatteryComponent: Int] = [:]
        if let left { levels[.left] = left }
        if let right { levels[.right] = right }
        if let caseLevel { levels[.chargingCase] = caseLevel }
        if let single { levels[.single] = single }
        return BluetoothBatteryDevice(address: address, name: "测试耳机", levels: levels)
    }

    @Test("Alerts at or below threshold and deduplicates repeated readings")
    func alertsAndDeduplicates() {
        var tracker = BluetoothLowBatteryAlertTracker()
        let low = device(left: 20, right: 25)

        let first = tracker.evaluate(devices: [low])
        #expect(first.count == 1)
        #expect(first.first?.component == .left)
        #expect(first.first?.level == 20)
        #expect(tracker.evaluate(devices: [low]).isEmpty)
    }

    @Test("Rearms after charging and alerts on a further ten percent drop")
    func rearmsAsBatteryDrops() {
        var tracker = BluetoothLowBatteryAlertTracker()

        #expect(tracker.evaluate(devices: [device(left: 18)]).count == 1)
        #expect(tracker.evaluate(devices: [device(left: 15)]).isEmpty)
        #expect(tracker.evaluate(devices: [device(left: 8)]).count == 1)
        #expect(tracker.evaluate(devices: [device(left: 25)]).isEmpty)
        #expect(tracker.evaluate(devices: [device(left: 19)]).count == 1)
    }

    @Test("Disconnecting and reconnecting rearms the alert")
    func disconnectRearms() {
        var tracker = BluetoothLowBatteryAlertTracker()

        #expect(tracker.evaluate(devices: [device(left: 10)]).count == 1)
        #expect(tracker.evaluate(devices: []).isEmpty)
        #expect(tracker.evaluate(devices: [device(left: 10)]).count == 1)
    }

    @Test("Charging case is tracked independently from the earbuds")
    func tracksCaseIndependently() {
        var tracker = BluetoothLowBatteryAlertTracker()

        let alerts = tracker.evaluate(devices: [device(left: 50, right: 60, caseLevel: 15)])
        #expect(alerts.count == 1)
        #expect(alerts.first?.component == .chargingCase)
    }
}

@Suite("BluetoothBatteryMonitor")
@MainActor
struct BluetoothBatteryMonitorTests {
    @Test("Disabled alerts reset state so enabling them alerts on the next check")
    func respectsSetting() async {
        let json = """
        {
          "SPBluetoothDataType": [
            {
              "device_connected": [
                {
                  "测试耳机": {
                    "device_address": "AA:BB:CC:DD:EE:FF",
                    "device_batteryLevelLeft": "14%"
                  }
                }
              ]
            }
          ]
        }
        """
        let data = Data(json.utf8)
        let monitor = BluetoothBatteryMonitor(reportLoader: { data })
        var received: [BluetoothLowBatteryAlert] = []
        monitor.onLowBattery = { received.append($0) }
        monitor.isAlertingEnabled = { false }

        await monitor.checkNow()
        #expect(received.isEmpty)

        monitor.isAlertingEnabled = { true }
        await monitor.checkNow()
        #expect(received.count == 1)
        #expect(received.first?.deviceName == "测试耳机")
        #expect(received.first?.level == 14)

        await monitor.checkNow()
        #expect(received.count == 1)
    }
}
