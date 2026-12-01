//
//  ContentLibrary.swift
//  Van Chess
//

import Foundation
import ChessCore

struct LicenseDocument: Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
}

@MainActor
final class ContentLibrary: ObservableObject {
    @Published private(set) var openingBook: OpeningBook
    @Published private(set) var featuredOpenings: [FeaturedOpening] = []
    @Published private(set) var puzzles: [PuzzleItem] = []
    @Published private(set) var lessons: [Lesson] = []
    @Published private(set) var licenseDocuments: [LicenseDocument] = []

    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
        self.openingBook = OpeningBook(tsv: "eco\tname\tpgn\n")
        loadAll()
    }

    func loadAll() {
        loadOpeningBook()
        loadFeaturedOpenings()
        loadPuzzles()
        loadLessons()
        loadLicenses()
    }

    private func loadOpeningBook() {
        if let url = resourceURL(name: "eco", ext: "tsv", subdirectory: "Data"),
           let tsv = try? String(contentsOf: url, encoding: .utf8) {
            openingBook = OpeningBook(tsv: tsv)
        }
    }

    private func loadFeaturedOpenings() {
        guard let url = resourceURL(name: "featured_openings", ext: "json", subdirectory: "Data"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(FeaturedOpeningsDataset.self, from: data) else {
            return
        }
        featuredOpenings = decoded.openings
    }

    private func loadPuzzles() {
        guard let url = resourceURL(name: "puzzles", ext: "json", subdirectory: "Data"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(PuzzleDataset.self, from: data) else {
            return
        }
        puzzles = decoded.puzzles
    }

    private func loadLessons() {
        guard let url = resourceURL(name: "lessons", ext: "json", subdirectory: "Data"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LessonsDataset.self, from: data) else {
            return
        }
        lessons = decoded.lessons
    }

    private func loadLicenses() {
        var docs: [LicenseDocument] = []
        if let licensesURL = bundle.url(forResource: "Licenses", withExtension: nil),
           let files = try? FileManager.default.contentsOfDirectory(at: licensesURL, includingPropertiesForKeys: nil) {
            for url in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                guard !url.hasDirectoryPath,
                      let text = try? String(contentsOf: url, encoding: .utf8),
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    continue
                }
                let title = url.deletingPathExtension().lastPathComponent
                    .replacingOccurrences(of: "_", with: " ")
                    .replacingOccurrences(of: "-", with: " ")
                docs.append(LicenseDocument(id: url.lastPathComponent, title: title, body: text))
            }
        }
        licenseDocuments = docs
    }

    func dailyPuzzle(for date: Date = Date()) -> PuzzleItem? {
        guard !puzzles.isEmpty else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let seed = (components.year ?? 2026) * 10000 + (components.month ?? 1) * 100 + (components.day ?? 1)
        let index = abs(seed) % puzzles.count
        return puzzles[index]
    }

    func puzzleCategories() -> [String] {
        let preferredOrder = [
            "beginner", "mateIn1", "mateIn2", "mateIn3",
            "fork", "pin", "skewer", "discoveredAttack",
            "opening", "endgame"
        ]
        let present = Set(puzzles.map { $0.category })
        var result = preferredOrder.filter { present.contains($0) }
        for cat in present.sorted() where !result.contains(cat) {
            result.append(cat)
        }
        return result
    }

    private func resourceURL(name: String, ext: String, subdirectory: String) -> URL? {
        if let url = bundle.url(forResource: name, withExtension: ext, subdirectory: subdirectory) {
            return url
        }
        return bundle.url(forResource: name, withExtension: ext)
    }
}
