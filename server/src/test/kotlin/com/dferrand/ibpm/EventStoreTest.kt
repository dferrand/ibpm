package com.dferrand.ibpm

import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class EventStoreTest {
    @Test fun deduplicatesEvents() {
        val mapper = jacksonObjectMapper()
        val ds = org.springframework.jdbc.datasource.embedded.EmbeddedDatabaseBuilder()
            .generateUniqueName(true).setType(org.springframework.jdbc.datasource.embedded.EmbeddedDatabaseType.H2).build()
        try {
        val repo = EventRepository(org.springframework.jdbc.core.JdbcTemplate(ds), mapper)
        repo.initialize()
        val store = EventStore(repo)
        val event = jacksonObjectMapper().readTree("""{"version":1,"agent":"A","runId":"R","sequence":1,"timestamp":"2026-12-11T00:00:00Z","source":"SIMULATOR","event":"PHASE_START"}""")
        store.add(event)
        store.add(event)
        assertEquals(1, store.recent().size)
        assertEquals(listOf("A"), store.systems())
        assertEquals(1, EventStore(repo).recent().size)
        } finally { ds.shutdown() }
    }
}
