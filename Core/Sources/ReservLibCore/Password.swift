import CommonCrypto
import Foundation

/// Parola telefonda düz metin olarak durmaz: rastgele tuzla PBKDF2-SHA256 (Django'nun varsayılanıyla aynı yöntem).
enum Password {
    static let iterations: UInt32 = 120_000

    static func makeSalt() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
    }

    static func hash(_ password: String, salt: String) -> String {
        let pw = Array(password.utf8)
        let s = Array(salt.utf8)
        var out = [UInt8](repeating: 0, count: 32)
        let status = pw.withUnsafeBufferPointer { pwBuf in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                 pwBuf.baseAddress.map { UnsafeRawPointer($0).assumingMemoryBound(to: Int8.self) },
                                 pw.count, s, s.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations, &out, out.count)
        }
        precondition(status == kCCSuccess, "PBKDF2 başarısız")
        return Data(out).base64EncodedString()
    }

    static func verify(_ password: String, salt: String, hash expected: String) -> Bool {
        let got = Array(hash(password, salt: salt).utf8)
        let exp = Array(expected.utf8)
        guard got.count == exp.count else { return false }
        return zip(got, exp).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0   // sabit süreli karşılaştırma
    }

    private static let common: Set<String> = [
        "12345678", "123456789", "1234567890", "password", "password1", "qwerty123", "qwertyuiop",
        "11111111", "00000000", "abcdefgh", "iloveyou", "parola123", "sifre123", "asdfghjk",
    ]

    /// Django'nun parola denetimlerinin karşılığı; sorun yoksa nil.
    static func problem(_ password: String, username: String, email: String) -> String? {
        if password.count < 8 { return "Bu parola çok kısa. En az 8 karakter içermelidir." }
        if password.allSatisfy(\.isNumber) { return "Bu parola tamamen sayısal." }
        if common.contains(password.lowercased()) { return "Bu parola çok yaygın." }
        let lower = password.lowercased()
        for attr in [username, email.split(separator: "@").first.map(String.init) ?? ""]
        where attr.count >= 3 && (lower.contains(attr.lowercased()) || attr.lowercased().contains(lower)) {
            return "Parola diğer kişisel bilgilerinize çok benziyor."
        }
        return nil
    }
}
