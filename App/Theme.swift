import ReservLibCore
import SwiftUI

/// Web sürümündeki "kütüphane kartı" teması (static/css/app.css): lacivert mürekkep, krem kâğıt,
/// camgöbeği ana renk, ayçiçeği vurgu. Durum renkleri her zaman yazıyla birlikte kullanılır.
enum Theme {
    static let ink = Color(hex: 0x1C2541)
    static let inkSoft = Color(hex: 0x3A4566)
    static let muted = Color(hex: 0x5D6478)
    static let paper = Color(hex: 0xF8F3E9)
    static let paperDeep = Color(hex: 0xEFE7D6)
    static let surface = Color.white
    static let line = Color(hex: 0xE4DCCB)
    static let primary = Color(hex: 0x0F766E)
    static let primarySoft = Color(hex: 0xD6F1EC)
    static let accent = Color(hex: 0xF4A926)
    static let accentSoft = Color(hex: 0xFDF0D3)
    static let coral = Color(hex: 0xE85D4A)
    static let danger = Color(hex: 0xB4233A)
    static let dangerSoft = Color(hex: 0xFDE4E6)
    static let freeBg = Color(hex: 0xDCF5E7), freeInk = Color(hex: 0x0D5C3A), freeEdge = Color(hex: 0x7FD0A6)
    static let takenBg = Color(hex: 0xFFE3DF), takenInk = Color(hex: 0x9C2A1C), takenEdge = Color(hex: 0xF3A597)
    static let pastBg = Color(hex: 0xEFECE6), pastInk = Color(hex: 0x6B6A66)
    static let spines = [Color(hex: 0x0F766E), Color(hex: 0xE85D4A), Color(hex: 0xF4A926),
                         Color(hex: 0x3D5A98), Color(hex: 0x7B4FA0)]

    static func serif(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func statusColors(_ s: ReservationStatus) -> (bg: Color, fg: Color) {
        switch s {
        case .pending: (accentSoft, Color(hex: 0x7A5200))
        case .checkedIn: (primarySoft, Color(hex: 0x0B5F58))
        case .noShow: (dangerSoft, danger)
        case .cancelled: (pastBg, pastInk)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Ortak parçalar

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
            .shadow(color: Theme.ink.opacity(0.07), radius: 8, y: 4)
    }
}

struct PageHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(eyebrow.uppercased(with: Locale(identifier: "tr_TR")))
                .font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(Theme.primary)
            Text(title).font(Theme.serif(28)).foregroundStyle(Theme.ink)
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(Theme.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct StatusBadge: View {
    var status: ReservationStatus
    var prefix = true
    var body: some View {
        let c = Theme.statusColors(status)
        Text(prefix ? "Durum: \(status.label)" : status.label)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(c.bg, in: Capsule())
            .foregroundStyle(c.fg)
    }
}

struct Pill: View {
    var text: String
    var bg: Color
    var fg: Color
    var body: some View {
        Text(text).font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(bg, in: Capsule()).foregroundStyle(fg)
    }
}

struct StatTile: View {
    var number: Int
    var label: String
    var warn = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(number)").font(Theme.serif(30, .bold))
                .foregroundStyle(warn ? Theme.danger : Theme.ink)
                .contentTransition(.numericText())
            Text(label).font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(warn ? Theme.dangerSoft : Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(warn ? Theme.danger.opacity(0.3) : Theme.line))
        .accessibilityElement(children: .combine)
    }
}

/// Ayçiçeği renkli ana düğme (web'deki btn-accent).
struct AccentButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    var foreground: Color = Theme.ink
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(color.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundStyle(foreground)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct EmptyState: View {
    var symbol: String
    var text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 34)).foregroundStyle(Theme.primary)
            Text(text).font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(28)
        .background(Theme.paperDeep.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [5])))
    }
}

/// Takvim yaprağı gibi tarih kutusu (rezervasyon kartlarında).
struct DateTile: View {
    var day: Day
    var dim = false
    var body: some View {
        VStack(spacing: 0) {
            Text(Format.monthShort(day).uppercased(with: Locale(identifier: "tr_TR")))
                .font(.caption2.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 3)
                .background(dim ? Theme.muted : Theme.coral).foregroundStyle(.white)
            Text("\(day.day)").font(Theme.serif(22, .bold)).foregroundStyle(Theme.ink).padding(.top, 2)
            Text(Format.weekdayShort(day)).font(.caption2).foregroundStyle(Theme.muted).padding(.bottom, 4)
        }
        .frame(width: 54)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.line))
        .accessibilityHidden(true)
    }
}

extension View {
    /// Krem kâğıt zemin.
    func paperBackground() -> some View {
        background(Theme.paper.ignoresSafeArea())
    }
}
