//
//  SettingsStore.swift
//  Van Chess
//

import Foundation
import SwiftUI
import Combine

@MainActor
final class SettingsStore: ObservableObject {
    @AppStorage("vc.appearance") var appearanceRaw: String = AppearanceMode.dark.rawValue {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.soundEnabled") var soundEnabled: Bool = true {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.musicEnabled") var musicEnabled: Bool = false {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.soundVolume") var soundVolume: Double = 0.85 {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.musicVolume") var musicVolume: Double = 0.30 {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.animationSpeed") var animationSpeed: Double = 1.0 {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.graphicsQuality") var graphicsQualityRaw: String = GraphicsQuality.recommendedForDevice.rawValue {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.themeID") var themeID: String = "classic_wood" {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.pieceStyle") var pieceStyleRaw: String = PieceStyle.classic.rawValue {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.preferredBoardMode") var preferredBoardModeRaw: String = BoardViewMode.mode3D.rawValue {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.cameraSensitivity") var cameraSensitivity: Double = 1.0 {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.showLegalMoves") var showLegalMoves: Bool = true {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.showCoordinates") var showCoordinates: Bool = true {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.autoRotate") var autoRotate: Bool = true {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.languageCode") var languageCode: String = "en" {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.hapticsEnabled") var hapticsEnabled: Bool = true {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.highContrast") var highContrast: Bool = false {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.reduceMotionOverride") var reduceMotionOverride: Bool = false {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.cinematicCheckmate") var cinematicCheckmate: Bool = true {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.lastDifficultyLevel") var lastDifficultyLevel: Int = 3 {
        willSet { objectWillChange.send() }
    }
    @AppStorage("vc.playerDisplayName") var playerDisplayName: String = "Player" {
        willSet { objectWillChange.send() }
    }

    var appearance: AppearanceMode {
        get { AppearanceMode(rawValue: appearanceRaw) ?? .dark }
        set { appearanceRaw = newValue.rawValue }
    }

    var graphicsQuality: GraphicsQuality {
        get { GraphicsQuality(rawValue: graphicsQualityRaw) ?? GraphicsQuality.recommendedForDevice }
        set { graphicsQualityRaw = newValue.rawValue }
    }

    var pieceStyle: PieceStyle {
        get { PieceStyle(rawValue: pieceStyleRaw) ?? .classic }
        set { pieceStyleRaw = newValue.rawValue }
    }

    var preferredBoardMode: BoardViewMode {
        get { BoardViewMode(rawValue: preferredBoardModeRaw) ?? .mode3D }
        set { preferredBoardModeRaw = newValue.rawValue }
    }

    var effectiveAnimationSpeed: Double {
        reduceMotionOverride ? 0.0 : animationSpeed
    }

    var currentTheme: BoardTheme {
        BoardTheme.theme(id: themeID)
    }

    func resetDefaults() {
        appearance = .dark
        soundEnabled = true
        musicEnabled = false
        soundVolume = 0.85
        musicVolume = 0.30
        animationSpeed = 1.0
        graphicsQuality = GraphicsQuality.recommendedForDevice
        themeID = "classic_wood"
        pieceStyle = .classic
        preferredBoardMode = .mode3D
        cameraSensitivity = 1.0
        showLegalMoves = true
        showCoordinates = true
        autoRotate = true
        languageCode = "en"
        hapticsEnabled = true
        highContrast = false
        reduceMotionOverride = false
        cinematicCheckmate = true
        lastDifficultyLevel = 3
        playerDisplayName = "Player"
        L10n.preferredLanguageCode = "en"
    }
}
