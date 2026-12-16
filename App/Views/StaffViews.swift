import ReservLibCore
import SwiftUI

// MARK: - US-8 görevli doluluk ekranı

struct DashboardView: View {
    @Environment(AppStore.self) private var store
    @State private var day: Day?

    var body: some View {
        let now = store.now
        let today = Day(now)
        let day = self.day ?? today
        let d = store.lib.dashboard(day: day, now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(eyebrow: "Kütüphane görevlisi", title: "Anlık doluluk",
                           subtitle: "Ekran her açıldığında gelmeyenler işaretlenir ve odalar boşalır.")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    StatTile(number: d.busyCount, label: "\(d.roomCount) odadan \(d.busyText) dolu")
                    StatTile(number: d.freeCount, label: "Şu an boş oda")
                    StatTile(number: d.restricted.count, label: "Kısıtlı öğrenci", warn: !d.restricted.isEmpty)
                    StatTile(number: d.noShows.count, label: "Gelmeme (son 30 gün)")
                }

                Card {
                    Text("Odalar şu an").font(Theme.serif(19)).foregroundStyle(Theme.ink)
                    if d.status.isEmpty { Text("Aktif oda yok.").foregroundStyle(Theme.muted) }
                    ForEach(d.status) { s in RoomNowRow(item: s) }
                }

                dayCard(d, day: day, today: today)

                Card {
                    Text("Kısıtlaması süren öğrenciler").font(Theme.serif(19)).foregroundStyle(Theme.ink)
                    if d.restricted.isEmpty { Text("Yok.").foregroundStyle(Theme.muted) }
                    ForEach(d.restricted) { x in
                        HStack(spacing: 8) {
                            Pill(text: "Kısıtlı", bg: Theme.dangerSoft, fg: Theme.danger)
                            Text("\(x.user.username) — bitiş: \(Format.dateTime(x.until))").font(.subheadline)
                        }
                    }
                }
                Card {
                    Text("Gelmeyenler (son 30 gün)").font(Theme.serif(19)).foregroundStyle(Theme.ink)
                    if d.noShows.isEmpty { Text("Yok.").foregroundStyle(Theme.muted) }
                    ForEach(d.noShows) { r in
                        Text("\(username(r)) · \(store.lib.room(r.roomId)?.name ?? "") · \(r.date.dotted) \(r.startHour):00")
                            .font(.subheadline)
                    }
                }
            }
            .padding(20)
        }
        .paperBackground()
        .navigationTitle("Doluluk").navigationBarTitleDisplayMode(.inline)
        .refreshable { store.refresh() }
        .onAppear { store.refresh() }
    }

    private func username(_ r: Reservation) -> String { store.lib.user(r.userId)?.username ?? "?" }

    private func dayCard(_ d: Dashboard, day: Day, today: Day) -> some View {
        Card {
            Text("Günlük döküm").font(Theme.serif(19)).foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                Button { self.day = day.adding(days: -1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.bordered).accessibilityLabel("Önceki gün")
                DatePicker("Gün", selection: Binding(get: { day.date() }, set: { self.day = Day($0) }),
                           displayedComponents: .date)
                    .labelsHidden()
                Button { self.day = day.adding(days: 1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.bordered).accessibilityLabel("Sonraki gün")
                Spacer(minLength: 0)
                if day != today { Button("Bugün") { self.day = nil }.buttonStyle(.borderedProminent).tint(Theme.primary) }
            }
            Text(Format.long(day)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            HStack(spacing: 12) {
                legend(.pending); legend(.checkedIn); legend(.noShow)
            }
            OccupancyGrid(grid: d.grid, username: username)
            Text("Rezervasyonlar").font(.headline).padding(.top, 6)
            if d.dayItems.isEmpty { Text("Bu gün için rezervasyon yok.").font(.subheadline).foregroundStyle(Theme.muted) }
            ForEach(d.dayItems) { r in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(r.startHour):00 (\(r.duration) sa) · \(store.lib.room(r.roomId)?.name ?? "")")
                            .font(.subheadline.weight(.semibold))
                        Text(username(r)).font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    StatusBadge(status: r.status, prefix: false)
                }
                .padding(.vertical, 4)
                Divider()
            }
        }
    }

    private func legend(_ s: ReservationStatus) -> some View {
        let c = Theme.statusColors(s)
        return HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3).fill(c.bg).frame(width: 12, height: 12)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(c.fg.opacity(0.6)))
            Text(s.label)
        }
        .font(.caption).foregroundStyle(Theme.muted)
    }
}

