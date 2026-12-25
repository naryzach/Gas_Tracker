import XCTest
import Security
@testable import GasTrackerKit

final class WebDavTlsTests: XCTestCase {
    func testFingerprintFormattingNormalizationAndPinMatching() {
        let sampleDer = Data("sample-x509-certificate-der-payload".utf8)
        let fp = WebDavTls.fingerprint(derData: sampleDer)

        // SHA-256 produces 32 bytes -> 32 hex pairs separated by 31 colons = 95 chars
        XCTAssertEqual(fp.count, 95)
        XCTAssertEqual(fp.split(separator: ":").count, 32)
        XCTAssertEqual(fp, fp.uppercased())

        // Exact match and lowercase/no-colon normalization
        XCTAssertTrue(WebDavTls.matchesPin(derData: sampleDer, pinnedSha256: fp))
        XCTAssertTrue(WebDavTls.matchesPin(derData: sampleDer, pinnedSha256: fp.lowercased()))
        XCTAssertTrue(WebDavTls.matchesPin(derData: sampleDer, pinnedSha256: fp.replacingOccurrences(of: ":", with: "")))

        // Different pin or different cert must fail
        let wrongPin = "00" + String(fp.dropFirst(2))
        let flippedPin = (fp.hasPrefix("00") ? "FF" : "00") + String(fp.dropFirst(2))
        XCTAssertFalse(WebDavTls.matchesPin(derData: sampleDer, pinnedSha256: flippedPin))
        XCTAssertFalse(WebDavTls.matchesPin(derData: Data("other-cert".utf8), pinnedSha256: fp))
        _ = wrongPin

        // Fingerprint lines for display split into 4 lines of 8 pairs
        let lines = BackupText.fingerprintLines(fp)
        XCTAssertEqual(lines.count, 4)
        XCTAssertEqual(lines.joined(separator: ":"), fp)
    }

    func testWebDavTargetRejectsInsecureHttpUrl() {
        XCTAssertThrowsError(
            try WebDavTarget(folderUrl: "http://nas.local/GasTracker", username: "u", password: "p", pinnedSha256: nil, label: "nas")
        )
    }

    func testSelfSignedSecTrustRefusedWithoutPinAndAcceptedOnlyForExactPin() throws {
        // Generate an ephemeral self-signed X.509 DER certificate using openssl on macOS
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("WebDavCert-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let keyPath = tmpDir.appendingPathComponent("key.pem").path
        let certPath = tmpDir.appendingPathComponent("cert.der").path

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        proc.arguments = [
            "req", "-x509", "-newkey", "rsa:2048", "-nodes",
            "-keyout", keyPath,
            "-out", certPath, "-outform", "DER",
            "-days", "1",
            "-subj", "/CN=nas.local"
        ]
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        try proc.run()
        proc.waitUntilExit()
        XCTAssertEqual(proc.terminationStatus, 0)

        let derData = try Data(contentsOf: URL(fileURLWithPath: certPath))
        let cert = try XCTUnwrap(SecCertificateCreateWithData(nil, derData as CFData))

        let details = WebDavTls.certificateDetails(host: "nas.local", certificate: cert)
        XCTAssertEqual(details.host, "nas.local")
        XCTAssertEqual(details.sha256, WebDavTls.fingerprint(derData: derData))
        XCTAssertTrue(details.selfSigned)

        // Build a SecTrust for this self-signed certificate
        let policy = SecPolicyCreateSSL(true, "nas.local" as CFString)
        var trustRef: SecTrust?
        let status = SecTrustCreateWithCertificates(cert, policy, &trustRef)
        XCTAssertEqual(status, errSecSuccess)
        let trust = try XCTUnwrap(trustRef)

        // Without pin: self-signed certificate MUST be refused
        XCTAssertFalse(WebDavTls.evaluateServerTrust(trust, pinnedSha256: nil))

        // With wrong pin: MUST be refused
        let wrongPin = (details.sha256.hasPrefix("AA") ? "BB" : "AA") + String(details.sha256.dropFirst(2))
        XCTAssertFalse(WebDavTls.evaluateServerTrust(trust, pinnedSha256: wrongPin))

        // With exact approved SHA-256 pin: accepted!
        XCTAssertTrue(WebDavTls.evaluateServerTrust(trust, pinnedSha256: details.sha256))
    }

    func testUnreachableServerReturnsErrorNotCrash() async {
        do {
            _ = try await WebDavTls.fetchCertificate(host: "127.0.0.1", port: 1, timeoutSeconds: 2.0)
            XCTFail("Expected unreachable port to throw an error")
        } catch {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }
    }
}
