//
//  Localization.swift
//  Van Chess
//

import Foundation

enum L10n {
    static var preferredLanguageCode: String = "en"

    static func string(_ key: String, fallback: String? = nil) -> String {
        let bundle = resolvedBundle(for: preferredLanguageCode)
        let sentinel = "__VC_MISSING__"
        let localized = bundle.localizedString(forKey: key, value: sentinel, table: nil)
        if localized != sentinel {
            return localized
        }
        return fallback ?? key
    }

    private static func resolvedBundle(for languageCode: String) -> Bundle {
        if languageCode != "system",
           let path = Bundle.main.path(forResource: languageCode, ofType: "lproj"),
           let langBundle = Bundle(path: path) {
            return langBundle
        }
        if let path = Bundle.main.path(forResource: "en", ofType: "lproj"),
           let enBundle = Bundle(path: path) {
            return enBundle
        }
        return .main
    }
}
