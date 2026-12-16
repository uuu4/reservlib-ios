// swift-tools-version:5.9
// Uygulamanın arayüzden bağımsız çekirdeği: iş kuralları (rules.py), işlemler (services.py), kalıcı kayıt.
// `swift test` ile Mac'te simülatörsüz çalışır.
import PackageDescription

let package = Package(
    name: "ReservLibCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ReservLibCore", targets: ["ReservLibCore"])],
    targets: [
        .target(name: "ReservLibCore", path: "Sources/ReservLibCore"),
        .testTarget(name: "ReservLibCoreTests", dependencies: ["ReservLibCore"], path: "Tests/ReservLibCoreTests"),
    ]
)
