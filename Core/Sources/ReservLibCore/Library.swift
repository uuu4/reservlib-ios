import Foundation

/// Kullanıcıya gösterilebilir hata. `permissionDenied` Django'daki 403'ün karşılığı.
public enum LibraryError: Error, LocalizedError, Equatable {
    case rule(String)
    case permissionDenied
    case notFound

    public var errorDescription: String? {
        switch self {
        case .rule(let m): m
        case .permissionDenied: "Bu işlem için yetkiniz yok."
        case .notFound: "Kayıt bulunamadı."
        }
    }
}

/// services.py + view'lardaki sorguların karşılığı. Değer tipidir: uygulama bir kopyasını tutar, her değişiklikten sonra kaydeder.
public struct Library: Sendable {
    public var data: LibraryData

    public init(data: LibraryData = LibraryData()) { self.data = data }

    // MARK: - Erişim

    public func user(_ id: Int) -> User? { data.users.first { $0.id == id } }
    public func room(_ id: Int) -> Room? { data.rooms.first { $0.id == id } }
    public func reservation(_ id: Int) -> Reservation? { data.reservations.first { $0.id == id } }
    public var activeRooms: [Room] { data.rooms.filter(\.isActive).sorted { $0.id < $1.id } }
    public var allRooms: [Room] { data.rooms.sorted { $0.id < $1.id } }

    private mutating func newId() -> Int {
        defer { data.nextId += 1 }
        return data.nextId
    }

    private mutating func update(_ id: Int, _ change: (inout Reservation) -> Void) {
        if let i = data.reservations.firstIndex(where: { $0.id == id }) { change(&data.reservations[i]) }
    }

    /// Odanın o gün dolu saatleri (bekliyor + check-in yapılmış rezervasyonlar).
    public func takenHours(room roomId: Int, day: Day) -> Set<Int> {
        var s = Set<Int>()
        for r in data.reservations where r.roomId == roomId && r.date == day && r.status.holdsSlot {
            s.formUnion(r.hours)
        }
        return s
    }

    // MARK: - services.py

    /// Zamanlayıcı yok (R2): ekranlar açılırken çağrılır.
    public mutating func expireNoShows(now: Date) {
        for r in data.reservations where Rules.isNoShow(r.status, start: r.start, now: now) {
            update(r.id) { $0.status = .noShow }
        }
    }

    func noShowStarts(_ userId: Int) -> [Date] {
        data.reservations.filter { $0.userId == userId && $0.status == .noShow }.map(\.start)
    }

    public func restrictionEnd(user userId: Int, now: Date) -> Date? {
        Rules.restrictedUntil(noShowStarts(userId), now: now)
    }

    public func recentNoShowCount(user userId: Int, now: Date) -> Int {
        Rules.recentNoShowCount(noShowStarts(userId), now: now)
    }

    @discardableResult
    public mutating func createReservation(user userId: Int, room roomId: Int, day: Day,
                                           startHour: Int, duration: Int, now: Date) throws -> Reservation {
        guard let user = user(userId), user.isStudent else { throw LibraryError.permissionDenied }
        guard let room = room(roomId) else { throw LibraryError.notFound }
        expireNoShows(now: now)
        if let err = Rules.validateSlot(day, startHour: startHour, duration: duration, now: now) {
            throw LibraryError.rule(err)
        }
        if !room.isActive { throw LibraryError.rule("Oda kullanıma kapalı.") }
        if let until = restrictionEnd(user: userId, now: now) {
            throw LibraryError.rule("Son 30 günde 3 kez gelmediğiniz için \(Format.dateTime(until)) "
                                    + "tarihine kadar rezervasyon yapamazsınız.")
        }
        let used = data.reservations
            .filter { $0.userId == userId && $0.date == day && $0.status.holdsSlot }
            .reduce(0) { $0 + $1.duration }
        if Rules.exceedsDailyLimit(existingHours: used, duration: duration) {
            throw LibraryError.rule("Günlük toplam rezervasyon süresi en fazla 3 saat.")
        }
        // Django'da (room, date, hour) benzersizlik kısıtı; burada aynı denetim kayıttan önce.
        if !takenHours(room: roomId, day: day).isDisjoint(with: startHour..<(startHour + duration)) {
            throw LibraryError.rule("Bu oda ve saat dilimi dolu.")
        }
        let res = Reservation(id: newId(), userId: userId, roomId: roomId, date: day, startHour: startHour,
                              duration: duration, status: .pending, checkedInAt: nil, createdAt: now)
        data.reservations.append(res)
        return res
    }