struct RoomNowRow: View {
    var item: Dashboard.RoomNow
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.room.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                if let r = item.current {
                    HStack(spacing: 6) {
                        Text(item.user?.username ?? "?").font(.caption.monospaced())
                        StatusBadge(status: r.status, prefix: false)
                    }
                }
            }
            Spacer()
            if item.current != nil {
                VStack(alignment: .trailing, spacing: 4) {
                    Pill(text: "Dolu", bg: Theme.takenBg, fg: Theme.takenInk)
                    Text("kalan \(item.minutesLeft ?? 0) dk").font(.caption).foregroundStyle(Theme.muted)
                }
            } else {
                Pill(text: "Boş", bg: Theme.freeBg, fg: Theme.freeInk)
            }
        }
        .padding(12)
        .background(item.current != nil ? Theme.accentSoft.opacity(0.6) : Theme.paper.opacity(0.5),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Saat × oda tablosu. Yatay kaydırılır; oda adı sütunu sabit.
struct OccupancyGrid: View {
    var grid: [Dashboard.GridRow]
    var username: (Reservation) -> String
    private let cellW: CGFloat = 46, cellH: CGFloat = 38, nameW: CGFloat = 96

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Oda").font(.caption2.weight(.bold)).frame(height: 20)
                ForEach(grid) { g in
                    Text(g.room.name).font(.caption.weight(.semibold)).lineLimit(2)
                        .frame(width: nameW, height: cellH, alignment: .leading)
                }
            }
            ScrollView(.horizontal, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 2) {
                        ForEach(Rules.hours, id: \.self) {
                            Text("\($0)").font(.caption2.weight(.bold).monospacedDigit()).frame(width: cellW, height: 20)
                        }
                    }
                    ForEach(grid) { g in
                        HStack(spacing: 2) {
                            ForEach(Rules.hours, id: \.self) { h in cell(g.cells[h], hour: h, room: g.room.name) }
                        }
                    }
                }
                .padding(.bottom, 6)
            }
        }
        .foregroundStyle(Theme.inkSoft)
    }

    @ViewBuilder
    private func cell(_ r: Reservation?, hour: Int, room: String) -> some View {
        if let r {
            let c = Theme.statusColors(r.status)
            Text(String(username(r).prefix(6))).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                .frame(width: cellW, height: cellH)
                .background(c.bg, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(c.fg.opacity(0.5)))
                .foregroundStyle(c.fg)
                .accessibilityLabel("\(room), \(hour):00, \(username(r)), \(r.status.label)")
        } else {
            RoundedRectangle(cornerRadius: 5).fill(Theme.paper).frame(width: cellW, height: cellH)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.line))
                .accessibilityLabel("\(room), \(hour):00, boş")
        }
    }
}

// MARK: - US-7 oda yönetimi

