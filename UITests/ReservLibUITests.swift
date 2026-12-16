import XCTest

/// Uçtan uca akışlar. Uygulama her testte sıfır veriyle ve sabit saatle açılır (7 Aralık 2026 10.05):
/// demo verisi bu saate göre kurulur (ayse 10.00'da check-in penceresinde, mehmet 9.00'u kaçırmış, can kısıtlı).
final class ReservLibUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTestReset", "-fixedNow", "2026-12-07T10:05"]
        app.launch()
    }

    private func login(_ name: String) {
        app.buttons["demo.\(name)"].tap()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func test1_StudentReservesAndCancels() {
        shot("01-giris")
        login("elif")
        XCTAssertTrue(app.buttons["room.Sessiz Oda 1"].waitForExistence(timeout: 5))
        shot("02-odalar")
        app.buttons["room.Sessiz Oda 1"].tap()
        app.buttons["day.1"].tap()                   // yarın
        app.buttons["slot.16"].tap()
        XCTAssertEqual(app.staticTexts["booking.summary"].label, "16:00 – 17:00")
        app.buttons["2 saat"].tap()
        shot("03-oda-secim")
        app.buttons["booking.submit"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Rezervasyon oluşturuldu."].waitForExistence(timeout: 5))
        shot("04-rezervasyonlarim")
        // elif'in yarın 14.00 (1 sa) demo rezervasyonu + yeni 2 saat = 3 saat; bir saat daha sınırı aşar
        let cancel = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cancel.'")).firstMatch
        XCTAssertTrue(cancel.exists)
        cancel.tap()
        app.buttons["Evet, iptal et"].tap()
        XCTAssertTrue(app.staticTexts["Rezervasyon iptal edildi."].waitForExistence(timeout: 5))
    }

    func test2_CheckInWithRoomCode() {
        login("ayse")
        app.tabBars.buttons["Rezervasyonlarım"].firstMatch.tap()
        let codeField = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH 'checkin.code.'")).firstMatch
        XCTAssertTrue(codeField.waitForExistence(timeout: 5))
        shot("05-checkin-penceresi")
        codeField.tap()
        codeField.typeText("0000")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'checkin.submit.'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Oda kodu yanlış."].waitForExistence(timeout: 5))
        codeField.tap()
        codeField.clearAndType("1111")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'checkin.submit.'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Check-in yapıldı."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Durum: Check-in yapıldı"].firstMatch.exists)
        shot("06-checkin-yapildi")
    }

    func test3_RestrictedStudentCannotReserve() {
        login("can")
        XCTAssertTrue(app.otherElements["restriction"].waitForExistence(timeout: 5) || app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'tarihine kadar rezervasyon yapamazsınız'")).firstMatch.exists)
        app.buttons["room.Grup Odası A"].tap()
        app.buttons["slot.15"].tap()
        app.buttons["booking.submit"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Son 30 günde 3 kez'")).firstMatch
            .waitForExistence(timeout: 5))
        shot("07-kisitli")
        app.tabBars.buttons["Profil"].firstMatch.tap()
        shot("08-profil-kisitli")
    }

    func test4_StaffDashboardAndRoomDeactivation() {
        login("gorevli")
        XCTAssertTrue(app.staticTexts["Anlık doluluk"].waitForExistence(timeout: 5))
        // 10.05: ayse (bekliyor, 10.00) ve elif (check-in, 9.00-11.00) odada → "4 odadan 2'si dolu"
        XCTAssertTrue(app.staticTexts["4 odadan 2'si dolu"].exists)
        shot("09-doluluk")
        app.swipeUp()
        shot("10-doluluk-tablo")
        app.tabBars.buttons["Oda yönetimi"].firstMatch.tap()
        app.buttons["room.edit.Sessiz Oda 1"].tap()
        let toggle = app.switches["form.active"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.switches.firstMatch.tap()
        shot("11-oda-pasif")
        app.buttons["form.save"].tap()
        // ayse'nin 10.00'ı başlamış (dokunulmaz); elif'in yarın 14.00'ı ve mehmet'in 4 gün sonraki 13.00'ı iptal edilir
        XCTAssertTrue(app.staticTexts["Oda pasife alındığı için 2 gelecek rezervasyon iptal edildi."]
            .waitForExistence(timeout: 6))
        shot("12-oda-yonetimi")
    }

    func test5_SignupAndNoShowByTime() {
        app.buttons["login.signup"].tap()
        let fields: [(String, String)] = [("signup.first", "Deniz"), ("signup.username", "deniz"),
                                          ("signup.email", "deniz@ornek.edu"), ("signup.number", "2023001")]
        for (id, v) in fields {
            app.textFields[id].tap()
            app.textFields[id].typeText(v)
        }
        // iOS 26 simülatöründe öğrenci no alanından doğrudan ilk gizli alana geçince XCUITest yazımı tek karaktere
        // düşüyor (parola otomatik doldurma etkileşimi); önce tekrar alanı doldurulunca ikisi de tam yazılıyor.
        app.secureTextFields["signup.p2"].typeSecure("kitap-Rafi42")
        app.secureTextFields["signup.p1"].typeSecure("kitap-Rafi42")
        XCTAssertEqual((app.secureTextFields["signup.p1"].value as? String)?.count, 12)
        shot("13-kayit")
        app.buttons["signup.submit"].tap()
        XCTAssertTrue(app.staticTexts["Hesabın açıldı. Hoş geldin!"].waitForExistence(timeout: 5))
        // bugün 11.00'ı al, saati 11.16'ya ilerlet → Gelinmedi
        app.buttons["room.Seminer Odası"].tap()
        app.buttons["slot.11"].tap()
        app.buttons["booking.submit"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Rezervasyon oluşturuldu."].waitForExistence(timeout: 5))
        app.tabBars.buttons["Profil"].firstMatch.tap()
        app.buttons["demo.plus1h"].tap()
        app.buttons["demo.plus15"].tap()
        app.buttons["demo.plus15"].tap()             // 11.35
        app.tabBars.buttons["Rezervasyonlarım"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Durum: Gelinmedi"].waitForExistence(timeout: 5))
        shot("14-gelinmedi")
    }
}

extension XCUIElement {
    /// Gizli alana yazarken harf harf yaz (iOS 26 simülatöründe toplu typeText gizli alanda karakter düşürüyor).
    func typeSecure(_ text: String) {
        tap()
        Thread.sleep(forTimeInterval: 0.5)
        for ch in text {
            typeText(String(ch))
            Thread.sleep(forTimeInterval: 0.05)
        }
    }

    func clearAndType(_ text: String) {
        if let v = value as? String, !v.isEmpty {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count))
        }
        typeText(text)
    }
}