    /// Oda pasife alınınca başlamamış rezervasyonları iptal eder (ceza yazılmaz), sayısını döndürür.
    /// Başlamış olanlara dokunulmaz: öğrenci o an odada olabilir.
    public mutating func cancelFutureReservations(room roomId: Int, now: Date) -> Int {
        var count = 0
        for r in data.reservations where r.roomId == roomId && r.status == .pending && now < r.start {
            update(r.id) { $0.status = .cancelled }
            count += 1
        }
        return count
    }

    public mutating func cancelReservation(user userId: Int, reservation resId: Int, now: Date) throws {
        guard let res = reservation(resId) else { throw LibraryError.notFound }
        guard res.userId == userId else { throw LibraryError.permissionDenied }
        guard Rules.canCancel(res.status, start: res.start, now: now) else {
            throw LibraryError.rule("Yalnızca başlamamış rezervasyon iptal edilebilir.")
        }
        update(resId) { $0.status = .cancelled }
    }

    public mutating func checkIn(user userId: Int, reservation resId: Int, code: String, now: Date) throws {
        guard let res = reservation(resId) else { throw LibraryError.notFound }
        guard res.userId == userId, user(userId)?.isStudent == true else { throw LibraryError.permissionDenied }
        expireNoShows(now: now)
        let current = reservation(resId)!
        guard Rules.canCheckIn(current.status, start: current.start, now: now) else {
            throw LibraryError.rule("Check-in yalnızca başlangıçtan sonraki ilk 15 dakikada yapılabilir.")
        }
        guard code.trimmingCharacters(in: .whitespaces) == room(current.roomId)?.code else {
            throw LibraryError.rule("Oda kodu yanlış.")
        }
        update(resId) { $0.status = .checkedIn; $0.checkedInAt = now }
    }

    // MARK: - Oda yönetimi (US-7)

    /// Odayı ekler ya da günceller. Aktif oda pasife alınınca başlamamış rezervasyonlar iptal edilir;
    /// dönen sayı görevliye gösterilir.
    @discardableResult
    public mutating func saveRoom(id: Int?, name: String, capacity: Int?, code: String, isActive: Bool,
                                  by userId: Int, now: Date) throws -> (room: Room, cancelled: Int) {
        guard user(userId)?.isLibraryStaff == true else { throw LibraryError.permissionDenied }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { throw LibraryError.rule("Oda adı gerekli.") }
        if name.count > 60 { throw LibraryError.rule("Oda adı en fazla 60 karakter olabilir.") }
        if data.rooms.contains(where: { $0.name == name && $0.id != id }) {
            throw LibraryError.rule("Bu adla bir oda zaten var.")
        }
        guard let capacity else { throw LibraryError.rule("Kapasite gerekli.") }
        if capacity < 1 { throw LibraryError.rule("Kapasite en az 1 olmalı.") }
        if code.isEmpty { throw LibraryError.rule("Check-in kodu gerekli.") }
        if code.count > 10 { throw LibraryError.rule("Check-in kodu en fazla 10 karakter olabilir.") }

        if let id, let i = data.rooms.firstIndex(where: { $0.id == id }) {
            let wasActive = data.rooms[i].isActive
            data.rooms[i].name = name
            data.rooms[i].capacity = capacity
            data.rooms[i].code = code
            data.rooms[i].isActive = isActive
            let saved = data.rooms[i]
            let n = (wasActive && !isActive) ? cancelFutureReservations(room: id, now: now) : 0
            return (saved, n)
        }
        let room = Room(id: newId(), name: name, capacity: capacity, code: code, isActive: isActive)
        data.rooms.append(room)
        return (room, 0)
    }

    public mutating func deleteRoom(_ roomId: Int, by userId: Int) throws {
        guard user(userId)?.isLibraryStaff == true else { throw LibraryError.permissionDenied }
        if data.reservations.contains(where: { $0.roomId == roomId }) {
            throw LibraryError.rule("Rezervasyonu olan oda silinemez; pasife alın.")
        }
        data.rooms.removeAll { $0.id == roomId }
    }

    // MARK: - Hesaplar

