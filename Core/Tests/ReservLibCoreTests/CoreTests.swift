import XCTest
@testable import ReservLibCore

// Django testlerinin (reservations/test_*.py, rooms/tests.py, accounts/tests.py) Swift karşılıkları.
// Saat hep sabit: 7 Aralık 2026, İstanbul.

private var cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
    return c
}()

private func dt(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

private let DAY = Day(2026, 12, 7)
private let EARLY = dt(2026, 12, 7, 7)
private let NOW = dt(2026, 12, 7, 10, 30)

class Base: XCTestCase {
    var lib = Library()
    var u1 = 0, u2 = 0, staff = 0, room = 0

    override func setUp() {
        Rules.calendar = cal
        lib = Library()
        u1 = lib.addUser(username: "a", firstName: "A", email: "a@x.com", studentNumber: "1", role: .student,
                         password: "parola123", now: EARLY).id
        u2 = lib.addUser(username: "b", firstName: "B", email: "b@x.com", studentNumber: "2", role: .student,
                         password: "parola123", now: EARLY).id
        staff = lib.addUser(username: "g", firstName: "G", email: "g@x.com", studentNumber: nil, role: .staff,
                            password: "parola123", now: EARLY).id
        room = try! lib.saveRoom(id: nil, name: "Oda 1", capacity: 6, code: "4321", isActive: true,
                                 by: staff, now: EARLY).room.id
    }

    @discardableResult
    func book(_ user: Int? = nil, hour: Int = 10, dur: Int = 1, day: Day = DAY, now: Date = EARLY) throws -> Reservation {
        try lib.createReservation(user: user ?? u1, room: room, day: day, startHour: hour, duration: dur, now: now)
    }

    func status(_ id: Int) -> ReservationStatus { lib.reservation(id)!.status }

    func assertRule(_ block: () throws -> Void, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try block(), file: file, line: line) { e in
            guard case LibraryError.rule = e else { return XCTFail("rule hatası bekleniyordu: \(e)", file: file, line: line) }
        }
    }

    func assertDenied(_ block: () throws -> Void, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try block(), file: file, line: line) { e in
            XCTAssertEqual(e as? LibraryError, .permissionDenied, file: file, line: line)
        }
    }
}

// MARK: - US-3 / US-4

final class ReservationRulesTests: Base {
    func testReservationTakesEveryHour() throws {
        let r = try book(hour: 10, dur: 3)
        XCTAssertEqual(r.status, .pending)
        XCTAssertEqual(lib.takenHours(room: room, day: DAY), [10, 11, 12])
    }

    func testConflictRejected() throws {
        try book(hour: 10, dur: 2)
        assertRule { try book(u2, hour: 11) }
    }

    func testDurationAndOpeningHours() throws {
        for (hour, dur) in [(10, 4), (10, 0), (7, 1), (21, 2)] { assertRule { try book(hour: hour, dur: dur) } }
        try book(hour: 21, dur: 1)  // son dilim 21.00-22.00
    }

    func testDailyLimit() throws {
        try book(hour: 9, dur: 3)
        assertRule { try book(hour: 14) }
    }

    func testMax7Days() throws {
        assertRule { try book(day: DAY.adding(days: 8)) }
        try book(day: DAY.adding(days: 7))
    }

    func testPastDayRejected() {
        assertRule { try book(day: DAY.adding(days: -1)) }
    }

    func testCurrentHourRejectedAfterCheckinWindow() {
        assertRule { try book(hour: 10, now: dt(2026, 12, 7, 10, 20)) }
        XCTAssertTrue(lib.data.reservations.isEmpty)
    }

    func testCannotReserveInactiveRoom() throws {
        try lib.saveRoom(id: room, name: "Oda 1", capacity: 6, code: "4321", isActive: false, by: staff, now: EARLY)
        assertRule { try book(hour: 10) }
    }

    func testStaffCannotReserve() {
        assertDenied { try book(staff) }
    }

    func testCannotCancelOthers() throws {
        let r = try book(hour: 10)
        assertDenied { try lib.cancelReservation(user: u2, reservation: r.id, now: EARLY) }
    }

    func testCannotCancelAfterStart() throws {
        let r = try book(hour: 10)
        assertRule { try lib.cancelReservation(user: u1, reservation: r.id, now: dt(2026, 12, 7, 10)) }
        XCTAssertEqual(status(r.id), .pending)
    }

