import Foundation

/// Takvim günü (saat bilgisi yok). Django'daki `DateField` karşılığı.
public struct Day: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    public init(_ date: Date, calendar: Calendar = Rules.calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    /// Günün 00.00'ı.
    public func date(calendar: Calendar = Rules.calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    public func adding(days: Int, calendar: Calendar = Rules.calendar) -> Day {
        Day(calendar.date(byAdding: .day, value: days, to: date(calendar: calendar))!, calendar: calendar)
    }

    /// 2026-12-07 biçimi.
    public var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }
    /// 07.12.2026 biçimi (ekranda).
    public var dotted: String { String(format: "%02d.%02d.%04d", day, month, year) }
    public var description: String { iso }

    public static func < (a: Day, b: Day) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

/// İş kuralları: saf fonksiyonlar. `now` hep parametre, testte saat sabitlenir (rules.py'nin birebir karşılığı).
public enum Rules {
    public static let openHour = 8
    public static let closeHour = 22            // son dilim 21.00-22.00
    public static let maxDuration = 3
    public static let maxDailyHours = 3
    public static let maxDaysAhead = 7
    public static let checkinWindow: TimeInterval = 15 * 60
    public static let noShowLimit = 3
    public static let noShowPeriod: TimeInterval = 30 * 86_400
    public static let banPeriod: TimeInterval = 7 * 86_400

    /// Kurallar yerel saatle çalışır (Django'da USE_TZ = False). Testler sabit saat dilimi verir.
    nonisolated(unsafe) public static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        c.locale = Locale(identifier: "tr_TR")
        return c
    }()

    public static var hours: [Int] { Array(openHour..<closeHour) }

    public static func startOf(_ day: Day, _ hour: Int) -> Date {
        calendar.date(byAdding: .hour, value: hour, to: day.date())!
    }

    /// Check-in penceresi kapanmış dilim artık seçilemez.
    /// (Ör. 10.20'de 10.00 dilimi alınırsa rezervasyon hemen "Gelinmedi" olur ve öğrenci ceza alırdı.)
    public static func isPastSlot(_ day: Day, _ hour: Int, now: Date) -> Bool {
        now > startOf(day, hour).addingTimeInterval(checkinWindow)
    }

    /// Hata mesajı döndürür, sorun yoksa nil.
    public static func validateSlot(_ day: Day, startHour: Int, duration: Int, now: Date) -> String? {
        if !(1...maxDuration).contains(duration) { return "Süre 1, 2 veya 3 saat olmalı." }
        if startHour < openHour || startHour + duration > closeHour { return "Saatler 08.00-22.00 arasında olmalı." }
        if isPastSlot(day, startHour, now: now) { return "Geçmiş bir dilim seçilemez." }
        if day > Day(now).adding(days: maxDaysAhead) { return "En fazla 7 gün sonrası için rezervasyon yapılabilir." }
        return nil
    }

    public static func exceedsDailyLimit(existingHours: Int, duration: Int) -> Bool {
        existingHours + duration > maxDailyHours
    }

    public static func isNoShow(_ status: ReservationStatus, start: Date, now: Date) -> Bool {
        status == .pending && now > start.addingTimeInterval(checkinWindow)
    }

    /// Başlangıçtan sonraki ilk 15 dk (15. dakika dahil).
    public static func canCheckIn(_ status: ReservationStatus, start: Date, now: Date) -> Bool {
        status == .pending && start <= now && now <= start.addingTimeInterval(checkinWindow)
    }

    public static func canCancel(_ status: ReservationStatus, start: Date, now: Date) -> Bool {
        status == .pending && now < start
    }

    /// Son 30 gündeki gelmeme sayısı (ekranda gösterilen sayı da bununla hesaplanır).
    public static func recentNoShowCount(_ noShowStarts: [Date], now: Date) -> Int {
        noShowStarts.filter { now.timeIntervalSince($0) <= noShowPeriod }.count
    }

    /// Bir gelmeme anında son 30 günde >=3 gelmeme olduysa o gelmemeden 7 gün sonrasına kadar kısıt;
    /// kısıt yoksa nil. 30 gün bugüne göre değil gelmeme anına göre sayılır: aksi hâlde en eski
    /// gelmeme 30 günü doldurduğunda kısıt 7 gün dolmadan kalkardı.
    /// 7 gün, tetikleyen gelmemenin check-in penceresi kapandığı andan (başlangıç + 15 dk) sayılır (ekip kararı).
    public static func restrictedUntil(_ noShowStarts: [Date], now: Date) -> Date? {
        let starts = noShowStarts.filter { $0 <= now }.sorted()
        var until: Date?
        if starts.count >= noShowLimit {
            for i in (noShowLimit - 1)..<starts.count
            where starts[i].timeIntervalSince(starts[i - noShowLimit + 1]) <= noShowPeriod {
                until = starts[i].addingTimeInterval(checkinWindow + banPeriod)  // sıralı: en son tetikleyen kazanır
            }
        }
        if let u = until, u > now { return u }
        return nil
    }

    /// Sayıya Türkçe iyelik eki: 1'i, 2'si, 3'ü, 10'u, 40'ı ("5 odadan 3'ü dolu" için).
    public static func possessive(_ n: Int) -> String {
        let units = [0: "ı", 1: "i", 2: "si", 3: "ü", 4: "ü", 5: "i", 6: "sı", 7: "si", 8: "i", 9: "u"]
        let tens = [1: "u", 2: "si", 3: "u", 4: "ı", 5: "si", 6: "ı", 7: "i", 8: "i", 9: "ı"]
        let suffix: String
        if n % 10 != 0 || n == 0 { suffix = units[n % 10]! }
        else if n % 100 != 0 { suffix = tens[n % 100 / 10]! }
        else if n % 1000 != 0 { suffix = "ü" }   // yüz
        else { suffix = "i" }                    // bin
        return "\(n)'\(suffix)"
    }
}