struct RoomManageView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: EditTarget?
    @State private var toDelete: Room?

    enum EditTarget: Identifiable {
        case new, room(Room)
        var id: Int { if case .room(let r) = self { r.id } else { -1 } }
    }

    var body: some View {
        let rooms = store.lib.allRooms
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHeader(eyebrow: "Kütüphane görevlisi", title: "Oda yönetimi",
                           subtitle: "Oda ekle, düzenle ya da pasife al. Rezervasyonu olan oda silinemez.")
                Button { editing = .new } label: { Label("Oda ekle", systemImage: "plus") }
                    .buttonStyle(AccentButtonStyle())
                    .accessibilityIdentifier("room.add")
                if rooms.isEmpty { EmptyState(symbol: "door.left.hand.closed", text: "Henüz oda yok.") }
                ForEach(rooms) { room in
                    Card(padding: 14) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(room.name).font(Theme.serif(18)).foregroundStyle(Theme.ink)
                                Text("\(room.capacity) kişilik · kod ").foregroundStyle(Theme.muted)
                                    + Text(room.code).font(.subheadline.monospaced()).foregroundStyle(Theme.ink)
                            }
                            .font(.subheadline)
                            Spacer()
                            Pill(text: room.isActive ? "Aktif" : "Pasif",
                                 bg: room.isActive ? Theme.freeBg : Theme.pastBg,
                                 fg: room.isActive ? Theme.freeInk : Theme.pastInk)
                        }
                        HStack(spacing: 10) {
                            Button("Düzenle") { editing = .room(room) }.buttonStyle(.bordered)
                                .accessibilityIdentifier("room.edit.\(room.name)")
                            NavigationLink("Saatler", value: room.id).buttonStyle(.bordered)
                            Spacer()
                            Button("Sil", role: .destructive) { toDelete = room }.buttonStyle(.bordered).tint(Theme.danger)
                        }
                        .controlSize(.small)
                    }
                }
            }
            .padding(20)
        }
        .paperBackground()
        .navigationTitle("Odalar").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Int.self) { RoomDetailView(roomId: $0) }
        .sheet(item: $editing) { t in
            switch t {
            case .new: RoomFormView(room: nil)
            case .room(let r): RoomFormView(room: r)
            }
        }
        .confirmationDialog("\(toDelete?.name ?? "") silinsin mi?", isPresented: Binding(
            get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible) {
            Button("Sil", role: .destructive) {
                guard let r = toDelete, let uid = store.currentUserId else { return }
                store.perform("Oda silindi.") { try $0.deleteRoom(r.id, by: uid) }
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }
}

struct RoomFormView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var room: Room?
    @State private var name = ""
    @State private var capacity = ""
    @State private var code = ""
    @State private var isActive = true
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Oda adı") {
                        TextField("ör. Grup Odası C", text: $name).multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("form.name")
                    }
                    LabeledContent("Kapasite") {
                        TextField("kişi", text: $capacity).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("form.capacity")
                    }
                    LabeledContent("Check-in kodu") {
                        TextField("ör. 5555", text: $code).autocorrectionDisabled().multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never).font(.body.monospaced())
                            .accessibilityIdentifier("form.code")
                    }
                } footer: { Text("Check-in kodu odanın kapısında yazar; öğrenci check-in yaparken bunu girer.") }
                Section {
                    Toggle("Aktif", isOn: $isActive).accessibilityIdentifier("form.active")
                } footer: {
                    if room?.isActive == true && !isActive {
                        Text("Pasife alınınca bu odanın başlamamış rezervasyonları cezasız iptal edilir.")
                            .foregroundStyle(Theme.danger)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .paperBackground()
            .navigationTitle(room == nil ? "Yeni oda" : "Odayı düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet", action: save).fontWeight(.semibold).accessibilityIdentifier("form.save")
                }
            }
            .onAppear {
                guard !loaded, let room else { return }
                loaded = true
                name = room.name; capacity = "\(room.capacity)"; code = room.code; isActive = room.isActive
            }
        }
    }

    private func save() {
        guard let uid = store.currentUserId else { return }
        let now = store.now
        var cancelled = 0
        let (n, cap, c, a, id) = (name, Int(capacity.trimmingCharacters(in: .whitespaces)), code, isActive, room?.id)
        if store.perform("Oda kaydedildi.", { lib in
            cancelled = try lib.saveRoom(id: id, name: n, capacity: cap, code: c, isActive: a, by: uid, now: now).cancelled
        }) {
            if cancelled > 0 { store.show(.warning, "Oda pasife alındığı için \(cancelled) gelecek rezervasyon iptal edildi.") }
            dismiss()
        }
    }
}