    func testCancelFreesSlot() throws {
        let r = try book(hour: 10)
        try lib.cancelReservation(user: u1, reservation: r.id, now: EARLY)
        XCTAssertEqual(status(r.id), .cancelled)
        XCTAssertTrue(lib.takenHours(room: room, day: DAY).isEmpty)
        try book(u2, hour: 10)
    }

    func testCancelledHoursDoNotCountForDailyLimit() throws {
        let r = try book(hour: 9, dur: 3)
        try lib.cancelReservation(user: u1, reservation: r.id, now: EARLY)
        try book(hour: 14, dur: 3)
    }
}

// MARK: - US-5 / US-6

final class CheckInTests: Base {
    func testCheckin15OK16Rejected() throws {
        let r = try book(hour: 10)
        try lib.checkIn(user: u1, reservation: r.id, code: "4321", now: r.start.addingTimeInterval(15 * 60))
        XCTAssertEqual(status(r.id), .checkedIn)
        let r2 = try book(u2, hour: 12)
        assertRule { try lib.checkIn(user: u2, reservation: r2.id, code: "4321", now: r2.start.addingTimeInterval(16 * 60)) }
    }

    func testCheckinTooEarlyRejected() throws {
        let r = try book(hour: 10)
        assertRule { try lib.checkIn(user: u1, reservation: r.id, code: "4321", now: r.start.addingTimeInterval(-60)) }
    }

    func testWrongCode() throws {
        let r = try book(hour: 10)
        assertRule { try lib.checkIn(user: u1, reservation: r.id, code: "0000", now: r.start) }
        XCTAssertEqual(status(r.id), .pending)
    }

    func testOnlyOwnerCanCheckIn() throws {
        let r = try book(hour: 10)
        for other in [u2, staff] {
            assertDenied { try lib.checkIn(user: other, reservation: r.id, code: "4321", now: r.start) }
        }
    }

    func testCurrentHourAllowedWithinCheckinWindow() throws {
        let now = dt(2026, 12, 7, 10, 10)
        let r = try book(hour: 10, now: now)
        try lib.checkIn(user: u1, reservation: r.id, code: "4321", now: now)
        XCTAssertEqual(status(r.id), .checkedIn)
    }

    func testNoShowBoundaries141516() {
        let start = dt(2026, 12, 7, 10)
        XCTAssertFalse(Rules.isNoShow(.pending, start: start, now: start.addingTimeInterval(14 * 60)))
        XCTAssertFalse(Rules.isNoShow(.pending, start: start, now: start.addingTimeInterval(15 * 60)))
        XCTAssertTrue(Rules.isNoShow(.pending, start: start, now: start.addingTimeInterval(16 * 60)))
        XCTAssertFalse(Rules.isNoShow(.checkedIn, start: start, now: start.addingTimeInterval(16 * 60)))
    }

    func testNoShowFreesSlot() throws {
        // 10.00-12.00 rezervasyonu gelinmeyince oda kalan süre (11.00) için başkasına açılır
        let r = try book(hour: 10, dur: 2)
        let late = r.start.addingTimeInterval(16 * 60)
        lib.expireNoShows(now: late)
        XCTAssertEqual(status(r.id), .noShow)
        XCTAssertTrue(lib.takenHours(room: room, day: DAY).isEmpty)
        try book(u2, hour: 11, now: late)
    }

    func testEachNoShowIncrementsCount() throws {
        try book(hour: 9)
        try book(hour: 11)
        let late = dt(2026, 12, 7, 11, 16)
        lib.expireNoShows(now: late)
        XCTAssertEqual(lib.recentNoShowCount(user: u1, now: late), 2)
    }

    func testCancelDoesNotCountAsNoShow() throws {
        let r = try book(hour: 10)
        try lib.cancelReservation(user: u1, reservation: r.id, now: EARLY)
        let late = dt(2026, 12, 7, 11)
        lib.expireNoShows(now: late)
        XCTAssertEqual(lib.recentNoShowCount(user: u1, now: late), 0)
        XCTAssertNil(lib.restrictionEnd(user: u1, now: late))
    }
}

final class RestrictionTests: Base {
    func testRestrictionAfterThirdNoShow() throws {
        var last = EARLY
        for i in 0..<3 {
            let d = DAY.adding(days: i)
            let r = try book(day: d, now: dt(d.year, d.month, d.day, 7))
            last = r.start.addingTimeInterval(16 * 60)
            lib.expireNoShows(now: last)
        }
        assertRule { try book(day: DAY.adding(days: 4), now: last) }
        // bitiş: 3. gelmeme (9 Aralık 10.00) + 15 dk + 7 gün
        XCTAssertEqual(lib.restrictionEnd(user: u1, now: last), dt(2026, 12, 16, 10, 15))
    }

