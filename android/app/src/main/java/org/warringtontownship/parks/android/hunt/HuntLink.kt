package org.warringtontownship.parks.android.hunt

import java.net.URI
import java.net.URISyntaxException

/** Reads the code from an NFC dot's link, or as a visitor types or pastes it. */
object HuntLink {
    private const val HOST = "trails.warringtoneac.org"
    private const val PATH = "/hunt/t/"
    private val CODE = Regex("[2-9A-HJKMNP-Z]{5}")

    fun parseCode(input: String): String? {
        val text = input.trim()
        val candidate = if ("://" in text) codeInLink(text) else text
        return candidate?.filterNot { it.isWhitespace() || it == '-' }?.uppercase()?.takeIf(CODE::matches)
    }

    private fun codeInLink(text: String): String? {
        val uri = try {
            URI(text)
        } catch (_: URISyntaxException) {
            return null
        }
        if (uri.scheme != "https" || uri.host != HOST || uri.path != PATH) return null
        return uri.query?.split("&")?.find { it.startsWith("c=") }?.removePrefix("c=")
    }
}
