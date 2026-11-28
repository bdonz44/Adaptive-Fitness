import Testing
@testable import Hybrid12Engine

@Suite struct ScreenLayoutTests {
    @Test func fittingKeepsYourOrderAndAddsNewCards() {
        let saved = ScreenLayout(order: ["b", "gone", "a", "b"], hidden: ["a", "gone"])
        let f = saved.fitted(to: ["a", "b", "c"])
        #expect(f.order == ["b", "a", "c"])
        #expect(f.hidden == ["a"])
        #expect(f.visible == ["b", "c"])
    }

    @Test func defaultLayoutShowsEverything() {
        let f = ScreenLayout(order: []).fitted(to: ["x", "y"])
        #expect(f.visible == ["x", "y"])
    }
}
