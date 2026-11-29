import CryptoKit
import Foundation

// Locks a check-in answer so only the person who asked can read it, in exactly the format the web family
// page opens (web/js/seal.js, WebCrypto): the asker's browser sends a P-256 public key (JWK) with the
// question; this phone makes a one-time key pair, ECDH gives a shared secret, and that secret is the
// AES-GCM 256 key (WebCrypto's deriveKey uses the raw secret, no KDF). The result is
// {epk: JWK, iv: base64, data: base64(ciphertext + tag)}. The server only ever holds the locked text.
//
// Saved updates use one secret key per trip instead (the "link key"), carried only in the family link
// after "#k=", base64url without padding, 32 bytes. Locked as {iv, data} (base64).
enum Seal {
    struct BadKey: Error {}

    // ---- Base64 the way the web code writes it ----
    static func b64(_ data: Data) -> String { data.base64EncodedString() }
    static func unb64(_ s: String) -> Data? { Data(base64Encoded: s) }
    static func b64url(_ data: Data) -> String {
        b64(data).replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func unb64url(_ s: String) -> Data? {
        let plain = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return unb64(plain + String(repeating: "=", count: (4 - plain.count % 4) % 4))
    }

    // ---- JWK (EC P-256) ----
    // A public key from the JWK the asker's browser exported (as a JSON object or as its JSON text).
    static func publicKey(jwk: [String: Any]) throws -> P256.KeyAgreement.PublicKey {
        guard jwk["kty"] as? String == "EC", jwk["crv"] as? String == "P-256",
              let x = (jwk["x"] as? String).flatMap(unb64url), let y = (jwk["y"] as? String).flatMap(unb64url),
              x.count == 32, y.count == 32 else { throw BadKey() }
        return try P256.KeyAgreement.PublicKey(x963Representation: Data([0x04]) + x + y)
    }

    static func publicKey(jwkText: String) throws -> P256.KeyAgreement.PublicKey {
        guard let data = jwkText.data(using: .utf8), let jwk = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw BadKey() }
        return try publicKey(jwk: jwk)
    }

    // The same fields WebCrypto's exportKey("jwk") writes for an ECDH public key.
    static func jwk(_ key: P256.KeyAgreement.PublicKey) -> [String: Any] {
        let raw = key.x963Representation // 0x04 | x | y
        return ["kty": "EC", "crv": "P-256", "x": b64url(raw.subdata(in: 1..<33)), "y": b64url(raw.subdata(in: 33..<65)), "ext": true, "key_ops": [String]()]
    }

    static func jwk(private key: P256.KeyAgreement.PrivateKey) -> [String: Any] {
        var j = jwk(key.publicKey)
        j["d"] = b64url(key.rawRepresentation)
        return j
    }

    private static func aesKey(_ mine: P256.KeyAgreement.PrivateKey, _ theirs: P256.KeyAgreement.PublicKey) throws -> SymmetricKey {
        let secret = try mine.sharedSecretFromKeyAgreement(with: theirs)
        return secret.withUnsafeBytes { SymmetricKey(data: Data($0)) }
    }

    // -> {epk, iv, data}: a one-time public key, the nonce and the locked text (base64).
    static func seal(to theirs: P256.KeyAgreement.PublicKey, _ text: String) throws -> [String: Any] {
        let mine = P256.KeyAgreement.PrivateKey()
        let box = try AES.GCM.seal(Data(text.utf8), using: try aesKey(mine, theirs), nonce: AES.GCM.Nonce())
        return ["epk": jwk(mine.publicKey), "iv": b64(Data(box.nonce)), "data": b64(box.ciphertext + box.tag)]
    }

    // Throws if the answer wasn't locked for this key. (The web page does this; here it's for tests.)
    static func unseal(_ mine: P256.KeyAgreement.PrivateKey, _ sealed: [String: Any]) throws -> String {
        guard let epk = sealed["epk"] as? [String: Any], let iv = (sealed["iv"] as? String).flatMap(unb64),
              let data = (sealed["data"] as? String).flatMap(unb64), data.count >= 16 else { throw BadKey() }
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: data.dropLast(16), tag: data.suffix(16))
        return String(decoding: try AES.GCM.open(box, using: try aesKey(mine, try publicKey(jwk: epk))), as: UTF8.self)
    }

    // ---- The family link key ----
    static func makeLinkKey() -> String { b64url(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }) }

    private static func linkKey(_ key: String) throws -> SymmetricKey {
        guard let raw = unb64url(key), raw.count == 32 else { throw BadKey() }
        return SymmetricKey(data: raw)
    }

    // -> {iv, data} (base64).
    static func lock(with key: String, _ text: String) throws -> [String: String] {
        let box = try AES.GCM.seal(Data(text.utf8), using: try linkKey(key), nonce: AES.GCM.Nonce())
        return ["iv": b64(Data(box.nonce)), "data": b64(box.ciphertext + box.tag)]
    }

    // Throws with the wrong key or a damaged lock.
    static func open(with key: String, _ lock: [String: String]) throws -> String {
        guard let iv = lock["iv"].flatMap(unb64), let data = lock["data"].flatMap(unb64), data.count >= 16 else { throw BadKey() }
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: data.dropLast(16), tag: data.suffix(16))
        return String(decoding: try AES.GCM.open(box, using: try linkKey(key)), as: UTF8.self)
    }

    // A dictionary as compact JSON text (what the web code's JSON.stringify gives).
    static func json(_ object: Any) -> String {
        (try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
}
