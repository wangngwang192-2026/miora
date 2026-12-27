import Foundation
import SwiftUI

@MainActor
final class AvatarPreferences: ObservableObject {

    static let shared = AvatarPreferences()

    private let defaults = UserDefaults.standard

    @Published var width: Double {
        didSet {
            defaults.set(width, forKey: "miora.avatar.width")
        }
    }

    @Published var opacity: Double {
        didSet {
            defaults.set(opacity, forKey: "miora.avatar.opacity")
        }
    }

    @Published var horizontalOffset: Double {
        didSet { defaults.set(horizontalOffset, forKey: "miora.avatar.offset") }
    }

    @Published var vividWhenEmpty: Bool {
        didSet { defaults.set(vividWhenEmpty, forKey: "miora.avatar.vivid") }
    }

    private init() {
        horizontalOffset = defaults.object(forKey: "miora.avatar.offset") as? Double ?? -0.05
        vividWhenEmpty = defaults.object(forKey: "miora.avatar.vivid") as? Bool ?? true


        width = defaults.object(
            forKey: "miora.avatar.width"
        ) as? Double ?? 0.80

        opacity = defaults.object(
            forKey: "miora.avatar.opacity"
        ) as? Double ?? 0.70
    }

    func reset() {
        horizontalOffset = -0.05
        vividWhenEmpty = true
        width = 0.80
        opacity = 0.70
    }
}
