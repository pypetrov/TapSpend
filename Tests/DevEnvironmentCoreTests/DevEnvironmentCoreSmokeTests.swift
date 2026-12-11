import Testing
@testable import DevEnvironmentCore

@Suite("DevEnvironmentCore smoke")
struct DevEnvironmentCoreSmokeTests {
    @Test func moduleIsReachable() {
        #expect(DevEnvironmentCoreInfo.moduleName == "DevEnvironmentCore")
    }
}
