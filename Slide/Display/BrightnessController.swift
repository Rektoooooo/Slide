import CoreGraphics
import Darwin

/// Built-in display brightness through the private DisplayServices framework, loaded at runtime so a missing
/// symbol degrades to "not available" (keys pass through) instead of a launch crash.
@MainActor
final class BrightnessController {
    private typealias GetFunction = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFunction = @convention(c) (UInt32, Float) -> Int32
    private typealias CanChangeFunction = @convention(c) (UInt32) -> Bool

    private let get: GetFunction?
    private let set: SetFunction?
    private let canChange: CanChangeFunction?

    init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        // The handle is never closed: the library stays loaded for the life of the app.
        let handle = dlopen(path, RTLD_LAZY)
        func symbol<T>(_ name: String, as type: T.Type) -> T? {
            guard let handle, let pointer = dlsym(handle, name) else { return nil }
            return unsafeBitCast(pointer, to: type)
        }
        get = symbol("DisplayServicesGetBrightness", as: GetFunction.self)
        set = symbol("DisplayServicesSetBrightness", as: SetFunction.self)
        canChange = symbol("DisplayServicesCanChangeBrightness", as: CanChangeFunction.self)
    }

    /// The active built-in display, or nil (lid closed, desktop Mac). External monitors are left to the system.
    private var builtInDisplay: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    /// True when there is an active built-in display whose brightness can be changed.
    var isAvailable: Bool {
        guard get != nil, set != nil, let display = builtInDisplay else { return false }
        return canChange?(display) ?? true
    }

    func level() -> Double? {
        guard let get, let display = builtInDisplay else { return nil }
        var value: Float = 0
        return get(display, &value) == 0 ? Double(value) : nil
    }

    func setLevel(_ level: Double) {
        guard let set, let display = builtInDisplay else { return }
        _ = set(display, Float(Level.clamp(level)))
    }
}
