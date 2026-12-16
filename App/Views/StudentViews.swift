import ReservLibCore
import SwiftUI

// MARK: - US-2 odalar ve boş saatler

struct RoomListView: View {
    @Environment(AppStore.self) private var store
    var openMyReservations: () -> Void

    var body: some View {
        let (cards, openLeft) = store.lib.roomCards(now: store.now)
        ScrollView {
            VStack(spacing: 16) {
                PageHeader(eyebrow: "Çalışma odaları", title: "Hangi odada çalışmak istersin?",
                           subtitle: "Bir oda seç, 7 gün sonrasına kadar boş saatlerini gör ve 1–3 saatlik rezervasyon yap.")
                if let id = store.currentUserId, let until = store.lib.restrictionEnd(user: id, now: store.now) {
                    RestrictionNotice(until: until)
                }
                if cards.isEmpty {
                    EmptyState(symbol: "books.vertical",
                               text: "Henüz oda yok. Kütüphane görevlisi oda ekleyince burada görünecek.")
                }
                ForEach(Array(cards.enumerated()), id: \.element.id) { i, c in
                    NavigationLink(value: c.room.id) {
                        RoomCard(info: c, openLeft: openLeft, spine: Theme.spines[i % Theme.spines.count])
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("room.\(c.room.name)")
                }
            }
            .padding(20)
        }
        .paperBackground()
        .navigationTitle("Odalar").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Int.self) { RoomDetailView(roomId: $0, onReserved: openMyReservations) }
        .refreshable { store.refresh() }
        .onAppear { store.refresh() }
    }
}

struct RoomCard: View {
    var info: RoomCardInfo
    var openLeft: Int
    var spine: Color

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(spine).frame(width: 7)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(info.room.name).font(Theme.serif(20)).foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.muted)
                }
                HStack(spacing: 14) {
                    Label("\(info.room.capacity) kişilik", systemImage: "person.2")
                    if openLeft > 0 {
                        Text("Bugün **\(info.freeToday)** boş dilim")
                    } else {
                        Text("Bugünkü saatler bitti")
                    }
                }
                .font(.subheadline).foregroundStyle(Theme.muted)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.paperDeep)
                        Capsule().fill(Theme.primary).frame(width: g.size.width * CGFloat(info.freePct) / 100)
                    }
                }
                .frame(height: 7)
                .accessibilityLabel("Bugünün yüzde \(info.freePct)'i boş")
            }
            .padding(16)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
        .shadow(color: Theme.ink.opacity(0.07), radius: 8, y: 4)
    }
}

struct RestrictionNotice: View {
    var until: Date
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "hand.raised.fill").foregroundStyle(Theme.danger)
            Text("\(Format.dateTime(until)) tarihine kadar rezervasyon yapamazsınız.")
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.danger)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.dangerSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityIdentifier("restriction")
    }
}

