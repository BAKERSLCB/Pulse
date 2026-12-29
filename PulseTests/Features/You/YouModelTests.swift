import XCTest
@testable import Pulse

@MainActor
final class YouModelTests: XCTestCase {

    private func makeModel(
        user: any UserRepository = InMemoryUserRepository(),
        settings: SettingsStore? = nil
    ) -> YouModel {
        YouModel(userRepo: user, settings: settings ?? SettingsStore(repo: InMemorySettingsRepository()))
    }

    func testInitialPhaseIsLoading() {
        XCTAssertEqual(makeModel().phase, .loading)
    }

    func testLoadPopulatesSnapshotsAndMarksLoaded() async {
        let model = makeModel()
        await model.load()
        XCTAssertEqual(model.phase, .loaded)
        XCTAssertEqual(model.profile?.displayName, "Alex Mason")
        XCTAssertEqual(model.stats?.streakDays, 27)
    }

    func testSavingANameTrimsItAndKeepsIt() async {
        let model = makeModel()
        await model.load()
        await model.saveName("  Sam Lee ")
        XCTAssertEqual(model.profile?.displayName, "Sam Lee")
        await model.saveName("   ")
        XCTAssertEqual(model.profile?.displayName, "Sam Lee", "a blank name changes nothing")
        await model.load()
        XCTAssertEqual(model.profile?.displayName, "Sam Lee")
    }

    func testAFailedNameSaveIsReported() async {
        let model = makeModel(user: InMemoryUserRepository(shouldFail: true))
        await model.saveName("Sam")
        XCTAssertTrue(model.nameSaveFailed)
    }

    func testEmptyUserYieldsZeroStatsWithoutCrashing() async {
        let model = makeModel(user: InMemoryUserRepository(variant: .emptyUser))
        await model.load()
        XCTAssertEqual(model.phase, .loaded)
        XCTAssertEqual(model.stats, .empty)
    }

    func testSettingsStillLoadWhenStatsFail() async {
        let settings = SettingsStore(repo: InMemorySettingsRepository())
        let model = makeModel(user: InMemoryUserRepository(shouldFail: true), settings: settings)
        await model.load()
        guard case .failed = model.phase else { return XCTFail("expected .failed, got \(model.phase)") }
        XCTAssertTrue(settings.isLoaded)
    }

    func testStatsStillLoadWhenSettingsFail() async {
        let settings = SettingsStore(repo: InMemorySettingsRepository(shouldFailLoad: true))
        let model = makeModel(settings: settings)
        await model.load()
        guard case .failed = model.phase else { return XCTFail("expected .failed, got \(model.phase)") }
        XCTAssertNotNil(model.profile)
        XCTAssertFalse(settings.isLoaded)
    }
}