    func testRestrictionNotLiftedWhenOldestNoShowAgesOut() {
        // 1, 29, 30 Kasım gelmeme: kısıt 7 Aralık'a kadar sürmeli; 1 Kasım 30 günü doldurunca kalkmamalı
        let starts = [dt(2026, 11, 1, 10), dt(2026, 11, 29, 10), dt(2026, 11, 30, 10)]
        let until = dt(2026, 12, 7, 10, 15)
        XCTAssertEqual(Rules.restrictedUntil(starts, now: dt(2026, 11, 30, 12)), until)
        XCTAssertEqual(Rules.restrictedUntil(starts, now: dt(2026, 12, 2, 12)), until)
        XCTAssertNil(Rules.restrictedUntil(starts, now: dt(2026, 12, 7, 10, 16)))
    }

    func testNoRestrictionWhenNoShowsSpreadOver30Days() {
        let starts = [dt(2026, 11, 1, 10), dt(2026, 11, 15, 10), dt(2026, 12, 5, 10)]
        XCTAssertNil(Rules.restrictedUntil(starts, now: dt(2026, 12, 5, 12)))
    }

    func testNoShowCountUsesSame30DaysAsRestriction() {
        let now = dt(2026, 12, 7, 9)
        let starts = [now.addingTimeInterval(-(30 * 86_400 + 3600)), now.addingTimeInterval(-86_400)]
        XCTAssertEqual(Rules.recentNoShowCount(starts, now: now), 1)
    }
}

// MARK: - US-7 oda yönetimi

final class RoomManageTests: Base {
    func testStudentCannotManageRooms() {
        assertDenied { try lib.saveRoom(id: nil, name: "X", capacity: 2, code: "1", isActive: true, by: u1, now: EARLY) }
        assertDenied { try lib.deleteRoom(room, by: u1) }
    }

    func testDuplicateNameRequiredFieldsAndCapacity() {
        assertRule { try lib.saveRoom(id: nil, name: "Oda 1", capacity: 2, code: "1", isActive: true, by: staff, now: EARLY) }
        assertRule { try lib.saveRoom(id: nil, name: "", capacity: 2, code: "1", isActive: true, by: staff, now: EARLY) }
        assertRule { try lib.saveRoom(id: nil, name: "Y", capacity: nil, code: "1", isActive: true, by: staff, now: EARLY) }
        assertRule { try lib.saveRoom(id: nil, name: "Y", capacity: 0, code: "1", isActive: true, by: staff, now: EARLY) }
        assertRule { try lib.saveRoom(id: nil, name: "Y", capacity: 2, code: " ", isActive: true, by: staff, now: EARLY) }
    }

    func testStaffEditsRoomKeepingOwnName() throws {
        try lib.saveRoom(id: room, name: "Oda 1", capacity: 9, code: "9999", isActive: true, by: staff, now: EARLY)
        XCTAssertEqual(lib.room(room)?.capacity, 9)
        XCTAssertEqual(lib.room(room)?.code, "9999")
    }

    func testRoomWithReservationsCannotBeDeleted() throws {
        let empty = try lib.saveRoom(id: nil, name: "Boş", capacity: 2, code: "1", isActive: true, by: staff, now: EARLY).room
        try book()
        assertRule { try lib.deleteRoom(room, by: staff) }
        try lib.deleteRoom(empty.id, by: staff)
        XCTAssertNil(lib.room(empty.id))
    }

    func testDeactivatingCancelsOnlyFutureReservations() throws {
        let now = dt(2026, 12, 7, 10, 5)
        let started = try book(hour: 10, now: now)
        let future = try book(u2, hour: 14, now: now)
        let res = try lib.saveRoom(id: room, name: "Oda 1", capacity: 6, code: "4321", isActive: false, by: staff, now: now)
        XCTAssertEqual(res.cancelled, 1)
        XCTAssertEqual(status(started.id), .pending)
        XCTAssertEqual(status(future.id), .cancelled)
        XCTAssertNil(lib.restrictionEnd(user: u2, now: now))
        XCTAssertEqual(lib.recentNoShowCount(user: u2, now: now), 0)
    }

    func testEditingAlreadyInactiveRoomCancelsNothing() throws {
        try lib.saveRoom(id: room, name: "Oda 1", capacity: 6, code: "4321", isActive: false, by: staff, now: EARLY)
        let n = try lib.saveRoom(id: room, name: "Oda 1", capacity: 7, code: "4321", isActive: false, by: staff, now: EARLY).cancelled
        XCTAssertEqual(n, 0)
    }
}

