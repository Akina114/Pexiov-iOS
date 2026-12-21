import Testing
@testable import PexiovCore

@Suite struct GuideTests {

    @Test func resolveGuideState() {
        #expect(GuideState.resolve(stored: "COMPLETE", hasPriorData: false) == .complete)
        #expect(GuideState.resolve(stored: "EXISTING", hasPriorData: false) == .existing)
        #expect(GuideState.resolve(stored: nil, hasPriorData: true) == .existing)
        #expect(GuideState.resolve(stored: nil, hasPriorData: false) == .pending)
        #expect(GuideState.resolve(stored: "PENDING", hasPriorData: true) == .pending)
        #expect(GuideState.resolve(stored: "garbage", hasPriorData: false) == .pending)
    }
}
