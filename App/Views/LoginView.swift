import ReservLibCore
import SwiftUI

struct LoginView: View {
    @Environment(AppStore.self) private var store
    @State private var username = ""
    @State private var password = ""
    @State private var showSignup = false
    @FocusState private var focus: Field?
    enum Field { case user, pass }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    BookSpines().padding(.top, 36)
                    VStack(spacing: 6) {
                        Text("ReservLib").font(Theme.serif(40, .bold)).foregroundStyle(Theme.ink)
                        Text("Kütüphane grup çalışma odaları için rezervasyon ve check-in")
                            .font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                    }

                    Card {
                        Text("Giriş yap").font(Theme.serif(20)).foregroundStyle(Theme.ink)
                        LabeledField(label: "Kullanıcı adı") {
                            TextField("", text: $username)
                                .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                                .focused($focus, equals: .user).submitLabel(.next)
                                .onSubmit { focus = .pass }
                                .accessibilityIdentifier("login.username")
                        }
                        LabeledField(label: "Parola") {
                            SecureField("", text: $password)
                                .textContentType(.password).focused($focus, equals: .pass).submitLabel(.go)
                                .onSubmit(submit)
                                .accessibilityIdentifier("login.password")
                        }
                        Button("Giriş yap", action: submit)
                            .buttonStyle(AccentButtonStyle(color: Theme.primary, foreground: .white))
                            .disabled(username.isEmpty || password.isEmpty)
                            .accessibilityIdentifier("login.submit")
                        HStack {
                            Text("Hesabın yok mu?").foregroundStyle(Theme.muted)
                            Button("Kayıt ol") { showSignup = true }.fontWeight(.semibold)
                                .accessibilityIdentifier("login.signup")
                        }
                        .font(.subheadline).frame(maxWidth: .infinity)
                        Text("Görevli hesabı kayıt ekranından açılamaz.")
                            .font(.caption).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
                    }

                    DemoAccounts { name in
                        username = name
                        password = Demo.password
                        submit()
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .paperBackground()
            .navigationDestination(isPresented: $showSignup) { SignupView() }
        }
    }

    private func submit() {
        guard !username.isEmpty, !password.isEmpty else { return }
        if store.login(username: username, password: password) { password = "" }
    }
}

/// Sunum ve kullanılabilirlik denemesi için uydurma hesaplar (web'deki `demo_verisi`).
struct DemoAccounts: View {
    @Environment(AppStore.self) private var store
    var pick: (String) -> Void
    private let people: [(String, String)] = [("ayse", "check-in penceresi açık olabilir"),
                                              ("mehmet", "bir gelmemesi var"),
                                              ("elif", "şu an odada"),
                                              ("can", "7 gün kısıtlı"),
                                              ("gorevli", "kütüphane görevlisi")]

    var body: some View {
        Card {
            HStack {
                Label("Demo hesapları", systemImage: "theatermasks").font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Button("Yenile") { store.reloadDemo() }.font(.subheadline)
                    .accessibilityIdentifier("demo.reload")
            }
            Text("Uydurma veri, gerçek kişi yok. Parola hepsinde \(Demo.password). Dokununca giriş yapar.")
                .font(.caption).foregroundStyle(Theme.muted)
            ForEach(people, id: \.0) { name, note in
                Button { pick(name) } label: {
                    HStack {
                        Text(name).font(.body.monospaced().weight(.semibold)).foregroundStyle(Theme.ink)
                        Text(note).font(.caption).foregroundStyle(Theme.muted)
                        Spacer()
                        Image(systemName: "arrow.right.circle.fill").foregroundStyle(Theme.primary)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("demo.\(name)")
                if name != people.last?.0 { Divider() }
            }
        }
    }
}

/// Raftaki kitap sırtları: uygulamanın amblemi.
struct BookSpines: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(zip([46, 58, 40, 64, 50], Theme.spines).enumerated()), id: \.offset) { i, item in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(item.1)
                    .frame(width: i == 3 ? 20 : 15, height: CGFloat(item.0))
                    .overlay(alignment: .top) {
                        Rectangle().fill(.white.opacity(0.55)).frame(height: 2).padding(.top, 9).padding(.horizontal, 3)
                    }
                    .rotationEffect(.degrees(i == 4 ? 8 : 0), anchor: .bottomLeading)
            }
        }
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(width: 130, height: 3).offset(y: 3) }
        .accessibilityHidden(true)
    }
}

struct LabeledField<F: View>: View {
    var label: String
    var help: String?
    @ViewBuilder var field: F
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            field
                .padding(.horizontal, 12).frame(minHeight: 46)
                .background(Theme.paper.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.line))
            if let help { Text(help).font(.caption).foregroundStyle(Theme.muted) }
        }
    }
}

struct SignupView: View {
    @Environment(AppStore.self) private var store
    @State private var firstName = ""
    @State private var username = ""
    @State private var email = ""
    @State private var number = ""
    @State private var p1 = ""
    @State private var p2 = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(eyebrow: "Öğrenci hesabı", title: "Kayıt ol",
                           subtitle: "Hesap öğrenci rolüyle açılır. Görevli hesabını kütüphane verir.")
                Card {
                    LabeledField(label: "Ad") {
                        TextField("", text: $firstName).textContentType(.givenName).accessibilityIdentifier("signup.first")
                    }
                    LabeledField(label: "Kullanıcı adı", help: "Harf, rakam ve @ . + - _") {
                        TextField("", text: $username)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .accessibilityIdentifier("signup.username")
                    }
                    LabeledField(label: "E-posta") {
                        TextField("", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .accessibilityIdentifier("signup.email")
                    }
                    LabeledField(label: "Öğrenci numarası") {
                        TextField("", text: $number).keyboardType(.asciiCapable).autocorrectionDisabled()
                            .textInputAutocapitalization(.characters)
                            .accessibilityIdentifier("signup.number")
                    }
                    LabeledField(label: "Parola", help: "En az 8 karakter; yalnızca rakam ya da çok yaygın olmasın.") {
                        SecureField("", text: $p1).accessibilityIdentifier("signup.p1")
                    }
                    LabeledField(label: "Parola (tekrar)") {
                        SecureField("", text: $p2).accessibilityIdentifier("signup.p2")
                    }
                    Button("Hesap aç") {
                        store.signup(firstName: firstName, username: username, email: email, number: number, p1: p1, p2: p2)
                    }
                    .buttonStyle(AccentButtonStyle())
                    .accessibilityIdentifier("signup.submit")
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .paperBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}
