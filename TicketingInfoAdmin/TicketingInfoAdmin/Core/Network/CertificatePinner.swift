import CryptoKit
import Foundation
import Security

/// SPKI public-key pinning.
///
/// Replaces the audited `urlSession(_:didReceive:completionHandler:)`, which sat
/// under a `// MARK: - SSL Pinning Certificate Validation` heading and called
/// `SecTrustEvaluateWithError` — default system trust evaluation, identical to
/// having no delegate at all. No key was pinned. The comment made an unimplemented
/// control read as implemented, which is worse than omitting it. (Audit C-5.)
///
/// Public-key pinning rather than certificate pinning is deliberate: the pin
/// survives certificate renewal as long as the key pair is reused, which removes
/// the most common cause of self-inflicted outages.
///
/// Evaluation order matters — default trust evaluation runs **first**, and the
/// pin check only afterwards. Pinning is an additional constraint on an already
/// valid chain, never a replacement for validating it.
public struct CertificatePinner {

    private let pinnedHashes: Set<String>

    public init(pinnedHashes: Set<String> = AppConfiguration.pinnedPublicKeyHashes) {
        self.pinnedHashes = pinnedHashes
    }

    public var isEnabled: Bool { !pinnedHashes.isEmpty }

    public enum PinningResult: Equatable {
        case notEnforced
        case matched
        case rejectedUntrustedChain
        case rejectedNoPinMatch
    }

    public func evaluate(serverTrust: SecTrust, host: String) -> PinningResult {
        // 1. Default chain validation always runs, pinning or not.
        SecTrustSetPolicies(serverTrust, SecPolicyCreateSSL(true, host as CFString))

        var trustError: CFError?
        guard SecTrustEvaluateWithError(serverTrust, &trustError) else {
            return .rejectedUntrustedChain
        }

        // 2. Without pins configured, a valid chain is all we require.
        guard isEnabled else { return .notEnforced }

        // 3. Match any certificate in the chain, so pinning an intermediate works
        //    and leaf rotation does not require an app update.
        guard let chain = SecTrustCopyCertificateChain(serverTrust) as? [SecCertificate] else {
            return .rejectedNoPinMatch
        }

        for certificate in chain {
            guard let hash = Self.spkiSHA256Base64(for: certificate) else { continue }
            if pinnedHashes.contains(hash) {
                return .matched
            }
        }

        return .rejectedNoPinMatch
    }

    // MARK: - SPKI hashing

    /// Base64 SHA-256 of the certificate's SubjectPublicKeyInfo.
    ///
    /// `SecKeyCopyExternalRepresentation` returns the bare key, not a full SPKI
    /// structure, so the matching ASN.1 header is prepended before hashing. This
    /// is what makes the value comparable to the output of the documented
    /// `openssl` pipeline in `AppConfiguration.pinnedPublicKeyHashes`.
    public static func spkiSHA256Base64(for certificate: SecCertificate) -> String? {
        guard let publicKey = SecCertificateCopyKey(certificate),
              let keyData = SecKeyCopyExternalRepresentation(publicKey, nil) as Data?,
              let attributes = SecKeyCopyAttributes(publicKey) as? [String: Any]
        else { return nil }

        guard let header = asn1Header(for: attributes) else { return nil }

        var spki = Data(header)
        spki.append(keyData)

        return Data(SHA256.hash(data: spki)).base64EncodedString()
    }

    private static func asn1Header(for attributes: [String: Any]) -> [UInt8]? {
        let keyType = attributes[kSecAttrKeyType as String] as? String
        let keySize = attributes[kSecAttrKeySizeInBits as String] as? Int

        let isRSA = keyType == (kSecAttrKeyTypeRSA as String)
        let isEC = keyType == (kSecAttrKeyTypeECSECPrimeRandom as String)

        switch (isRSA, isEC, keySize) {
        case (true, _, 2048):
            return [
                0x30, 0x82, 0x01, 0x22, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86,
                0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00, 0x03,
                0x82, 0x01, 0x0f, 0x00
            ]
        case (true, _, 4096):
            return [
                0x30, 0x82, 0x02, 0x22, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86,
                0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00, 0x03,
                0x82, 0x02, 0x0f, 0x00
            ]
        case (_, true, 256):
            return [
                0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce,
                0x3d, 0x02, 0x01, 0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d,
                0x03, 0x01, 0x07, 0x03, 0x42, 0x00
            ]
        case (_, true, 384):
            return [
                0x30, 0x76, 0x30, 0x10, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce,
                0x3d, 0x02, 0x01, 0x06, 0x05, 0x2b, 0x81, 0x04, 0x00, 0x22,
                0x03, 0x62, 0x00
            ]
        default:
            // Unrecognised key type. Returning nil means this certificate cannot
            // satisfy a pin, so the connection fails closed rather than open.
            return nil
        }
    }
}
