import ReservLibCore
import SwiftUI

// MARK: - US-9 profil, parola değiştirme, demo saati

struct ProfileView: View {
    @Environment(AppStore.self) private var store
    var goTo: (Int) -> Void
    @State private var showPassword = false

    var body: some View {
        if let u = store.currentUser {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    hero(u)
                    if u.isStudent { studentStats(u) }
                    Card {
                        Text("Hesap bilgileri").font(Theme.serif(19)).foregroundStyle(Theme.ink)
                        info("Ad", u.firstName.isEmpty ? "—" : u.firstName)
                        info("Kullanıcı adı", u.username)
                        info("E-posta", u.email.isEmpty ? "—" : u.email)
                        if u.isStudent { info("Öğrenci no", u.studentNumber ?? "—", mono: true) }
                        info("Rol", u.role.label)
                        info("Üyelik", Day(u.dateJoined).dotted)
                        HStack {
                            Button("Parolayı değiştir") { showPassword = true }.buttonStyle(.bordered)
                            Spacer()
                            Button("Çıkış yap", role: .destructive) { store.logout() }.buttonStyle(.bordered)
                                .tint(Theme.danger).accessibilityIdentifier("logout")
                        }
                        .padding(.top, 4)
                    }
                    if u.isLibraryStaff {
                        Card {
                            Text("Görevli kısayolları").font(Theme.serif(19)).foregroundStyle(Theme.ink)
                            Text("Anlık doluluğu, kısıtlı öğrencileri ve gelmeyenleri doluluk ekranında; odaları oda yönetiminde görürsün.")
                                .font(.subheadline).foregroundStyle(Theme.muted)
                            HStack {
                                Button("Doluluk") { goTo(0) }.buttonStyle(.borderedProminent).tint(Theme.primary)
                                Button("Oda yönetimi") { goTo(1) }.buttonStyle(.bordered)
                            }
                        }
                    }
                    DemoClockCard()
                }
                .padding(20)
            }
            .paperBackground()
            .navigationTitle("Profil").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showPassword) { PasswordChangeView() }
            .onAppear { store.refresh() }
        }
    }

    private func hero(_ u: User) -> some View {
        HStack(spacing: 14) {
            Text(String(u.displayName.prefix(1)).uppercased(with: Locale(identifier: "tr_TR")))
                .font(Theme.serif(28, .bold)).foregroundStyle(Theme.ink)
                .frame(width: 62, height: 62)
                .background(Theme.accent, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(u.displayName).font(Theme.serif(26, .bold)).foregroundStyle(.white)
                Text("@\(u.username) · \(u.role.label)").font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }
            Spacer()
        }
        .padding(18)
        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            BookSpines().scaleEffect(0.55, anchor: .bottomTrailing).padding(14).opacity(0.9)
        }
    }

    @ViewBuilder
    private func studentStats(_ u: User) -> some View {
        let s = store.lib.profileStats(user: u.id, now: store.now)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            StatTile(number: s.upcoming, label: "Yaklaşan rezervasyon")
            StatTile(number: s.total, label: "Toplam rezervasyon")
            StatTile(number: s.checkedIn, label: "Check-in yapılan")
            StatTile(number: s.noShows, label: "Gelmeme (son 30 gün)", warn: s.noShows > 0)
        }
        Card {
            Text("Rezervasyon hakkı").font(Theme.serif(19)).foregroundStyle(Theme.ink)
            if let until = s.until {
                Label("Kısıtlısınız: \(Format.dateTime(until)) tarihine kadar rezervasyon yapamazsınız.",
                      systemImage: "hand.raised.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.danger)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.dangerSoft, in: RoundedRectangle(cornerRadius: 10))
            } else {
                Label("Rezervasyon yapabilirsiniz.", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.primary)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.primarySoft, in: RoundedRectangle(cornerRadius: 10))
            }
            Text("Son 30 gündeki gelmeme sayınız: **\(s.noShows)** / 3").font(.subheadline)
            HStack(spacing: 6) {
                ForEach(0..<Rules.noShowLimit, id: \.self) { i in
                    Circle().fill(i < s.noShows ? Theme.danger : Theme.paperDeep).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(i < s.noShows ? Theme.danger : Theme.line))
                }
            }
            .accessibilityHidden(true)
            Text("Başlangıçtan sonraki 15 dakika içinde check-in yapılmayan rezervasyon \"Gelinmedi\" sayılır. 30 gün içinde 3 gelmeme 7 gün kısıt getirir. İptal etmek gelmeme sayılmaz.")
                .font(.caption).foregroundStyle(Theme.muted)
            HStack {
                Button("Rezervasyonlarım") { goTo(1) }.buttonStyle(.borderedProminent).tint(Theme.primary)
                Button("Oda bul") { goTo(0) }.buttonStyle(.bordered)
            }
        }
    }

    private func info(_ k: String, _ v: String, mono: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(k).font(.subheadline).foregroundStyle(Theme.muted).frame(width: 110, alignment: .leading)
            Text(v).font(mono ? .subheadline.monospaced() : .subheadline).foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
        }
    }
}

struct PasswordChangeView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var old = ""
    @State private var new1 = ""
    @State private var new2 = ""

    var body: some View {
        NavigationStack {
            Form {
                SecureField("Eski parola", text: $old).textContentType(.password)
                Section {
                    SecureField("Yeni parola", text: $new1)
                    SecureField("Yeni parola (tekrar)", text: $new2)
                } footer: { Text("En az 8 karakter; yalnızca rakam ya da çok yaygın olmasın.") }
            }
            .scrollContentBackground(.hidden)
            .paperBackground()
            .navigationTitle("Parolayı değiştir").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        guard let uid = store.currentUserId else { return }
                        let (o, a, b) = (old, new1, new2)
                        if store.perform("Parolanız değiştirildi.", { try $0.changePassword(user: uid, old: o, new1: a, new2: b) }) {
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(old.isEmpty || new1.isEmpty || new2.isEmpty)
                }
            }
        }
    }
}

/// Sunumda check-in penceresini ve gelmemeyi canlı göstermek için uygulama saatini kaydırır.
/// Web sürümündeki `demo_verisi` saat başına bağlıydı; burada saat elle ayarlanabiliyor.
struct DemoClockCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        Card {
            HStack {
                Label("Demo saati", systemImage: "clock.arrow.2.circlepath").font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                if store.timeOffset != 0 { Pill(text: "Kaydırıldı", bg: Theme.accentSoft, fg: Color(hex: 0x7A5200)) }
            }
            Text("Uygulama saati: **\(Format.dateTime(store.now))**").font(.subheadline)
                .accessibilityIdentifier("demo.clock")
            Text("Check-in penceresini ve gelmemeyi denemek için saati ileri al. Gerçek kullanımda sıfırda kalmalı.")
                .font(.caption).foregroundStyle(Theme.muted)
            HStack {
                Button("−1 sa") { store.shiftTime(by: -3600) }
                Button("+15 dk") { store.shiftTime(by: 900) }.accessibilityIdentifier("demo.plus15")
                Button("+1 sa") { store.shiftTime(by: 3600) }.accessibilityIdentifier("demo.plus1h")
                Button("Sıfırla") { store.resetTime() }.disabled(store.timeOffset == 0)
            }
            .buttonStyle(.bordered).controlSize(.small)
            Button("Demo verisini yeniden kur") { store.reloadDemo() }.font(.subheadline)
        }
    }
}
