package com.dferrand.ibpm

import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class EventStoreTest {
    @Test fun deduplicatesEvents() {
        val store = EventStore()
        val event = jacksonObjectMapper().readTree("""{"version":1,"agent":"A","runId":"R","sequence":1,"timestamp":"2026-12-11T00:00:00Z","source":"SIMULATOR","event":"PHASE_START"}""")
        store.add(event)
        store.add(event)
        assertEquals(1, store.recent().size)
        assertEquals(listOf("A"), store.systems())
    }
}