struct RoomDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var roomId: Int
    var initialDay: Day?
    var onReserved: (() -> Void)?
    @State private var day: Day?
    @State private var start: Int?
    @State private var duration = 1

    var body: some View {
        if let room = store.lib.room(roomId), room.isActive || store.currentUser?.isLibraryStaff == true {
            content(room)
        } else {
            EmptyState(symbol: "questionmark.folder", text: "Oda bulunamadı ya da kullanıma kapalı.").padding(20)
        }
    }

    private func content(_ room: Room) -> some View {
        let now = store.now
        let day = store.lib.clampDay(self.day ?? initialDay ?? Day(now), now: now)
        let slots = store.lib.slots(room: room.id, day: day, now: now)
        let canReserve = store.currentUser?.isStudent == true
        let selection = start.flatMap { s in slots.first { $0.hour == s && $0.isFree } != nil ? s : nil }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(eyebrow: "Oda", title: room.name,
                           subtitle: "\(room.capacity) kişilik · saatler 08.00–22.00, 1 saatlik dilimler")
                DayTabs(days: store.lib.bookableDays(now: now), selected: day) { self.day = $0; start = nil }

                Card {
                    Text(Format.long(day)).font(Theme.serif(19)).foregroundStyle(Theme.ink)
                    Legend(showSelection: canReserve)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 8)], spacing: 8) {
                        ForEach(slots) { s in
                            SlotCell(slot: s, selected: selection.map { (s.hour >= $0) && (s.hour < $0 + duration) } ?? false,
                                     selectable: canReserve) {
                                withAnimation(.snappy) { start = s.hour }
                            }
                        }
                    }
                }

                if canReserve {
                    bookingCard(room: room, day: day, slots: slots, selection: selection)
                    RulesCard()
                } else {
                    Card {
                        Text("Görevli görünümü").font(.headline)
                        Text("Öğrenciler bu ekrandan rezervasyon yapar. Kimin rezerve ettiğini Doluluk ekranında görebilirsin.")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
            }
            .padding(20)
        }
        .paperBackground()
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bookingCard(room: Room, day: Day, slots: [SlotInfo], selection: Int?) -> some View {
        Card {
            Text("Rezervasyon yap").font(Theme.serif(19)).foregroundStyle(Theme.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(room.name) · \(Format.long(day))").font(.caption).foregroundStyle(Theme.muted)
                Text(selection.map { "\($0):00 – \($0 + duration):00" } ?? "Izgarada boş bir dilim seç")
                    .font(.title3.weight(.semibold)).foregroundStyle(selection == nil ? Theme.muted : Theme.ink)
                    .accessibilityIdentifier("booking.summary")
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            Text("Süre").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            Picker("Süre", selection: $duration) {
                ForEach(1...Rules.maxDuration, id: \.self) { Text("\($0) saat").tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("booking.duration")

            Button("Rezerve et") {
                guard let s = selection, let uid = store.currentUserId else { return }
                let now = store.now
                let d = duration
                if store.perform("Rezervasyon oluşturuldu.", { lib in
                    try lib.createReservation(user: uid, room: room.id, day: day, startHour: s, duration: d, now: now)
                }) {
                    start = nil
                    onReserved?()
                    dismiss()
                }
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(selection == nil)
            .opacity(selection == nil ? 0.5 : 1)
            .accessibilityIdentifier("booking.submit")
        }
    }
}

struct DayTabs: View {
    var days: [Day]
    var selected: Day
    var pick: (Day) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.element) { i, d in
                    let on = d == selected
                    Button { withAnimation(.snappy) { pick(d) } } label: {
                        VStack(spacing: 1) {
                            Text(i == 0 ? "Bugün" : i == 1 ? "Yarın" : Format.weekdayShort(d))
                                .font(.caption2.weight(.semibold))
                            Text("\(d.day)").font(Theme.serif(20, .bold))
                            Text(Format.monthShort(d)).font(.caption2)
                        }
                        .frame(width: 58, height: 70)
                        .foregroundStyle(on ? .white : Theme.ink)
                        .background(on ? Theme.ink : Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(on ? Theme.ink : Theme.line))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(Format.long(d))")
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("day.\(i)")
                }
            }
            .padding(.vertical, 2)
        }
    }
}

struct Legend: View {
    var showSelection: Bool
    var body: some View {
        HStack(spacing: 12) {
            item(Theme.freeBg, Theme.freeEdge, "Boş")
            item(Theme.takenBg, Theme.takenEdge, "Dolu")
            item(Theme.pastBg, Theme.line, "Geçti")
            if showSelection { item(Theme.accent, Theme.accent, "Seçimin") }
        }
        .font(.caption).foregroundStyle(Theme.muted)
        .accessibilityHidden(true)
    }

    private func item(_ fill: Color, _ edge: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3).fill(fill).frame(width: 12, height: 12)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(edge))
            Text(t)
        }
    }
}

struct SlotCell: View {
    var slot: SlotInfo
    var selected: Bool
    var selectable: Bool
    var tap: () -> Void

