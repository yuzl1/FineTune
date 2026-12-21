import Foundation
import os

nonisolated enum BluetoothBatteryComponent: String, CaseIterable, Sendable {
    case single
    case left
    case right
    case chargingCase
}

nonisolated struct BluetoothBatteryDevice: Equatable, Sendable {
    let address: String
    let name: String
    let levels: [BluetoothBatteryComponent: Int]
}

nonisolated struct BluetoothLowBatteryAlert: Equatable, Sendable {
    let deviceAddress: String
    let deviceName: String
    let component: BluetoothBatteryComponent
    let level: Int
    let threshold: Int
}

nonisolated enum BluetoothBatteryReportParser {
    static func parse(_ data: Data) -> [BluetoothBatteryDevice] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let controllerValue = root["SPBluetoothDataType"] else {
            return []
        }

        let controllers: [[String: Any]]
        if let array = controllerValue as? [[String: Any]] {
            controllers = array
        } else if let dictionary = controllerValue as? [String: Any] {
            controllers = [dictionary]
        } else {
            return []
        }

        var devicesByAddress: [String: BluetoothBatteryDevice] = [:]

        for controller in controllers {
            guard let entries = controller["device_connected"] as? [[String: Any]] else { continue }

            for entry in entries {
                for (fallbackName, rawProperties) in entry {
                    guard let properties = rawProperties as? [String: Any] else { continue }

                    let name = (properties["device_name"] as? String) ?? fallbackName
                    let rawAddress = (properties["device_address"] as? String)
                        ?? name
                    let address = rawAddress.uppercased()
                    var levels: [BluetoothBatteryComponent: Int] = [:]

                    if let left = parsePercentage(properties["device_batteryLevelLeft"]) {
                        levels[.left] = left
                    }
                    if let right = parsePercentage(properties["device_batteryLevelRight"]) {
                        levels[.right] = right
                    }
                    if let chargingCase = parsePercentage(
                        properties["device_batteryLevelCase"]
                            ?? properties["device_batteryLevelChargingCase"]
                    ) {
                        levels[.chargingCase] = chargingCase
                    }

                    if levels[.left] == nil, levels[.right] == nil {
                        if let single = parsePercentage(
                            properties["device_batteryLevelSingle"]
                                ?? properties["device_batteryLevel"]
                        ) {
                            levels[.single] = single
                        }
                    }

                    guard !levels.isEmpty else { continue }

                    let existing = devicesByAddress[address]
                    let mergedLevels = (existing?.levels ?? [:]).merging(levels) { _, new in new }
                    devicesByAddress[address] = BluetoothBatteryDevice(
                        address: address,
                        name: existing?.name ?? name,
                        levels: mergedLevels
                    )
                }
            }
        }

        return devicesByAddress.values.sorted {
            let addressOrder = $0.address.localizedCaseInsensitiveCompare($1.address)
            if addressOrder != .orderedSame { return addressOrder == .orderedAscending }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    static func parsePercentage(_ value: Any?) -> Int? {
        let numericValue: Double?

        if let number = value as? NSNumber {
            numericValue = number.doubleValue
        } else if let string = value as? String {
            let cleaned = string
                .replacingOccurrences(of: "%", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            numericValue = Double(cleaned)
        } else {
            numericValue = nil
        }

        guard let numericValue, numericValue.isFinite, (0...100).contains(numericValue) else {
            return nil
        }
        return Int(numericValue.rounded())
    }
}

nonisolated struct BluetoothLowBatteryAlertTracker {
    static let defaultThreshold = 20

    private struct AlertKey: Hashable {
        let address: String
        let component: BluetoothBatteryComponent
    }

    private var lastAlertedLevels: [AlertKey: Int] = [:]

    mutating func reset() {
        lastAlertedLevels.removeAll()
    }

    mutating func evaluate(
        devices: [BluetoothBatteryDevice],
        threshold: Int = Self.defaultThreshold
    ) -> [BluetoothLowBatteryAlert] {
        let clampedThreshold = min(max(threshold, 0), 100)
        let connectedAddresses = Set(devices.map(\.address))
        lastAlertedLevels = lastAlertedLevels.filter { connectedAddresses.contains($0.key.address) }

        var alerts: [BluetoothLowBatteryAlert] = []

        for device in devices {
            for component in BluetoothBatteryComponent.allCases {
                guard let level = device.levels[component] else { continue }
                let key = AlertKey(address: device.address, component: component)

                if level > clampedThreshold {
                    lastAlertedLevels.removeValue(forKey: key)
                    continue
                }

                if let lastLevel = lastAlertedLevels[key], level > lastLevel - 10 {
                    continue
                }

                lastAlertedLevels[key] = level
                alerts.append(
                    BluetoothLowBatteryAlert(
                        deviceAddress: device.address,
                        deviceName: device.name,
                        component: component,
                        level: level,
                        threshold: clampedThreshold
                    )
                )
            }
        }

        return alerts
    }
}

@MainActor
final class BluetoothBatteryMonitor {
    var onLowBattery: (@MainActor (BluetoothLowBatteryAlert) -> Void)?
    var isAlertingEnabled: @MainActor () -> Bool = { true }

    private let pollInterval: Duration
    private let reportLoader: @Sendable () async -> Data?
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "FineTune",
        category: "BluetoothBatteryMonitor"
    )
    private var pollTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var isChecking = false
    private var alertTracker = BluetoothLowBatteryAlertTracker()

    private nonisolated static let profilerQueue = DispatchQueue(
        label: "com.finetuneapp.bluetooth-battery-profiler",
        qos: .utility
    )

    init(
        pollInterval: Duration = .seconds(60),
        reportLoader: @escaping @Sendable () async -> Data? = {
            await BluetoothBatteryMonitor.loadSystemProfilerReport()
        }
    ) {
        self.pollInterval = pollInterval
        self.reportLoader = reportLoader
    }

    func start() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.checkNow()
                do {
                    try await Task.sleep(for: self.pollInterval)
                } catch {
                    return
                }
            }
        }
    }

    func refreshSoon(delay: Duration = .seconds(2)) {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await self?.checkNow()
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        refreshTask?.cancel()
        refreshTask = nil
    }

    func checkNow() async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }

        guard isAlertingEnabled() else {
            alertTracker.reset()
            return
        }

        guard let data = await reportLoader(), !Task.isCancelled else { return }
        let devices = BluetoothBatteryReportParser.parse(data)
        for alert in alertTracker.evaluate(devices: devices) {
            onLowBattery?(alert)
        }
    }

    private nonisolated static func loadSystemProfilerReport() async -> Data? {
        await withCheckedContinuation { continuation in
            profilerQueue.async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
                process.arguments = ["-json", "SPBluetoothDataType"]

                let outputPipe = Pipe()
                process.standardOutput = outputPipe
                process.standardError = FileHandle.nullDevice

                do {
                    try process.run()
                    let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    continuation.resume(
                        returning: process.terminationStatus == 0 && !data.isEmpty ? data : nil
                    )
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
