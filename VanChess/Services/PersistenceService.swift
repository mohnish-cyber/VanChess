//
//  PersistenceService.swift
//  Van Chess
//

import Foundation

final class PersistenceService {
    let directoryURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(baseDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let baseDirectory = baseDirectory {
            self.directoryURL = baseDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.directoryURL = appSupport.appendingPathComponent("VanChess", isDirectory: true)
        }

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        ensureDirectoryExists()
    }

    private func ensureDirectoryExists() {
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }
    }

    func fileURL(for filename: String) -> URL {
        directoryURL.appendingPathComponent(filename)
    }

    func save<T: Encodable>(_ value: T, to filename: String) throws {
        ensureDirectoryExists()
        let data = try encoder.encode(value)
        let targetURL = fileURL(for: filename)
        try data.write(to: targetURL, options: [.atomic])
    }

    func load<T: Decodable>(_ type: T.Type, from filename: String) -> T? {
        let targetURL = fileURL(for: filename)
        guard fileManager.fileExists(atPath: targetURL.path) else { return nil }
        guard let data = try? Data(contentsOf: targetURL) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    func delete(_ filename: String) {
        let targetURL = fileURL(for: filename)
        if fileManager.fileExists(atPath: targetURL.path) {
            try? fileManager.removeItem(at: targetURL)
        }
    }

    func clearAll() {
        guard let contents = try? fileManager.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) else {
            return
        }
        for url in contents {
            try? fileManager.removeItem(at: url)
        }
    }
}
