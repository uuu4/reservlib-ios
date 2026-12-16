import Foundation

public enum Role: String, Codable, Sendable {
    case student, staff
    public var label: String { self == .student ? "Öğrenci" : "Kütüphane görevlisi" }
}

public struct User: Codable, Identifiable, Hashable, Sendable {
    public var id: Int
    public var username: String
    public var firstName: String
    public var email: String
    public var studentNumber: String?
    public var role: Role
    public var passwordHash: String
    public var salt: String
    public var dateJoined: Date

    public var isStudent: Bool { role == .student }
    public var isLibraryStaff: Bool { role == .staff }
    public var displayName: String { firstName.isEmpty ? username : firstName }
}

public struct Room: Codable, Identifiable, Hashable, Sendable {
    public var id: Int
    public var name: String
    public var capacity: Int
    /// Kapıdaki check-in kodu
    public var code: String
    public var isActive: Bool
}

public enum ReservationStatus: String, Codable, Sendable, CaseIterable {
    case pending, checkedIn = "checked_in", noShow = "no_show", cancelled

    public var label: String {
        switch self {
        case .pending: "Bekliyor"
        case .checkedIn: "Check-in yapıldı"
        case .noShow: "Gelinmedi"
        case .cancelled: "İptal"
        }
    }

    /// Bekliyor ve check-in yapılmış rezervasyonlar dilimi tutar (Django'daki ReservationSlot satırları).
    public var holdsSlot: Bool { self == .pending || self == .checkedIn }
}

public struct Reservation: Codable, Identifiable, Hashable, Sendable {
    public var id: Int
    public var userId: Int
    public var roomId: Int
    public var date: Day
    public var startHour: Int
    public var duration: Int
    public var status: ReservationStatus
    public var checkedInAt: Date?
    public var createdAt: Date

    public var endHour: Int { startHour + duration }
    public var hours: Range<Int> { startHour..<endHour }
    public var start: Date { Rules.startOf(date, startHour) }
    public var end: Date { Rules.startOf(date, endHour) }
    public var timeText: String { "\(startHour):00–\(endHour):00" }
}

/// Uygulamanın bütün verisi; JSON olarak tek dosyada saklanır.
public struct LibraryData: Codable, Sendable {
    public var users: [User] = []
    public var rooms: [Room] = []
    public var reservations: [Reservation] = []
    public var nextId: Int = 1
    public init() {}
}
