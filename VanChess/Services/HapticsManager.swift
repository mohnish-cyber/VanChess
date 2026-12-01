//
//  HapticsManager.swift
//  Van Chess
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class HapticsManager {
    static let shared = HapticsManager()

    var isEnabled: Bool = true

    #if canImport(UIKit)
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()
    #endif

    func prepare() {
        #if canImport(UIKit)
        lightImpact.prepare()
        mediumImpact.prepare()
        selectionGenerator.prepare()
        #endif
    }

    func selection() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        selectionGenerator.selectionChanged()
        #endif
    }

    func pieceMove() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        lightImpact.impactOccurred()
        #endif
    }

    func capture() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        mediumImpact.impactOccurred()
        #endif
    }

    func check() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.warning)
        #endif
    }

    func victory() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.success)
        #endif
    }

    func illegalMove() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.error)
        #endif
    }

    func heavyTap() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        heavyImpact.impactOccurred()
        #endif
    }
}
