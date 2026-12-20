import Foundation
import CommonCrypto
import CryptoKit
import Security

// shuati-backup v2: salt(16) ‖ AES-GCM nonce(12) ‖ encrypted settings JSON ‖ tag(16).
// The exact bytes of backup.json are authenticated, not re-encoded on import.
struct LockedSettings {
    let data: Data
    let manifest: Data

    enum Failure: LocalizedError {
        case passwordRequired, encryptionFailed

        var errorDescription: String? {
            switch self {
            case .passwordRequired: return "备份含 API Key，请设置至少 8 位的备份密码。"
            case .encryptionFailed: return "加密设置失败，未导出备份。"
            }
        }
    }

    static func validPassword(_ password: String) -> Bool {
        password.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count >= 8
    }

    private static func key(_ password: String, salt: [UInt8]) throws -> SymmetricKey {
        let bytes = Array(password.precomposedStringWithCanonicalMapping.utf8)
        var output = [UInt8](repeating: 0, count: 32)
        let status = bytes.withUnsafeBytes { raw in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                raw.bindMemory(to: Int8.self).baseAddress, bytes.count,
                salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                600_000, &output, 32)
        }
        guard status == kCCSuccess else { throw Failure.encryptionFailed }
        return SymmetricKey(data: output)
    }

    static func seal(_ plaintext: Data, password: String, manifest: Data) throws -> Data {
        guard validPassword(password) else { throw Failure.passwordRequired }
        var salt = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, 16, &salt) == errSecSuccess else {
            throw Failure.encryptionFailed
        }
        let box = try AES.GCM.seal(plaintext, using: key(password, salt: salt), authenticating: manifest)
        guard let combined = box.combined else { throw Failure.encryptionFailed }
        return Data(salt) + combined
    }

    func open(password: String) throws -> BackupSettings {
        guard !password.isEmpty, data.count > 44 else { throw BackupCodec.BackupError.damaged("加密设置") }
        let box = try AES.GCM.SealedBox(combined: Data(data.dropFirst(16)))
        let json = try AES.GCM.open(box, using: Self.key(password, salt: Array(data.prefix(16))), authenticating: manifest)
        return try BackupCodec.makeDecoder().decode(BackupSettings.self, from: json)
    }
}
