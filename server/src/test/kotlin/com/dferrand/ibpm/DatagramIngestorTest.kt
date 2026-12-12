package com.dferrand.ibpm

import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import io.micrometer.core.instrument.simple.SimpleMeterRegistry
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test
import org.mockito.Mockito.*
import java.net.DatagramPacket

class DatagramIngestorTest {
    @Test fun classifiesPacketsAndContinuesAfterFailure() {
        val mapper = jacksonObjectMapper()
        val store = mock(EventStore::class.java)
        val registry = SimpleMeterRegistry()
        val ingestor = DatagramIngestor(mapper, store, registry)
        val json = """{"version":1,"agent":"A","runId":"R","sequence":"1","timestamp":"2026-12-11T00:00:00Z","source":"TEST","event":"AGENT_TEST"}"""
        val node = mapper.readTree(json)
        `when`(store.add(node)).thenReturn(IngestResult.ACCEPTED, IngestResult.DUPLICATE)
            .thenThrow(IllegalStateException("database unavailable")).thenReturn(IngestResult.ACCEPTED)
        fun send(value: String) {
            val bytes = value.toByteArray(Charsets.UTF_8)
            ingestor.ingest(DatagramPacket(bytes, bytes.size))
        }
        send("<134>syslog")
        send("{} {}")
        send("[]")
        send("x".repeat(8193))
        send(json)
        send(json)
        send(json)
        send(json)
        assertEquals(8.0, registry.get("ibpm.udp.received").counter().count())
        for ((result, count) in mapOf("accepted" to 2.0, "malformed" to 2.0,
            "invalid" to 1.0, "oversized" to 1.0, "duplicate" to 1.0, "processing_error" to 1.0)) {
            assertEquals(count, registry.get("ibpm.udp.outcomes").tag("result", result).counter().count())
        }
        registry.close()
    }

    @Test fun limitsWarnings() {
        val limiter = WarningLimiter(100)
        assertEquals(0L, limiter.record(0))
        assertNull(limiter.record(1))
        assertNull(limiter.record(99))
        assertEquals(2L, limiter.record(100))
    }
}
