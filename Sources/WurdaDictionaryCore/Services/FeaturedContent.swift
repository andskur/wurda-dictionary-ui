import Foundation

/// Hand-picked entry IDs and Word of the Day rules driven by `AppConfig`.
public enum FeaturedContent {
    public struct CarvedItem: Identifiable, Sendable, Equatable {
        public var id: String { entryId }
        public let entryId: String
        public let signum: String

        public init(entryId: String, signum: String) {
            self.entryId = entryId
            self.signum = signum
        }
    }

    public static func carvedInRunes(config: AppConfig) -> [CarvedItem] {
        config.carvedInRunes.map { CarvedItem(entryId: $0.entryId, signum: $0.signum) }
    }

    public static func wordOfTheDayPool(
        from index: WordIndex,
        config: AppConfig
    ) -> [WordIndex.Entry] {
        switch config.wordOfTheDayStrategy {
        case .attestedPool(let allowedPOS, let excludedIDs):
            var seen = Set<String>()
            var pool: [WordIndex.Entry] = []
            for entry in index.entries {
                guard entry.attested else { continue }
                guard allowedPOS.contains(entry.pos.lowercased()) else { continue }
                guard !excludedIDs.contains(entry.id) else { continue }
                guard seen.insert(entry.id).inserted else { continue }
                pool.append(entry)
            }
            pool.sort { $0.id < $1.id }
            return pool

        case .fixedList(let items):
            let byID = Dictionary(index.entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            return items.compactMap { byID[$0.entryId] }
        }
    }

    public static func pickWordOfTheDay(
        from index: WordIndex,
        config: AppConfig,
        date: Date = Date()
    ) -> WordIndex.Entry? {
        let pool = wordOfTheDayPool(from: index, config: config)
        guard !pool.isEmpty else { return nil }
        let cal = Calendar(identifier: .gregorian)
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!
        let utcDate = utcCal.date(from: DateComponents(year: comps.year, month: comps.month, day: comps.day)) ?? date
        let dayNumber = Int(floor(utcDate.timeIntervalSince1970 / 86_400.0))
        let count = pool.count
        let idx = ((dayNumber % count) + count) % count
        return pool[idx]
    }
}
