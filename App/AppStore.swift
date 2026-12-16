import Foundation
import Observation
import ReservLibCore
import SwiftUI

/// Uygulamanın tek durum kaynağı: kütüphane verisi, oturum, saat ve bildirim kutusu.
@MainActor @Observable
final class AppStore {
    private(set) var lib: Library
    private(set) var currentUserId: Int?
    /// Ekranlar bu değişince yeniden hesaplanır (30 sn'de bir ilerler).
    private(set) var tick = Date()
    /// Demo saati: gerçek saate eklenen kaydırma (sunumda check-in ve gelmeme senaryolarını denemek için).
    var timeOffset: TimeInterval {
        didSet { UserDefaults.standard.set(timeOffset, forKey: "timeOffset") }
    }
    var flash: Flash?

    struct Flash: Identifiable, Equatable {
        enum Kind { case success, error, warning }
        let id = UUID()
        var kind: Kind
        var text: String
    }

    private let fileURL: URL
    private var timer: Timer?
    private var backgroundedAt: Date?
    /// NFR: 30 dakika işlem yapılmazsa oturum kapanır (web'de SESSION_COOKIE_AGE).
    private let idleLimit: TimeInterval = 30 * 60

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        fileURL = dir.appendingPathComponent("ReservLib/library.json")
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-uiTestReset") { try? FileManager.default.removeItem(at: fileURL) }
        lib = Library.load(from: fileURL)
        timeOffset = UserDefaults.standard.double(forKey: "timeOffset")
        if args.contains("-uiTestReset") { timeOffset = 0 }
        // UI testleri saati sabitler: "-fixedNow 2026-12-07T10:05" → gerçek saate göre kaydırma.
        if let i = args.firstIndex(of: "-fixedNow"), i + 1 < args.count, let d = Self.parseLocal(args[i + 1]) {
            timeOffset = d.timeIntervalSinceNow
        }
        if lib.data.users.isEmpty { Demo.seed(&lib, now: now); persist() }
        if let id = UserDefaults.standard.object(forKey: "currentUserId") as? Int, lib.user(id) != nil,
           !args.contains("-uiTestReset") {
            currentUserId = id
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    var now: Date { tick.addingTimeInterval(timeOffset) }
    var currentUser: User? { currentUserId.flatMap { lib.user($0) } }

    /// Gelmeyenleri işaretler (web'de her sayfa açılışında olan iş).
    func refresh() {
        tick = Date()
        let before = lib.data.reservations
        lib.expireNoShows(now: now)
        if lib.data.reservations != before { persist() }
    }

    private func persist() {
        do { try lib.save(to: fileURL) } catch { show(.error, "Kayıt yazılamadı: \(error.localizedDescription)") }
    }

    func show(_ kind: Flash.Kind, _ text: String) {
        withAnimation(.spring(duration: 0.35)) { flash = Flash(kind: kind, text: text) }
        let id = flash?.id
        Task {
            try? await Task.sleep(for: .seconds(3.2))
            if flash?.id == id { withAnimation(.easeOut) { flash = nil } }
        }
    }

    /// Kütüphanede değişiklik yapar; başarılıysa kaydeder, hata olursa mesajı gösterip false döner.
    @discardableResult
    func perform(_ success: String? = nil, _ change: (inout Library) throws -> Void) -> Bool {
        refresh()
        var copy = lib
        do {
            try change(&copy)
            lib = copy
            persist()
            if let success { show(.success, success) }
            return true
        } catch {
            show(.error, error.localizedDescription)
            return false
        }
    }

    // MARK: - Oturum

    func login(username: String, password: String) -> Bool {
        guard let u = lib.authenticate(username: username, password: password) else {
            show(.error, "Kullanıcı adı veya parola hatalı.")
            return false
        }
        setUser(u.id)
        return true
    }

    func signup(firstName: String, username: String, email: String, number: String, p1: String, p2: String) {
        var newId: Int?
        let n = now
        if perform(nil, { lib in
            newId = try lib.signup(firstName: firstName, username: username, email: email, studentNumber: number,
                                   password1: p1, password2: p2, now: n).id
        }), let newId {
            setUser(newId)
            show(.success, "Hesabın açıldı. Hoş geldin!")
        }
    }

    func logout() { setUser(nil) }

    private func setUser(_ id: Int?) {
        withAnimation { currentUserId = id }
        UserDefaults.standard.set(id, forKey: "currentUserId")
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background: backgroundedAt = Date()
        case .active:
            if let t = backgroundedAt, Date().timeIntervalSince(t) > idleLimit, currentUserId != nil {
                logout()
                show(.warning, "30 dakika işlem yapılmadığı için oturum kapandı.")
            }
            backgroundedAt = nil
            refresh()
        default: break
        }
    }

    // MARK: - Demo

    func reloadDemo() {
        let n = now
        perform("Demo verisi yenilendi. Parola hepsinde: \(Demo.password)") { lib in Demo.seed(&lib, now: n) }
    }

    func shiftTime(by seconds: TimeInterval) {
        timeOffset += seconds
        refresh()
    }

    func resetTime() {
        timeOffset = 0
        refresh()
    }

    private static func parseLocal(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f.date(from: s)
    }
}
