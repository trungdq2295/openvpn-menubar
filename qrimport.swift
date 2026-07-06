import Foundation
import CoreImage

// qrimport.swift <image> <account> <service>
// Decode a TOTP QR with CoreImage (reliable on macOS) and store the base32
// seed in the login Keychain. The seed is NEVER printed — only status.

guard CommandLine.arguments.count == 4 else {
    print("usage: qrimport <image> <account> <service>"); exit(1)
}
let path = CommandLine.arguments[1]
let account = CommandLine.arguments[2]
let service = CommandLine.arguments[3]

guard let img = CIImage(contentsOf: URL(fileURLWithPath: path)) else {
    print("ERROR: cannot open image"); exit(2)
}

let det = CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(),
                     options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])!
guard let qr = det.features(in: img).compactMap({ $0 as? CIQRCodeFeature }).first,
      let msg = qr.messageString else { print("ERROR: no QR decoded"); exit(3) }

if msg.hasPrefix("otpauth-migration://") {
    print("ERROR: this is a multi-account export QR. Export the SINGLE account instead."); exit(4)
}
guard let comps = URLComponents(string: msg),
      let secret = comps.queryItems?.first(where: { $0.name == "secret" })?.value,
      !secret.isEmpty else { print("ERROR: no secret= in QR (not a TOTP code?)"); exit(5) }

let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
p.arguments = ["add-generic-password", "-U", "-a", account, "-s", service, "-w", secret]
p.standardOutput = FileHandle.nullDevice
p.standardError = FileHandle.nullDevice
try p.run(); p.waitUntilExit()
if p.terminationStatus != 0 { print("ERROR: keychain store failed"); exit(6) }
print("OK: seed stored in Keychain (service=\(service))")
