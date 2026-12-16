import Foundation

/// `python manage.py demo_verisi` karşılığı: uydurma 4 oda, 4 öğrenci, 1 görevli (gerçek kişisel veri yok).
/// Rezervasyonlar şu anki saate göre kurulur; tekrar çalıştırılınca demo kullanıcılarının rezervasyonları yenilenir.
public enum Demo {
    public static let password = "demo12345"
    static let rooms: [(String, Int, String)] = [("Sessiz Oda 1", 4, "1111"), ("Grup Odası A", 6, "2222"),
                                                  ("Grup Odası B", 8, "3333"), ("Seminer Odası", 12, "4444")]
    static let students: [(String, String, String)] = [("ayse", "Ayşe", "D0001"), ("mehmet", "Mehmet", "D0002"),
                                                       ("elif", "Elif", "D0003"), ("can", "Can", "D0004")]

    /// Kurulan senaryoların kısa açıklamalarını döndürür.
    @discardableResult
    public static func seed(_ lib: inout Library, now: Date) -> [String] {
        let today = Day(now)
        var roomIds: [Int] = []
        for (name, cap, code) in rooms {
            if let existing = lib.data.rooms.firstIndex(where: { $0.name == name }) {
                lib.data.rooms[existing].capacity = cap
                lib.data.rooms[existing].code = code
                lib.data.rooms[existing].isActive = true
                roomIds.append(lib.data.rooms[existing].id)
            } else {
                let id = lib.data.nextId
                lib.data.nextId += 1
                lib.data.rooms.append(Room(id: id, name: name, capacity: cap, code: code, isActive: true))
                roomIds.append(id)
            }
        }
        _ = user(&lib, "gorevli", "Görevli", nil, .staff, now: now)
        var users: [String: Int] = [:]
        for (u, first, no) in students { users[u] = user(&lib, u, first, no, .student, now: now) }
        let demoIds = Set(users.values)
        lib.data.reservations.removeAll { demoIds.contains($0.userId) }

        var notes: [String] = []
        let cal = Rules.calendar
        let hour = cal.component(.hour, from: now)
        let minute = cal.component(.minute, from: now)
        let inDay = (Rules.openHour..<Rules.closeHour).contains(hour)
        // 1) check-in penceresi açık rezervasyon (ilk 15 dk içindeysek)
        if inDay && minute <= 12 {
            book(&lib, users["ayse"]!, roomIds[0], today, hour, 1, now: now)
            notes.append("ayse: \(hour):00 Sessiz Oda 1, check-in penceresi açık (kod 1111)")
        } else {
            notes.append("ayse: check-in penceresi şu an kurulamadı (saat başından sonraki ilk 12 dakikada yükleyin "
                         + "ya da Profil → Demo saatiyle saati kaydırın)")
        }
        // 2) 15 dakikası geçmiş, ekran açılınca "Gelinmedi" olacak rezervasyon
        let late = minute > 15 ? hour : hour - 1
        if (Rules.openHour..<Rules.closeHour).contains(late) {
            book(&lib, users["mehmet"]!, roomIds[1], today, late, 1, now: now)
            notes.append("mehmet: \(late):00 Grup Odası A, ekran açılınca 'Gelinmedi' olur")
        }
        // 3) şu an içeride (check-in yapılmış) bir grup
        if Rules.openHour < hour && hour < Rules.closeHour - 1 {
            book(&lib, users["elif"]!, roomIds[2], today, hour - 1, 2, .checkedIn,
                 checkedInAt: Rules.startOf(today, hour - 1).addingTimeInterval(5 * 60), now: now)
            notes.append("elif: \(hour - 1):00-\(hour + 1):00 Grup Odası B, check-in yapılmış")
        }
        // 4) kısıtlı öğrenci: son üç günde üç gelmeme
        for daysAgo in [3, 2, 1] {
            book(&lib, users["can"]!, roomIds[3], today.adding(days: -daysAgo), 10, 1, .noShow, now: now)
        }
        notes.append("can: son 3 günde 3 gelmeme, 7 gün kısıtlı")
        // 5) önümüzdeki günler için dolu dilimler
        let future: [(Int, String, Int, Int, Int)] = [(1, "ayse", 1, 10, 2), (1, "elif", 0, 14, 1),
                                                      (2, "mehmet", 2, 9, 3), (2, "ayse", 3, 16, 1),
                                                      (3, "elif", 1, 11, 2), (4, "mehmet", 0, 13, 1)]
        for (offset, u, room, start, dur) in future {
            book(&lib, users[u]!, roomIds[room], today.adding(days: offset), start, dur, now: now)
        }
        return notes
    }

    /// Demo hesabını açar ya da (aynı id ile) yeniler, parolayı sıfırlar.
    private static func user(_ lib: inout Library, _ username: String, _ first: String, _ number: String?,
                             _ role: Role, now: Date) -> Int {
        // Demo numarası elle açılmış başka bir hesapta kayıtlıysa çakışmasın diye demo hesabı numarasız kalır.
        let users = lib.data.users
        let num = number.flatMap { n in users.contains { $0.studentNumber == n && $0.username != username } ? nil : n }
        if let i = lib.data.users.firstIndex(where: { $0.username == username }) {
            let salt = Password.makeSalt()
            lib.data.users[i].firstName = first
            lib.data.users[i].email = "\(username)@demo.local"
            lib.data.users[i].role = role
            lib.data.users[i].studentNumber = role == .student ? num : nil
            lib.data.users[i].salt = salt
            lib.data.users[i].passwordHash = Password.hash(password, salt: salt)
            return lib.data.users[i].id
        }
        return lib.addUser(username: username, firstName: first, email: "\(username)@demo.local",
                           studentNumber: num, role: role, password: password, now: now).id
    }

    /// Kurallar zaten test ediliyor; demo için geçmiş tarihli kayıtlar doğrudan yazılır. Dilim doluysa atlanır.
    private static func book(_ lib: inout Library, _ userId: Int, _ roomId: Int, _ day: Day, _ start: Int,
                             _ duration: Int, _ status: ReservationStatus = .pending, checkedInAt: Date? = nil,
                             now: Date) {
        if status.holdsSlot, !lib.takenHours(room: roomId, day: day).isDisjoint(with: start..<(start + duration)) {
            return
        }
        let id = lib.data.nextId
        lib.data.nextId += 1
        lib.data.reservations.append(Reservation(id: id, userId: userId, roomId: roomId, date: day,
                                                 startHour: start, duration: duration, status: status,
                                                 checkedInAt: checkedInAt, createdAt: now))
    }
}

extension Library {
    /// JSON dosyasından yükler; dosya yoksa boş başlar.
    public static func load(from url: URL) -> Library {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LibraryData.self, from: data) else { return Library() }
        return Library(data: decoded)
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        #if os(iOS)
        try enc.encode(data).write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try enc.encode(data).write(to: url, options: .atomic)
        #endif
    }
}
