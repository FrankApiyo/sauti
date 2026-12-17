import Testing
@testable import SautiCore

@Suite struct InputChoiceTests {
    private static let builtInMic = 42
    private static let menuTitle = "Use built-in mic when headphones are Bluetooth"

    private func choose(prefer: Bool = true, bluetooth: Bool = true, builtIn: Int? = builtInMic,
                        lidClosed: Bool = false) -> InputChoice<Int> {
        InputChoice.choose(preferBuiltIn: prefer, defaultIsBluetooth: { bluetooth }, builtIn: { builtIn },
                           lidClosed: { lidClosed })
    }

    @Test func bluetoothHeadphonesWithTheLidOpenRecordFromTheBuiltInMic() {
        let choice = choose()
        #expect(choice == .builtIn(Self.builtInMic))
        #expect(choice.device == Self.builtInMic)
        #expect(choice.menuTitle == Self.menuTitle)
    }

    /// A closed lid disconnects the built-in mic in hardware, though macOS still lists it.
    @Test func bluetoothHeadphonesWithTheLidClosedKeepTheDefaultInputAndSayWhy() {
        let choice = choose(lidClosed: true)
        #expect(choice == .systemDefaultLidClosed)
        #expect(choice.device == nil)
        #expect(choice.menuTitle == Self.menuTitle + " (not while the lid is closed)")
    }

    @Test(arguments: [(false, true, true), (false, true, false), (true, false, true), (true, false, false)])
    func theDefaultInputStaysWhenTheSettingIsOffOrTheDefaultIsNotBluetooth(
        prefer: Bool, bluetooth: Bool, lidClosed: Bool
    ) {
        let choice = choose(prefer: prefer, bluetooth: bluetooth, lidClosed: lidClosed)
        #expect(choice == .systemDefault)
        #expect(choice.device == nil)
        #expect(choice.menuTitle == Self.menuTitle)
    }

    @Test(arguments: [false, true])
    func aMacWithoutABuiltInMicKeepsTheDefaultInput(lidClosed: Bool) {
        #expect(choose(builtIn: nil, lidClosed: lidClosed) == .systemDefault)
    }

    @Test func theDevicesAndTheLidAreReadOnlyForBluetoothHeadphones() {
        var reads: [String] = []
        func record<T>(_ name: String, _ value: T) -> T {
            reads.append(name)
            return value
        }
        _ = InputChoice.choose(preferBuiltIn: true, defaultIsBluetooth: { record("bluetooth", false) },
                               builtIn: { record("builtIn", Self.builtInMic) }, lidClosed: { record("lid", true) })
        #expect(reads == ["bluetooth"])
        _ = InputChoice.choose(preferBuiltIn: false, defaultIsBluetooth: { record("bluetooth", true) },
                               builtIn: { record("builtIn", Self.builtInMic) }, lidClosed: { record("lid", true) })
        #expect(reads == ["bluetooth"])
    }
}
