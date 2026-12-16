import Foundation

// View'lardaki hesapların karşılığı (rooms/views.py, reservations/views.py, accounts/views.py).
// Hepsi okuma; çağırmadan önce `expireNoShows(now:)` çağrılmalı (Django'da her sayfa açılışında olduğu gibi).

public struct RoomCardInfo: Identifiable, Sendable {
    public var room: Room
    public var freeToday: Int
    public var freePct: Int
    public var id: Int { room.id }
}

public struct SlotInfo: Identifiable, Sendable {
    public var hour: Int
    public var taken: Bool
    public var past: Bool
    public var id: Int { hour }
    public var isFree: Bool { !taken && !past }
}

public struct ReservationRow: Identifiable, Sendable {
    public var reservation: Reservation
    public var room: Room?
    public var canCancel: Bool
    public var canCheckIn: Bool
    public var upcoming: Bool
    /// Check-in penceresinin kapanmasına kalan dakika
    public var checkinLeft: Int?
    public var id: Int { reservation.id }
}

public struct ProfileStats: Sendable {
    public var noShows: Int
    public var until: Date?
    public var total: Int
    public var upcoming: Int
    public var checkedIn: Int
    public var cancelled: Int
}

public struct Dashboard: Sendable {
    public struct RoomNow: Identifiable, Sendable {
        public var room: Room
        public var current: Reservation?
        public var user: User?
        public var minutesLeft: Int?
        public var id: Int { room.id }
    }
    public struct GridRow: Identifiable, Sendable {
        public var room: Room
        /// Saat → o saati kapsayan etkin rezervasyon (iptaller hariç)
        public var cells: [Int: Reservation]
        public var id: Int { room.id }
    }
    public struct Restricted: Identifiable, Sendable {
        public var user: User
        public var until: Date
        public var id: Int { user.id }
    }

    public var status: [RoomNow]
    public var busyCount: Int
    public var roomCount: Int
    public var freeCount: Int
    public var busyText: String
    public var grid: [GridRow]
    public var dayItems: [Reservation]
    public var noShows: [Reservation]
    public var restricted: [Restricted]
}

extension Library {
    /// Oda listesi kartlarında "bugün kalan boş dilim".
    public func roomCards(now: Date) -> (cards: [RoomCardInfo], openLeft: Int) {
        let today = Day(now)
        let open = Rules.hours.filter { !Rules.isPastSlot(today, $0, now: now) }
        let dayLen = Rules.closeHour - Rules.openHour
        let cards = activeRooms.map { room -> RoomCardInfo in
            let taken = takenHours(room: room.id, day: today)
            let free = open.filter { !taken.contains($0) }.count
            return RoomCardInfo(room: room, freeToday: free,
                                freePct: Int((100.0 * Double(free) / Double(dayLen)).rounded()))
        }
        return (cards, open.count)
    }

    /// Bugünden 7 gün sonrasına kadar 8 gün.
    public func bookableDays(now: Date) -> [Day] {
        let today = Day(now)
        return (0...Rules.maxDaysAhead).map { today.adding(days: $0) }
    }

    public func clampDay(_ day: Day, now: Date) -> Day {
        let today = Day(now)
        return max(today, min(day, today.adding(days: Rules.maxDaysAhead)))
    }

    public func slots(room roomId: Int, day: Day, now: Date) -> [SlotInfo] {
        let taken = takenHours(room: roomId, day: day)
        return Rules.hours.map { SlotInfo(hour: $0, taken: taken.contains($0), past: Rules.isPastSlot(day, $0, now: now)) }
    }

    public func myReservations(user userId: Int, now: Date) -> (upcoming: [ReservationRow], past: [ReservationRow]) {
        let items = data.reservations.filter { $0.userId == userId }
            .sorted { ($0.date, $0.startHour) > ($1.date, $1.startHour) }
        let rows = items.map { r -> ReservationRow in
            let canCheckIn = Rules.canCheckIn(r.status, start: r.start, now: now)
            let left = canCheckIn
                ? max(0, Int(r.start.addingTimeInterval(Rules.checkinWindow).timeIntervalSince(now) / 60)) : nil
            return ReservationRow(reservation: r, room: room(r.roomId),
                                  canCancel: Rules.canCancel(r.status, start: r.start, now: now),
                                  canCheckIn: canCheckIn,
                                  // yaklaşan: bitmemiş ve iptal/gelmeme olmamış
                                  upcoming: r.status.holdsSlot && r.end > now,
                                  checkinLeft: left)
        }
        let upcoming = rows.filter(\.upcoming).sorted { $0.reservation.start < $1.reservation.start }
        return (upcoming, rows.filter { !$0.upcoming })
    }

    public func profileStats(user userId: Int, now: Date) -> ProfileStats {
        let items = data.reservations.filter { $0.userId == userId }
        return ProfileStats(
            noShows: recentNoShowCount(user: userId, now: now),
            until: restrictionEnd(user: userId, now: now),
            total: items.count,
            upcoming: items.filter { $0.status.holdsSlot && $0.end > now }.count,
            checkedIn: items.filter { $0.status == .checkedIn }.count,
            cancelled: items.filter { $0.status == .cancelled }.count)
    }

    public func dashboard(day: Day, now: Date) -> Dashboard {
        let today = Day(now)
        let rooms = activeRooms
        var busy: [Int: Reservation] = [:]
        for r in data.reservations where r.date == today && r.status.holdsSlot && r.start <= now && now < r.end {
            busy[r.roomId] = r
        }
        let status = rooms.map { room -> Dashboard.RoomNow in
            let cur = busy[room.id]
            return Dashboard.RoomNow(room: room, current: cur, user: cur.flatMap { user($0.userId) },
                                     minutesLeft: cur.map { Int($0.end.timeIntervalSince(now) / 60) })
        }
        // Gelmeme sonrası boşalan saate yeni rezervasyon geldiyse etkin olan gösterilir.
        let rank: [ReservationStatus: Int] = [.checkedIn: 0, .pending: 1, .noShow: 2]
        let roomIds = Set(rooms.map(\.id))
        let dayItems = data.reservations.filter { $0.date == day && roomIds.contains($0.roomId) }
        let grid = rooms.map { room -> Dashboard.GridRow in
            var cells: [Int: Reservation] = [:]
            for r in dayItems.filter({ $0.roomId == room.id }).sorted(by: { $0.startHour < $1.startHour })
            where r.status != .cancelled {
                for h in r.hours where cells[h] == nil || rank[r.status]! < rank[cells[h]!.status]! {
                    cells[h] = r
                }
            }
            return Dashboard.GridRow(room: room, cells: cells)
        }
        let roomName = { (id: Int) in self.room(id)?.name ?? "" }
        let sortedDay = dayItems.sorted { ($0.startHour, roomName($0.roomId)) < ($1.startHour, roomName($1.roomId)) }
        let since = Day(now.addingTimeInterval(-30 * 86_400))
        let noShows = data.reservations.filter { $0.status == .noShow && $0.date >= since }
            .sorted { ($0.date, $0.startHour) > ($1.date, $1.startHour) }
        let restricted = data.users.filter(\.isStudent).compactMap { u -> Dashboard.Restricted? in
            restrictionEnd(user: u.id, now: now).map { Dashboard.Restricted(user: u, until: $0) }
        }
        return Dashboard(status: status, busyCount: busy.count, roomCount: rooms.count,
                         freeCount: rooms.count - busy.count, busyText: Rules.possessive(busy.count),
                         grid: grid, dayItems: sortedDay, noShows: noShows, restricted: restricted)
    }
}