    var body: some View {
        let (bg, fg, edge, state): (Color, Color, Color, String) =
            selected ? (Theme.accent, Theme.ink, Theme.accent, "Seçildi")
            : slot.past ? (Theme.pastBg, Theme.pastInk, Theme.line, "Geçti")
            : slot.taken ? (Theme.takenBg, Theme.takenInk, Theme.takenEdge, "Dolu")
            : (Theme.freeBg, Theme.freeInk, Theme.freeEdge, selectable ? "Boş · seç" : "Boş")
        let label = VStack(alignment: .leading, spacing: 2) {
            Text("\(slot.hour):00–\(slot.hour + 1):00").font(.subheadline.weight(.semibold).monospacedDigit())
            Text(state).font(.caption2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .foregroundStyle(fg)
        .background(bg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(edge))
        .strikethrough(slot.past, color: Theme.pastInk.opacity(0.4))

        if slot.isFree && selectable {
            Button(action: tap) { label }.buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("slot.\(slot.hour)")
        } else {
            label.accessibilityElement(children: .combine).accessibilityIdentifier("slot.\(slot.hour)")
        }
    }
}

struct RulesCard: View {
    var body: some View {
        Card {
            Text("Kurallar").font(.headline).foregroundStyle(Theme.ink)
            VStack(alignment: .leading, spacing: 6) {
                rule("Günde toplam en fazla 3 saat.")
                rule("Başlangıçtan sonraki 15 dakika içinde odadaki kodla check-in yap; yapmazsan rezervasyon düşer.")
                rule("30 günde 3 kez gelmezsen 7 gün rezervasyon yapamazsın.")
                rule("Başlamamış rezervasyonu istediğin zaman iptal edebilirsin.")
            }
        }
    }

    private func rule(_ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(Theme.accent).frame(width: 6, height: 6)
            Text(t).font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - US-4, US-5, US-9 rezervasyonlarım

struct MyReservationsView: View {
    @Environment(AppStore.self) private var store
    var findRoom: () -> Void

    var body: some View {
        let uid = store.currentUserId ?? -1
        let (upcoming, past) = store.lib.myReservations(user: uid, now: store.now)
        let noShows = store.lib.recentNoShowCount(user: uid, now: store.now)
        let until = store.lib.restrictionEnd(user: uid, now: store.now)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(eyebrow: "Öğrenci", title: "Rezervasyonlarım",
                           subtitle: "Yaklaşan rezervasyonların, check-in ve iptal burada.")
                Card {
                    Text("Gelmeme durumu").font(.headline).foregroundStyle(Theme.ink)
                    Text("Son 30 gündeki gelmeme sayınız: **\(noShows)** ") + Text("(3 olursa 7 gün kısıt)").foregroundStyle(Theme.muted)
                    if let until { RestrictionNotice(until: until) }
                }
                .font(.subheadline)

                SectionTitle(title: "Yaklaşan", count: upcoming.count)
                if upcoming.isEmpty {
                    VStack(spacing: 10) {
                        EmptyState(symbol: "calendar.badge.plus", text: "Yaklaşan rezervasyonun yok.")
                        Button("Boş bir oda bul", action: findRoom).fontWeight(.semibold)
                    }
                }
                ForEach(upcoming) { ReservationCard(row: $0) }

                if !past.isEmpty {
                    SectionTitle(title: "Geçmiş", count: past.count)
                    ForEach(past) { ReservationCard(row: $0) }
                }
            }
            .padding(20)
        }
        .paperBackground()
        .navigationTitle("Rezervasyonlarım").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: RoomDay.self) { RoomDetailView(roomId: $0.roomId, initialDay: $0.day) }
        .refreshable { store.refresh() }
        .onAppear { store.refresh() }
    }
}

struct RoomDay: Hashable { var roomId: Int; var day: Day }

struct SectionTitle: View {
    var title: String
    var count: Int
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(Theme.serif(21)).foregroundStyle(Theme.ink)
            Text("\(count)").font(.caption.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 2)
                .background(Theme.paperDeep, in: Capsule()).foregroundStyle(Theme.inkSoft)
        }
        .padding(.top, 6)
    }
}

struct ReservationCard: View {
    @Environment(AppStore.self) private var store
    var row: ReservationRow
    @State private var code = ""
    @State private var confirmCancel = false

    var body: some View {
        let r = row.reservation
        HStack(alignment: .top, spacing: 14) {
            DateTile(day: r.date, dim: !row.upcoming)
            VStack(alignment: .leading, spacing: 6) {
                Text(row.room?.name ?? "Silinmiş oda").font(Theme.serif(18)).foregroundStyle(Theme.ink)
                Text("\(r.date.dotted) · \(r.timeText) (\(r.duration) saat)")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Theme.muted)
                StatusBadge(status: r.status)
                if row.canCheckIn { checkInBox(r) }
                if row.canCancel {
                    HStack(spacing: 10) {
                        Button("İptal et", role: .destructive) { confirmCancel = true }
                            .buttonStyle(.bordered).tint(Theme.danger).controlSize(.small)
                            .accessibilityIdentifier("cancel.\(r.id)")
                        NavigationLink("Odayı gör", value: RoomDay(roomId: r.roomId, day: r.date))
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(row.canCheckIn ? Theme.primary : Theme.line,
                                                                                lineWidth: row.canCheckIn ? 2 : 1))
        .opacity(row.upcoming ? 1 : 0.78)
        .confirmationDialog("\(row.room?.name ?? ""), \(r.date.dotted) \(r.startHour):00 rezervasyonu iptal edilsin mi?",
                            isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Evet, iptal et", role: .destructive) {
                guard let uid = store.currentUserId else { return }
                let now = store.now
                store.perform("Rezervasyon iptal edildi.") { try $0.cancelReservation(user: uid, reservation: r.id, now: now) }
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private func checkInBox(_ r: Reservation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Check-in penceresi açık — kapanmasına **\(row.checkinLeft ?? 0) dk** kaldı. Kapıdaki oda kodunu gir.")
                .font(.footnote).foregroundStyle(Theme.ink)
            HStack {
                TextField("Oda kodu", text: $code)
                    .keyboardType(.numberPad).textContentType(.oneTimeCode)
                    .padding(.horizontal, 10).frame(height: 40)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line))
                    .accessibilityIdentifier("checkin.code.\(r.id)")
                Button("Check-in") {
                    guard let uid = store.currentUserId else { return }
                    let now = store.now
                    let c = code
                    if store.perform("Check-in yapıldı.", { try $0.checkIn(user: uid, reservation: r.id, code: c, now: now) }) {
                        code = ""
                    }
                }
                .buttonStyle(.borderedProminent).tint(Theme.primary)
                .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("checkin.submit.\(r.id)")
            }
        }
        .padding(10)
        .background(Theme.primarySoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
