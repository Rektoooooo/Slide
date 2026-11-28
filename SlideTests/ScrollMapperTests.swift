import Testing
@testable import Slide

struct ScrollMapperTests {
    @Test func naturalScrollingOff() {
        // As measured: with natural scrolling off, a swipe to the right arrives as negative deltaX.
        #expect(ScrollMapper.right(deltaX: -3, natural: false) == 3)
        #expect(ScrollMapper.up(deltaY: 3, natural: false) == 3)
    }

    @Test func naturalScrollingOn() {
        #expect(ScrollMapper.right(deltaX: 3, natural: true) == 3)
        #expect(ScrollMapper.up(deltaY: -3, natural: true) == 3)
    }

    @Test func naturalComesFromTheEventOrTheSetting() {
        #expect(ScrollMapper.isNatural(eventFlag: true, setting: false))
        #expect(!ScrollMapper.isNatural(eventFlag: false, setting: false))
        #expect(ScrollMapper.isNatural(eventFlag: false, setting: true))
        // macOS's default is natural scrolling.
        #expect(ScrollMapper.isNatural(eventFlag: false, setting: nil))
    }

    @Test func trackpadIsContinuous() {
        #expect(abs(ScrollMapper.levelDelta(travel: 1, precise: true, fine: false) - 0.0025) < 1e-9)
        #expect(ScrollMapper.levelDelta(travel: 400, precise: true, fine: false) >= 1)
    }

    @Test func wheelMovesOneStepPerNotch() {
        #expect(ScrollMapper.levelDelta(travel: 4, precise: false, fine: false) == 1.0 / 16)
        #expect(ScrollMapper.levelDelta(travel: -1, precise: false, fine: false) == -1.0 / 16)
        #expect(ScrollMapper.levelDelta(travel: 0, precise: false, fine: false) == 0)
        #expect(ScrollMapper.levelDelta(travel: 4, precise: false, fine: true) == 1.0 / 64)
    }

    @Test func aSidewaysSwipeIgnoresItsUpDownDrift() {
        var gesture = ScrollGesture()
        gesture.begin()
        #expect(gesture.travel(right: 2, up: 1, precise: true) == 0)
        #expect(gesture.travel(right: 2, up: -1, precise: true) == 2)
        #expect(gesture.axis == .horizontal)
        // Drift up and down no longer counts; only the sideways travel does.
        #expect(gesture.travel(right: -1, up: 3, precise: true) == -1)
    }

    @Test func anUpDownSwipeLocksVertical() {
        var gesture = ScrollGesture()
        gesture.begin()
        #expect(gesture.travel(right: 0, up: 4, precise: true) == 4)
        #expect(gesture.axis == .vertical)
        #expect(gesture.travel(right: 5, up: 1, precise: true) == 1)
    }

    @Test func aNewGestureDecidesAgain() {
        var gesture = ScrollGesture()
        gesture.begin()
        _ = gesture.travel(right: 4, up: 0, precise: true)
        gesture.begin()
        #expect(gesture.axis == nil)
        #expect(gesture.travel(right: 0, up: 4, precise: true) == 4)
    }

    @Test func wheelGoesByEachNotch() {
        var gesture = ScrollGesture()
        #expect(gesture.travel(right: 0, up: -1, precise: false) == -1)
        #expect(gesture.travel(right: 2, up: 0, precise: false) == 2)
    }
}
