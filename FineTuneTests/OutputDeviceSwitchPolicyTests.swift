import Testing
@testable import FineTune

@Suite("OutputDeviceSwitchPolicy")
struct OutputDeviceSwitchPolicyTests {
    @Test("Newly connected Bluetooth audio switches when the option is enabled")
    func bluetoothAutoSwitchEnabled() {
        #expect(
            OutputDeviceSwitchPolicy.shouldSwitchToNewlyConnectedDevice(
                transport: .bluetooth,
                autoSwitchToBluetoothOutput: true,
                isHighestPriority: false,
                isAlive: true
            )
        )
        #expect(
            OutputDeviceSwitchPolicy.shouldSwitchToNewlyConnectedDevice(
                transport: .bluetoothLE,
                autoSwitchToBluetoothOutput: true,
                isHighestPriority: false,
                isAlive: true
            )
        )
    }

    @Test("Disabling Bluetooth auto-switch restores priority-only behavior")
    func bluetoothAutoSwitchDisabled() {
        #expect(
            !OutputDeviceSwitchPolicy.shouldSwitchToNewlyConnectedDevice(
                transport: .bluetooth,
                autoSwitchToBluetoothOutput: false,
                isHighestPriority: false,
                isAlive: true
            )
        )
        #expect(
            OutputDeviceSwitchPolicy.shouldSwitchToNewlyConnectedDevice(
                transport: .bluetooth,
                autoSwitchToBluetoothOutput: false,
                isHighestPriority: true,
                isAlive: true
            )
        )
    }

    @Test("Non-Bluetooth devices still require highest priority")
    func nonBluetoothRespectsPriority() {
        #expect(
            !OutputDeviceSwitchPolicy.shouldSwitchToNewlyConnectedDevice(
                transport: .usb,
                autoSwitchToBluetoothOutput: true,
                isHighestPriority: false,
                isAlive: true
            )
        )
        #expect(
            OutputDeviceSwitchPolicy.shouldSwitchToNewlyConnectedDevice(
                transport: .usb,
                autoSwitchToBluetoothOutput: true,
                isHighestPriority: true,
                isAlive: true
            )
        )
    }

    @Test("Dead devices are never activated")
    func deadDeviceDoesNotSwitch() {
        #expect(
            !OutputDeviceSwitchPolicy.shouldSwitchToNewlyConnectedDevice(
                transport: .bluetooth,
                autoSwitchToBluetoothOutput: true,
                isHighestPriority: true,
                isAlive: false
            )
        )
    }
}