// MARK: - US-1 / US-9 hesaplar

final class AccountTests: Base {
    func testSignupCreatesStudentWithHashedPassword() throws {
        let u = try lib.signup(firstName: "Yeni", username: "yeni", email: "yeni@x.com", studentNumber: "99",
                               password1: "guclu-Parola9", password2: "guclu-Parola9", now: EARLY)
        XCTAssertEqual(u.role, .student)
        XCTAssertNotEqual(u.passwordHash, "guclu-Parola9")
        XCTAssertEqual(lib.authenticate(username: "yeni", password: "guclu-Parola9")?.id, u.id)
        XCTAssertNil(lib.authenticate(username: "yeni", password: "yanlis-parola"))
    }

    func testDuplicateEmailUsernameAndNumberRejected() {
        assertRule { try lib.signup(firstName: "X", username: "c", email: "a@x.com", studentNumber: "50",
                                    password1: "guclu-Parola9", password2: "guclu-Parola9", now: EARLY) }
        assertRule { try lib.signup(firstName: "X", username: "c", email: "c@x.com", studentNumber: "1",
                                    password1: "guclu-Parola9", password2: "guclu-Parola9", now: EARLY) }
        assertRule { try lib.signup(firstName: "X", username: "A", email: "c@x.com", studentNumber: "50",
                                    password1: "guclu-Parola9", password2: "guclu-Parola9", now: EARLY) }
    }

    func testWeakOrMismatchedPasswordRejected() {
        for (p1, p2) in [("kisa1", "kisa1"), ("12345678901", "12345678901"), ("guclu-Parola9", "guclu-Parola8"),
                         ("password1", "password1")] {
            assertRule { try lib.signup(firstName: "X", username: "c", email: "c@x.com", studentNumber: "50",
                                        password1: p1, password2: p2, now: EARLY) }
        }
    }

    func testPasswordChange() throws {
        assertRule { try lib.changePassword(user: u1, old: "yanlis", new1: "yeni-Parola7", new2: "yeni-Parola7") }
        try lib.changePassword(user: u1, old: "parola123", new1: "yeni-Parola7", new2: "yeni-Parola7")
        XCTAssertNil(lib.authenticate(username: "a", password: "parola123"))
        XCTAssertNotNil(lib.authenticate(username: "a", password: "yeni-Parola7"))
    }

    func testProfileStats() throws {
        let r = try book(hour: 9)
        try book(hour: 14)
        try lib.cancelReservation(user: u1, reservation: r.id, now: EARLY)
        let s = lib.profileStats(user: u1, now: EARLY)
        XCTAssertEqual(s.total, 2)
        XCTAssertEqual(s.upcoming, 1)
        XCTAssertEqual(s.cancelled, 1)
        XCTAssertEqual(s.noShows, 0)
        XCTAssertNil(s.until)
    }

