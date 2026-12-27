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

    private init() {

        width = defaults.object(
            forKey: "miora.avatar.width"
        ) as? Double ?? 0.80

        opacity = defaults.object(
            forKey: "miora.avatar.opacity"
        ) as? Double ?? 0.70
    }

    func reset() {
        width = 0.80
        opacity = 0.70
    }
}
