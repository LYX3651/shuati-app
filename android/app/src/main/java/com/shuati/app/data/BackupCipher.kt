package com.shuati.app.data

import org.bouncycastle.crypto.digests.SHA256Digest
import org.bouncycastle.crypto.generators.PKCS5S2ParametersGenerator
import org.bouncycastle.crypto.params.KeyParameter
import java.security.SecureRandom
import java.text.Normalizer
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** v2: 16-byte salt, 12-byte nonce, settings JSON ciphertext and 16-byte GCM tag.
 * Authenticate the original backup.json bytes, never a re-serialized manifest. */
class LockedSettings(val data: ByteArray, val manifest: ByteArray) {
    fun open(password: String): ByteArray {
        require(password.isNotEmpty() && data.size > 44)
        val cipher = cipher(Cipher.DECRYPT_MODE, password, data.copyOfRange(0, 16),
            data.copyOfRange(16, 28), manifest)
        return cipher.doFinal(data, 28, data.size - 28)
    }

    companion object {
        fun validPassword(password: String): Boolean =
            password.trim().let { it.codePointCount(0, it.length) >= 8 }

        fun seal(json: ByteArray, password: String, manifest: ByteArray): ByteArray {
            require(validPassword(password)) { "请设置至少 8 位的备份密码" }
            val rng = SecureRandom()
            val salt = ByteArray(16).also(rng::nextBytes)
            val nonce = ByteArray(12).also(rng::nextBytes)
            return salt + nonce + cipher(Cipher.ENCRYPT_MODE, password, salt, nonce, manifest).doFinal(json)
        }

        private fun cipher(mode: Int, password: String, salt: ByteArray, nonce: ByteArray, manifest: ByteArray): Cipher {
            val bytes = Normalizer.normalize(password, Normalizer.Form.NFC).toByteArray(Charsets.UTF_8)
            val generator = PKCS5S2ParametersGenerator(SHA256Digest())
            generator.init(bytes, salt, 600_000)
            val key = try {
                (generator.generateDerivedParameters(256) as KeyParameter).key
            } finally {
                bytes.fill(0)
            }
            return try {
                Cipher.getInstance("AES/GCM/NoPadding").apply {
                    init(mode, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
                    updateAAD(manifest)
                }
            } finally {
                key.fill(0)
            }
        }
    }
}