    @discardableResult
    public mutating func signup(firstName: String, username: String, email: String, studentNumber: String,
                                password1: String, password2: String, now: Date) throws -> User {
        let firstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = studentNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if firstName.isEmpty || username.isEmpty || email.isEmpty || number.isEmpty || password1.isEmpty {
            throw LibraryError.rule("Bütün alanları doldurun.")
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "@.+-_"))
        if username.count > 150 || username.unicodeScalars.contains(where: { !allowed.contains($0) }) {
            throw LibraryError.rule("Kullanıcı adı yalnızca harf, rakam ve @/./+/-/_ içerebilir.")
        }
        if data.users.contains(where: { $0.username.lowercased() == username.lowercased() }) {
            throw LibraryError.rule("Bu kullanıcı adı ile bir kullanıcı zaten mevcut.")
        }
        if !Self.isValidEmail(email) { throw LibraryError.rule("Geçerli bir e-posta adresi girin.") }
        if data.users.contains(where: { $0.email.lowercased() == email.lowercased() }) {
            throw LibraryError.rule("Bu e-posta adresiyle kayıtlı bir hesap zaten var.")
        }
        if number.count > 20 { throw LibraryError.rule("Öğrenci numarası en fazla 20 karakter olabilir.") }
        if data.users.contains(where: { $0.studentNumber == number }) {
            throw LibraryError.rule("Bu öğrenci numarasıyla kayıtlı bir hesap zaten var.")
        }
        if password1 != password2 { throw LibraryError.rule("İki parola alanı eşleşmedi.") }
        if let p = Password.problem(password1, username: username, email: email) { throw LibraryError.rule(p) }
        // Rol burada sabitlenir: kayıt ekranından görevli hesabı açılamaz.
        return addUser(username: username, firstName: firstName, email: email, studentNumber: number,
                       role: .student, password: password1, now: now)
    }

    @discardableResult
    public mutating func addUser(username: String, firstName: String, email: String, studentNumber: String?,
                                 role: Role, password: String, now: Date) -> User {
        let salt = Password.makeSalt()
        let user = User(id: newId(), username: username, firstName: firstName, email: email,
                        studentNumber: role == .student ? studentNumber : nil, role: role,
                        passwordHash: Password.hash(password, salt: salt), salt: salt, dateJoined: now)
        data.users.append(user)
        return user
    }

    /// Doğru kullanıcı adı ve parolada kullanıcıyı döndürür.
    public func authenticate(username: String, password: String) -> User? {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let u = data.users.first(where: { $0.username.lowercased() == name }) else { return nil }
        return Password.verify(password, salt: u.salt, hash: u.passwordHash) ? u : nil
    }

    public mutating func changePassword(user userId: Int, old: String, new1: String, new2: String) throws {
        guard let i = data.users.firstIndex(where: { $0.id == userId }) else { throw LibraryError.notFound }
        let u = data.users[i]
        guard Password.verify(old, salt: u.salt, hash: u.passwordHash) else {
            throw LibraryError.rule("Eski parolanız hatalı girildi. Lütfen tekrar girin.")
        }
        if new1 != new2 { throw LibraryError.rule("İki parola alanı eşleşmedi.") }
        if let p = Password.problem(new1, username: u.username, email: u.email) { throw LibraryError.rule(p) }
        let salt = Password.makeSalt()
        data.users[i].salt = salt
        data.users[i].passwordHash = Password.hash(new1, salt: salt)
    }

    static func isValidEmail(_ s: String) -> Bool {
        let parts = s.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."),
              !parts[1].hasPrefix("."), !parts[1].hasSuffix("."), !s.contains(" ") else { return false }
        return true
    }
}

/// Ekrandaki tarih/saat biçimleri (Django şablonlarındaki "d.m.Y H:i").
public enum Format {
    public static func dateTime(_ d: Date) -> String {
        let c = Rules.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        return String(format: "%02d.%02d.%04d %02d:%02d", c.day!, c.month!, c.year!, c.hour!, c.minute!)
    }

    private static let months = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz",
                                 "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]
    private static let weekdays = ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]

    public static func monthShort(_ d: Day) -> String { String(months[d.month - 1].prefix(3)) }
    public static func weekday(_ d: Day) -> String { weekdays[Rules.calendar.component(.weekday, from: d.date()) - 1] }
    public static func weekdayShort(_ d: Day) -> String { String(weekday(d).prefix(3)) }
    /// "7 Aralık Pazartesi"
    public static func long(_ d: Day) -> String { "\(d.day) \(months[d.month - 1]) \(weekday(d))" }
}
