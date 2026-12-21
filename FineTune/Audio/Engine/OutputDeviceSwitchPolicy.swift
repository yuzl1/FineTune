import Foundation

nonisolated enum OutputDeviceSwitchPolicy {
    static func shouldSwitchToNewlyConnectedDevice(
        transport: TransportType,
        autoSwitchToBluetoothOutput: Bool,
        isHighestPriority: Bool,
        isAlive: Bool
    ) -> Bool {
        guard isAlive else { return false }
        let isBluetooth = transport == .bluetooth || transport == .bluetoothLE
        return isHighestPriority || (autoSwitchToBluetoothOutput && isBluetooth)
    }
}
