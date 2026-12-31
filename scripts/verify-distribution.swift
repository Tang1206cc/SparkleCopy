// Verify published artifacts with the public key from this checkout.
// No Keychain access, private keys, app launch or installation.
import Foundation
import CryptoKit

func check(_ result: Bool, _ detail: String) {
    guard result else { print("FAILED: \(detail)"); exit(1) }
}
func data(_ path: String) throws -> Data { try Data(contentsOf: URL(fileURLWithPath: path)) }
guard CommandLine.arguments.count == 3,
      let info = try PropertyListSerialization.propertyList(from: data(CommandLine.arguments[1]), format: nil) as? [String: Any],
      let version = info["CFBundleShortVersionString"] as? String,
      let build = info["CFBundleVersion"] as? String,
      let keyText = info["SUPublicEDKey"] as? String, let raw = Data(base64Encoded: keyText)
else { print("Usage: swift verify-distribution.swift Info.plist release-tag"); exit(1) }
let key = try Curve25519.Signing.PublicKey(rawRepresentation: raw)
check(CommandLine.arguments[2] == "v" + version, "release tag")
let stem = "SparkleCopy-\(version)-universal"
let file = stem + ".zip"
let feed = try data("appcast.xml")
let zip = try data(file)
let checksums = Set(String(decoding: try data("SHA256SUMS"), as: UTF8.self).split(separator: "\n").map(String.init))
for name in [file, stem + ".dmg", "appcast.xml"] {
    let digest = SHA256.hash(data: try data(name)).map { String(format: "%02x", $0) }.joined()
    check(checksums.contains(digest + "  " + name), name)
}
guard let marker = feed.range(of: Data("<!-- sparkle-signatures:\n".utf8), options: .backwards) else { exit(1) }
let bytes = feed.prefix(upTo: marker.lowerBound)
let lines = String(decoding: feed.suffix(from: marker.upperBound), as: UTF8.self).split(separator: "\n")
guard lines.count == 3, lines[0].hasPrefix("edSignature: "), lines[1] == "length: \(bytes.count)", lines[2] == "-->",
      let signature = Data(base64Encoded: String(lines[0].dropFirst("edSignature: ".count))) else { exit(1) }
check(key.isValidSignature(signature, for: bytes), "appcast signature")
let xml = try XMLDocument(data: bytes, options: [.nodeLoadExternalEntitiesNever])
func one(_ path: String) throws -> XMLNode {
    let nodes = try xml.nodes(forXPath: "/rss/channel/" + path)
    guard nodes.count == 1, let value = nodes.first else { exit(1) }
    return value
}
check(try one("sparkle:bundleIdentifier").stringValue == "com.sparklecopy.mac", "bundle identifier")
check(try one("item/sparkle:shortVersionString").stringValue == version, "version")
check(try one("item/sparkle:version").stringValue == build, "build")
guard let item = try one("item/enclosure") as? XMLElement,
      let encoded = item.attribute(forName: "sparkle:edSignature")?.stringValue,
      let zipSignature = Data(base64Encoded: encoded) else { exit(1) }
check(item.attribute(forName: "length")?.stringValue == String(zip.count), "archive length")
check(item.attribute(forName: "url")?.stringValue == "https://github.com/Tang1206cc/SparkleCopy/releases/download/v\(version)/\(file)", "archive URL")
check(key.isValidSignature(zipSignature, for: zip), "archive signature")
print("Verified release \(version) (\(build)), three checksums and both Sparkle signatures.")
