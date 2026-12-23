import Foundation

/// Figures shown on the home screen, computed from saved history only.
struct DictationInsights: Equatable, Sendable {
    /// A common estimate for everyday typing. Time saved is measured against it.
    static let typingWordsPerMinute = 40.0

    let totalWords: Int
    let wordsToday: Int
    let spokenSeconds: Double
    let wordsPerMinute: Int?
    let secondsSaved: Double
    let streak: Int
    /// Words per day, oldest first, ending today.
    let dailyWords: [Int]

    init(
        records: [DictationRecord],
        now: Date = Date(),
        calendar: Calendar = .current,
        days: Int = 28
    ) {
        let today = calendar.startOfDay(for: now)
        var perDay: [Date: Int] = [:]
        var total = 0
        var timedWords = 0
        var seconds = 0.0
        for record in records where record.failure == nil {
            let words = Self.wordCount(record.enhancedText)
            total += words
            perDay[calendar.startOfDay(for: record.createdAt), default: 0] += words
            // Older records have no duration, so they cannot count towards speed.
            if let duration = record.audioSeconds, duration > 0.5 {
                timedWords += words
                seconds += duration
            }
        }
        totalWords = total
        wordsToday = perDay[today] ?? 0
        spokenSeconds = seconds
        wordsPerMinute = seconds >= 10 ? Int((Double(timedWords) / seconds * 60).rounded()) : nil
        secondsSaved = max(0, Double(timedWords) / Self.typingWordsPerMinute * 60 - seconds)
        dailyWords = (0 ..< days).reversed().map { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).flatMap { perDay[$0] } ?? 0
        }

        // A streak is still alive in the morning, before today's first dictation.
        var count = 0
        var day = (perDay[today] ?? 0) > 0
            ? today
            : calendar.date(byAdding: .day, value: -1, to: today) ?? today
        while (perDay[day] ?? 0) > 0 {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        streak = count
    }

    /// Uses the system word breaker, so Hindi, Chinese and Japanese count too.
    static func wordCount(_ text: String) -> Int {
        var count = 0
        text.enumerateSubstrings(
            in: text.startIndex..., options: [.byWords, .substringNotRequired]
        ) { _, _, _, _ in count += 1 }
        return count
    }

    static func timeDescription(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 1 { return "under a minute" }
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}
