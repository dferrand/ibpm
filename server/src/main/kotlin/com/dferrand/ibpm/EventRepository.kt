package com.dferrand.ibpm

import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.databind.ObjectMapper
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.dao.DuplicateKeyException
import org.springframework.stereotype.Repository
import jakarta.annotation.PostConstruct
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.Duration

@Repository
class EventRepository(private val jdbc: JdbcTemplate, private val mapper: ObjectMapper) {
    @PostConstruct
    fun initialize() {
        // Use JDBC metadata rather than vendor-specific IF NOT EXISTS.
        val exists = jdbc.execute(org.springframework.jdbc.core.ConnectionCallback<Boolean> { connection ->
            connection.metaData.getTables(null, connection.schema, "IBPM_EVENT", arrayOf("TABLE")).use { it.next() }
        }) ?: false
        if (!exists) {
            jdbc.execute("""CREATE TABLE IBPM_EVENT (
                EVENT_ID BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                AGENT VARCHAR(64) NOT NULL,
                RUN_ID VARCHAR(128) NOT NULL,
                EVENT_SEQ DECIMAL(20,0) NOT NULL,
                ENTRY_IDX INTEGER NOT NULL,
                PAYLOAD CLOB NOT NULL,
                UNIQUE (AGENT, RUN_ID, EVENT_SEQ, ENTRY_IDX)
            )""")
        }
    }

    fun insert(node: JsonNode): Boolean {
        if (node.path("agent").asText().length > 64 || node.path("runId").asText().length > 128) return false
        return try {
            jdbc.update("INSERT INTO IBPM_EVENT (AGENT,RUN_ID,EVENT_SEQ,ENTRY_IDX,PAYLOAD) VALUES (?,?,?,?,?)",
                node.path("agent").asText(), node.path("runId").asText(),
                node.path("sequence").asText().toBigDecimal(), node.path("entryIndex").asInt(0),
                mapper.writeValueAsString(node))
            true
        } catch (_: DuplicateKeyException) { false }
    }

    fun recent(): List<JsonNode> = jdbc.query(
        "SELECT PAYLOAD FROM IBPM_EVENT ORDER BY EVENT_ID DESC FETCH FIRST 500 ROWS ONLY"
    ) { rs, _ -> mapper.readTree(rs.getString(1)) }

    fun systems(): List<String> = jdbc.query("SELECT DISTINCT AGENT FROM IBPM_EVENT ORDER BY AGENT") { rs, _ -> rs.getString(1) }

    // Reconstruct sessions in agent sequence order, not UDP arrival order.
    // This initial implementation reads history on demand; optimize with
    // materialized session tables when volume warrants it.
    fun sessions(): List<BackupSession> {
        val events = jdbc.query("SELECT PAYLOAD FROM IBPM_EVENT ORDER BY AGENT,RUN_ID,EVENT_SEQ,ENTRY_IDX") { rs, _ ->
            mapper.readTree(rs.getString(1))
        }
        return correlate(events)
    }
}

data class BackupSession(
    val id: String, val agent: String, val runId: String, val controlGroup: String,
    val startedAt: String, var endedAt: String? = null, var status: String = "RUNNING",
    var lastFile: String? = null, var volume: String? = null, var device: String? = null,
    var completedEntries: Int = 0, var durationSeconds: Double? = null,
    var estimatedTotalSeconds: Double? = null, var historicalSamples: Int = 0
)

internal fun correlate(events: List<JsonNode>): List<BackupSession> {
    val sessions = mutableListOf<BackupSession>()
    val active = mutableMapOf<Pair<String,String>, BackupSession>()
    val entries = mutableMapOf<String, MutableSet<String>>()
    for (event in events) {
        fun field(name: String) = event.path(name).asText()
        val key = field("agent") to field("runId")
        val group = field("controlGroup")
        when (field("event")) {
            "CONTROL_GROUP_START" -> {
                active.remove(key)?.status = "INCOMPLETE"
                val id = key.first + ":" + key.second + ":" + field("sequence").toBigDecimal().toPlainString()
                val session = BackupSession(id, key.first, key.second, group, field("timestamp"))
                sessions.add(session)
                active[key] = session
            }
            "TAPE_FILE_ACCESS" -> active[key]?.let {
                it.lastFile = field("fileLabel"); it.volume = field("volume"); it.device = field("device")
            }
            "CONTROL_GROUP_ITEMS_PROCESSED" -> active[key]?.let {
                if (it.controlGroup == group && event.has("entryIndex")) {
                    val seen = entries.getOrPut(it.id) { mutableSetOf() }
                    seen.add(field("entrySequence"))
                    it.completedEntries = seen.size
                }
            }
            "CONTROL_GROUP_COMPLETION" -> active[key]?.let {
                if (it.controlGroup == group) {
                    it.endedAt = field("timestamp")
                    it.status = field("status").ifBlank { "UNKNOWN" }
                    it.durationSeconds = elapsed(it.startedAt, field("timestamp"))
                    active.remove(key)
                }
            }
        }
    }
    // Comparable group history only. No claim that this is byte progress.
    for (session in sessions) {
        val history = sessions.filter { it.agent == session.agent && it.controlGroup == session.controlGroup &&
            it.status == "NORMAL" && it.endedAt != null && it.endedAt!! < session.startedAt }
            .sortedByDescending { it.endedAt }.take(10).mapNotNull { it.durationSeconds }.sorted()
        session.historicalSamples = history.size
        if (history.size >= 3) {
            val middle = history.size / 2
            session.estimatedTotalSeconds = if (history.size % 2 == 1) history[middle]
                else (history[middle - 1] + history[middle]) / 2
        }
    }
    return sessions.sortedByDescending { it.startedAt }
}

private fun elapsed(start: String, end: String): Double? {
    val duration = runCatching { Duration.between(OffsetDateTime.parse(start), OffsetDateTime.parse(end)) }
        .recoverCatching { Duration.between(LocalDateTime.parse(start), LocalDateTime.parse(end)) }.getOrNull()
    return duration?.takeUnless { it.isNegative }?.let { it.seconds + it.nano / 1e9 }
}
