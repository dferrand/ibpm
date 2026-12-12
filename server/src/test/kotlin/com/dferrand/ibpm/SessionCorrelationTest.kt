package com.dferrand.ibpm

import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test

class SessionCorrelationTest {
    private val mapper = jacksonObjectMapper()
    private fun event(seq: Int, type: String, time: String, extra: String = ""): JsonNode =
        mapper.readTree("""{"agent":"A","runId":"R","sequence":"$seq","controlGroup":"NIGHTLY","timestamp":"2026-12-11T${time}Z","event":"$type"$extra}""")

    @Test fun repeatedRunsAndEntryDetails() {
        val sessions = correlate(listOf(
            event(1,"CONTROL_GROUP_START","01:00:00"),
            event(2,"CONTROL_GROUP_ITEMS_PROCESSED","01:00:01", ""","entryCount":1"""),
            event(2,"CONTROL_GROUP_ITEMS_PROCESSED","01:00:01", ""","entryIndex":1,"entrySequence":10"""),
            event(3,"CONTROL_GROUP_COMPLETION","01:00:10", ",\"status\":\"NORMAL\""),
            event(4,"CONTROL_GROUP_START","02:00:00"),
            event(5,"TAPE_FILE_ACCESS","02:00:01", ",\"fileLabel\":\"LIB\",\"volume\":\"VOL001\"")
        ))
        assertEquals(2, sessions.size)
        assertNotEquals(sessions[0].id,sessions[1].id)
        assertEquals("RUNNING",sessions[0].status)
        assertEquals("LIB",sessions[0].lastFile)
        assertEquals(1,sessions[1].completedEntries)
        assertEquals(10.0,sessions[1].durationSeconds)
    }

    @Test fun missingCompletionIsSuperseded() {
        val sessions = correlate(listOf(event(1,"CONTROL_GROUP_START","01:00:00"),
            event(2,"CONTROL_GROUP_START","02:00:00")))
        assertEquals("INCOMPLETE",sessions[1].status)
        assertNull(sessions[1].durationSeconds)
    }

    @Test fun medianRequiresThreeNormalRuns() {
        val events = mutableListOf<JsonNode>()
        for (i in 1..3) {
            events.add(event(i*2-1,"CONTROL_GROUP_START","0$i:00:00"))
            events.add(event(i*2,"CONTROL_GROUP_COMPLETION","0$i:00:${i}0", ",\"status\":\"NORMAL\""))
        }
        events.add(event(7,"CONTROL_GROUP_START","04:00:00"))
        val sessions = correlate(events)
        assertEquals(3,sessions[0].historicalSamples)
        assertEquals(20.0,sessions[0].estimatedTotalSeconds)
        assertNull(sessions[1].estimatedTotalSeconds)
    }

    private fun native(seq: Int, type: String, timestamp: String, number: String = "123456",
                       extra: String = "", agent: String = "A"): JsonNode {
        val date = timestamp.take(10).replace("-", "")
        return mapper.readTree("""{"agent":"$agent","runId":"$number-USER-JOB-$date","job":{"number":"$number","user":"USER","name":"JOB"},"sequence":"$seq","controlGroup":"NIGHTLY","timestamp":"${timestamp}Z","event":"$type"$extra}""")
    }

    @Test fun crossesMidnightWithoutChangingSessionId() {
        val sessions = correlate(listOf(
            native(1,"CONTROL_GROUP_START","2026-12-11T23:00:00"),
            native(2,"TAPE_FILE_ACCESS","2026-12-12T00:01:00", extra = ",\"fileLabel\":\"LIB\",\"volume\":\"VOL001\""),
            native(3,"CONTROL_GROUP_ITEMS_PROCESSED","2026-12-12T01:00:00", extra = ""","entryIndex":1,"entrySequence":10"""),
            native(4,"CONTROL_GROUP_COMPLETION","2026-12-12T04:00:00", extra = ",\"status\":\"NORMAL\"")
        ))
        val session = sessions.single()
        assertEquals("A:123456-USER-JOB-20261211:1", session.id)
        assertEquals("NORMAL", session.status)
        assertEquals(18000.0, session.durationSeconds)
        assertEquals("LIB", session.lastFile)
        assertEquals(1, session.completedEntries)
    }

    @Test fun isolatesJobsAndAgentsAcrossMidnight() {
        val sessions = correlate(listOf(
            native(1,"CONTROL_GROUP_START","2026-12-11T23:00:00"),
            native(2,"CONTROL_GROUP_START","2026-12-11T23:01:00", number = "654321"),
            native(3,"CONTROL_GROUP_START","2026-12-11T23:02:00", agent = "B"),
            native(4,"CONTROL_GROUP_COMPLETION","2026-12-12T01:00:00", extra = ",\"status\":\"NORMAL\"")
        ))
        assertEquals(3, sessions.size)
        assertEquals(1, sessions.count { it.status == "NORMAL" })
        assertEquals(2, sessions.count { it.status == "RUNNING" })
    }

    @Test fun nextStartSupersedesUnfinishedJobAcrossMidnight() {
        val sessions = correlate(listOf(
            native(1,"CONTROL_GROUP_START","2026-12-11T23:00:00"),
            native(2,"CONTROL_GROUP_START","2026-12-12T01:00:00")
        ))
        assertEquals("INCOMPLETE", sessions[1].status)
        assertEquals("RUNNING", sessions[0].status)
    }
    @Test fun rejectsAmbiguousTime() {
        assertFalse(isUtcTimestamp("2026-12-11T01:00:00"))
        assertFalse(isUtcTimestamp("2026-12-11T01:00:00+01:00"))
        assertTrue(isUtcTimestamp("2026-12-11T01:00:00.123456Z"))
    }
}
