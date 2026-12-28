import Foundation
#if os(iOS)
import os
#endif
#if os(iOS) || PREVIA
import UIKit
#endif

/// What the phone says about itself, for the line of measures.
enum Phone {
    /// Whoever asked the phone for less motion is not flown down from the clouds.
    @MainActor static var isStill: Bool {
        #if os(iOS) || PREVIA
        return UIAccessibility.isReduceMotionEnabled
        #else
        return false
        #endif
    }

    static var state: String {
        let heat = ["frio", "morno", "quente", "crítico"][min(3, max(0, ProcessInfo.processInfo.thermalState.rawValue))]
        return [freeMegabytes.map { "\($0) MB livres" }, heat, ProcessInfo.processInfo.isLowPowerModeEnabled ? "economia de energia" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    /// How much more memory the game may take before iOS closes it. The simulator has no such limit.
    static var freeMegabytes: Int? {
        #if os(iOS) && !targetEnvironment(simulator)
        return Int(os_proc_available_memory() / 1_048_576)
        #else
        return nil
        #endif
    }
}
