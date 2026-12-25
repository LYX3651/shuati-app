package com.shuati.app.data

import kotlinx.serialization.Serializable
import java.net.URI
import java.util.UUID

@Serializable
data class AIProvider(
    val id: String = UUID.randomUUID().toString(),
    val name: String = "",
    val baseURL: String = "",
    val model: String = "",
    val apiKey: String = ""
) {
    fun trimmed() = copy(name = name.trim(), baseURL = baseURL.trim(), model = model.trim(), apiKey = apiKey.trim())

    val endpointURL: URI? get() = runCatching {
        val address = baseURL.trim()
        URI(if ("://" in address) address else "https://$address").takeIf {
            it.scheme?.lowercase() in setOf("https", "http") && !it.host.isNullOrEmpty() &&
                it.userInfo == null && it.query == null && it.fragment == null
        }
    }.getOrNull()
    val configured get() = endpointURL != null && model.isNotBlank() && apiKey.isNotBlank()

    fun changeAddress(address: String) = copy(baseURL = address,
        apiKey = if (baseURL.isNotEmpty() && baseURL != address) "" else apiKey)

    fun fill(preset: AIPreset) = changeAddress(preset.baseURL).copy(name = preset.name, model = preset.model)

    override fun toString() = "AIProvider(id=$id)"
}

/** Store the active ID and all credentials in one snapshot; a name or host is not a unique ID. */
@Serializable
data class AIProviders(val items: List<AIProvider> = emptyList(), val activeID: String = "") {
    val active get() = items.firstOrNull { it.id == activeID }

    fun normalized(): AIProviders {
        val seen = mutableSetOf<String>()
        val list = items.map {
            if (it.id.isEmpty() || !seen.add(it.id)) it.copy(id = UUID.randomUUID().toString()) else it
        }
        return AIProviders(list, if (activeID in seen) activeID else list.firstOrNull()?.id.orEmpty())
    }

    fun select(id: String) = if (items.any { it.id == id }) copy(activeID = id) else this

    fun save(p: AIProvider): AIProviders = if (items.any { it.id == p.id }) {
        copy(items = items.map { if (it.id == p.id) p else it })
    } else AIProviders(items + p, p.id)

    fun remove(id: String): AIProviders {
        val list = items.filterNot { it.id == id }
        return AIProviders(list, if (id == activeID) list.firstOrNull()?.id.orEmpty() else activeID)
    }

    companion object {
        fun legacy(address: String?, model: String?, key: String?): AIProviders {
            if (address == null && model == null && key.isNullOrEmpty()) return AIProviders()
            val preset = Settings.presets.first()
            val base = address ?: preset.baseURL
            val name = Settings.presets.firstOrNull { it.baseURL == base }?.name ?: "自定义接口"
            return AIProviders().save(AIProvider(name = name, baseURL = base, model = model ?: preset.model, apiKey = key.orEmpty()))
        }
    }
}