    func testPersistenceRoundTrip() throws {
        try book(hour: 9)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reservlib-test-\(UUID()).json")
        try lib.save(to: url)
        let loaded = Library.load(from: url)
        XCTAssertEqual(loaded.data.reservations, lib.data.reservations)
        XCTAssertNotNil(loaded.authenticate(username: "a", password: "parola123"))
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - US-2 boş saatler, US-8 görevli ekranı

final class QueryTests: Base {
    func testHourlySlotsAndPastMarks() throws {
        try book(u2, hour: 14, dur: 2, now: EARLY)
        let s = lib.slots(room: room, day: DAY, now: NOW)
        XCTAssertEqual(s.map(\.hour), Array(8..<22))
        XCTAssertTrue(s.first { $0.hour == 10 }!.past)      // 10.30'da 10.00 penceresi kapandı
        XCTAssertTrue(s.first { $0.hour == 14 }!.taken)
        XCTAssertTrue(s.first { $0.hour == 16 }!.isFree)
    }

    func testRoomCardsCountFreeSlotsToday() throws {
        try book(u2, hour: 14, dur: 2, now: EARLY)
        let (cards, openLeft) = lib.roomCards(now: NOW)
        XCTAssertEqual(openLeft, 11)                       // 11.00 … 21.00
        XCTAssertEqual(cards.first?.freeToday, 9)
        XCTAssertEqual(cards.first?.freePct, 64)
    }

    func testDaysLimitedToNext7() {
        XCTAssertEqual(lib.bookableDays(now: NOW).count, 8)
        XCTAssertEqual(lib.clampDay(DAY.adding(days: 30), now: NOW), DAY.adding(days: 7))
        XCTAssertEqual(lib.clampDay(DAY.adding(days: -3), now: NOW), DAY)
    }

    func testMyReservationsUpcomingPastAndCheckinMinutes() throws {
        let now = dt(2026, 12, 7, 10, 4)
        let r = try book(hour: 10, now: now)
        let later = try book(hour: 15, now: now)
        let (up, past) = lib.myReservations(user: u1, now: now)
        XCTAssertEqual(up.map(\.id), [r.id, later.id])
        XCTAssertTrue(up[0].canCheckIn)
        XCTAssertEqual(up[0].checkinLeft, 11)
        XCTAssertTrue(up[1].canCancel)
        XCTAssertTrue(past.isEmpty)
    }

    func testDashboardOccupancyRemainingTimeAndLists() throws {
        let other = try lib.saveRoom(id: nil, name: "Oda 2", capacity: 4, code: "1", isActive: true, by: staff, now: EARLY).room
        let r = try book(hour: 10, dur: 2)
        try lib.checkIn(user: u1, reservation: r.id, code: "4321", now: dt(2026, 12, 7, 10, 5))
        _ = try lib.createReservation(user: u2, room: other.id, day: DAY, startHour: 9, duration: 1, now: EARLY)
        lib.expireNoShows(now: NOW)
        let d = lib.dashboard(day: DAY, now: NOW)
        XCTAssertEqual(d.busyCount, 1)
        XCTAssertEqual(d.busyText, "1'i")
        XCTAssertEqual(d.freeCount, 1)
        XCTAssertEqual(d.status.first { $0.room.id == room }?.minutesLeft, 90)
        XCTAssertEqual(d.noShows.count, 1)
        XCTAssertEqual(d.grid.first { $0.room.id == other.id }?.cells[9]?.status, .noShow)
        XCTAssertEqual(d.grid.first { $0.room.id == room }?.cells[11]?.status, .checkedIn)
        XCTAssertEqual(d.dayItems.count, 2)
    }

    func testGridPrefersActiveReservationOverNoShow() throws {
        let r = try book(hour: 10, dur: 2)
        let late = dt(2026, 12, 7, 10, 20)
        lib.expireNoShows(now: late)
        let newer = try book(u2, hour: 11, now: late)
        let cells = lib.dashboard(day: DAY, now: late).grid[0].cells
        XCTAssertEqual(cells[10]?.id, r.id)
        XCTAssertEqual(cells[11]?.id, newer.id)
    }

    func testPossessiveSuffix() {
        let cases = [0: "0'ı", 1: "1'i", 2: "2'si", 3: "3'ü", 4: "4'ü", 5: "5'i", 6: "6'sı", 7: "7'si", 8: "8'i",
                     9: "9'u", 10: "10'u", 20: "20'si", 30: "30'u", 40: "40'ı", 50: "50'si", 60: "60'ı",
                     70: "70'i", 80: "80'i", 90: "90'ı", 100: "100'ü", 1000: "1000'i", 23: "23'ü"]
        for (n, want) in cases { XCTAssertEqual(Rules.possessive(n), want) }
    }
}

// MARK: - demo verisi

final class DemoTests: XCTestCase {
    override func setUp() { Rules.calendar = cal }

    func testSeedScenariosAtTenPastTen() {
        var lib = Library()
        let now = dt(2026, 12, 7, 10, 10)
        Demo.seed(&lib, now: now)
        lib.expireNoShows(now: now)
        let id = { (n: String) in lib.data.users.first { $0.username == n }!.id }
        XCTAssertEqual(lib.data.rooms.count, 4)
        XCTAssertNotNil(lib.authenticate(username: "gorevli", password: Demo.password))
        XCTAssertTrue(lib.myReservations(user: id("ayse"), now: now).upcoming.contains { $0.canCheckIn })
        XCTAssertEqual(lib.recentNoShowCount(user: id("mehmet"), now: now), 1)   // 9.00 gelinmedi
        XCTAssertNotNil(lib.restrictionEnd(user: id("can"), now: now))
        XCTAssertEqual(lib.dashboard(day: Day(now), now: now).busyCount, 2)       // ayse (bekliyor) + elif
        // tekrar yüklemek kopya üretmez
        let before = lib.data.reservations.count
        Demo.seed(&lib, now: now)
        XCTAssertEqual(lib.data.reservations.count, before)
        XCTAssertEqual(lib.data.users.count, 5)
    }
}
