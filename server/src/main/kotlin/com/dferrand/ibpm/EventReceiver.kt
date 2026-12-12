package com.dferrand.ibpm

import com.fasterxml.jackson.databind.DeserializationFeature
import io.micrometer.core.instrument.MeterRegistry
import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.databind.ObjectMapper
import org.springframework.beans.factory.annotation.Value
import org.springframework.context.SmartLifecycle
import org.springframework.stereotype.Component
import org.springframework.stereotype.Service
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors

enum class IngestResult { ACCEPTED, INVALID, DUPLICATE }

@Service
class EventStore(private val repository: EventRepository) {
    private val emitters = CopyOnWriteArrayList<SseEmitter>()

    @Synchronized
    fun add(node: JsonNode): IngestResult {
        if (!node.isObject || node.path("agent").asText().length > 64 ||
            node.path("runId").asText().length > 128 || node.path("version").asInt() != 1 ||
            node.path("agent").asText().isBlank() ||
            node.path("runId").asText().isBlank() ||
            !(node.path("sequence").isIntegralNumber || node.path("sequence").isTextual) ||
            !node.path("sequence").asText().matches(Regex("[0-9]{1,20}")) ||
            !isUtcTimestamp(node.path("timestamp").asText()) ||
            node.path("source").asText().isBlank() ||
            node.path("event").asText().isBlank()) return IngestResult.INVALID
        val normalized = node.deepCopy<com.fasterxml.jackson.databind.node.ObjectNode>()
        normalized.put("sequence", node.path("sequence").asText())
        if (!repository.insert(normalized)) return IngestResult.DUPLICATE
        emitters.forEach { emitter ->
            try { emitter.send(SseEmitter.event().name("event").data(normalized)) }
            catch (_: Exception) { emitters.remove(emitter); runCatching { emitter.complete() } }
        }
        return IngestResult.ACCEPTED
    }

    @Synchronized fun recent(): List<JsonNode> = repository.recent()
    @Synchronized fun systems(): List<String> = repository.systems()
    fun sessions() = repository.sessions()
    fun stream(): SseEmitter {
        val emitter = SseEmitter(0L)
        emitters.add(emitter)
        emitter.onCompletion { emitters.remove(emitter) }
        emitter.onTimeout { emitters.remove(emitter) }
        return emitter
    }
}

@RestController
@RequestMapping("/api")
class EventController(private val store: EventStore) {
    @GetMapping("/events") fun events() = store.recent()
    @GetMapping("/systems") fun systems() = store.systems()
    @GetMapping("/sessions") fun sessions() = repositorySessions()
    private fun repositorySessions() = store.sessions()
    @GetMapping("/stream") fun stream() = store.stream()
}

// One global limiter per failure category, not per untrusted sender.
internal class WarningLimiter(private val intervalNanos: Long = 60_000_000_000L) {
    private var last: Long? = null
    private var suppressed = 0L
    fun record(now: Long): Long? {
        val previous = last
        if (previous != null && now - previous < intervalNanos) {
            suppressed++
            return null
        }
        last = now
        return suppressed.also { suppressed = 0 }
    }
}

@Component
class DatagramIngestor(mapper: ObjectMapper, private val store: EventStore, registry: MeterRegistry) {
    private val logger = org.slf4j.LoggerFactory.getLogger(DatagramIngestor::class.java)
    private val reader = mapper.readerFor(JsonNode::class.java)
        .with(DeserializationFeature.FAIL_ON_TRAILING_TOKENS)
    private val received = registry.counter("ibpm.udp.received")
    private val outcomes = listOf("accepted", "invalid", "duplicate", "malformed", "oversized", "processing_error")
        .associateWith { registry.counter("ibpm.udp.outcomes", "result", it) }
    private val warnings = outcomes.keys.associateWith { WarningLimiter() }

    private fun reject(result: String, sender: String, length: Int, error: Exception? = null) {
        outcomes.getValue(result).increment()
        val suppressed = warnings.getValue(result).record(System.nanoTime()) ?: return
        // Never log raw packet contents or parser exceptions containing payload excerpts.
        val message = "UDP event $result from $sender ($length bytes; $suppressed warnings suppressed)"
        if (error == null) logger.warn(message) else logger.error(message, error)
    }

    fun ingest(packet: DatagramPacket) {
        received.increment()
        val sender = "${packet.address?.hostAddress ?: "unknown"}:${packet.port}"
        if (packet.length > 8192) {
            reject("oversized", sender, packet.length)
            return
        }
        val node = try {
            reader.readValue<JsonNode>(packet.data, packet.offset, packet.length)
        } catch (_: Exception) {
            reject("malformed", sender, packet.length)
            return
        }
        if (node == null || !node.isObject) {
            reject("invalid", sender, packet.length)
            return
        }
        try {
            when (store.add(node)) {
                IngestResult.ACCEPTED -> outcomes.getValue("accepted").increment()
                IngestResult.DUPLICATE -> outcomes.getValue("duplicate").increment()
                IngestResult.INVALID -> reject("invalid", sender, packet.length)
            }
        } catch (ex: Exception) {
            reject("processing_error", sender, packet.length, ex)
        }
    }
}

@Component
class UdpReceiver(
    private val ingestor: DatagramIngestor,
    @Value("\${ibpm.udp-port:5514}") private val port: Int,
    @Value("\${ibpm.udp-bind:127.0.0.1}") private val bind: String
) : SmartLifecycle {
    private val logger = org.slf4j.LoggerFactory.getLogger(UdpReceiver::class.java)
    @Volatile private var running = false
    @Volatile private var socket: DatagramSocket? = null
    private var executor: java.util.concurrent.ExecutorService? = null

    @Synchronized override fun start() {
        if (running) return
        val receiver = DatagramSocket(port, InetAddress.getByName(bind))
        socket = receiver
        val worker = Executors.newSingleThreadExecutor { r ->
            Thread(r, "ibpm-udp-receiver").apply { isDaemon = true }
        }
        executor = worker
        running = true
        worker.submit {
            // Extra byte detects oversized datagrams even when truncated by UDP.
            val buffer = ByteArray(8193)
            try {
                while (!receiver.isClosed) {
                    val packet = DatagramPacket(buffer, buffer.size)
                    receiver.receive(packet)
                    ingestor.ingest(packet)
                }
            } catch (ex: Exception) {
                if (!receiver.isClosed) logger.error("UDP listener stopped unexpectedly", ex)
            } finally {
                receiver.close()
                if (socket === receiver) running = false
                worker.shutdown()
            }
        }
        logger.info("IBPM UDP listener bound to {}:{}", bind, receiver.localPort)
    }
    @Synchronized override fun stop() {
        running = false
        socket?.close()
        executor?.shutdownNow()
        executor?.awaitTermination(5, java.util.concurrent.TimeUnit.SECONDS)
    }
    override fun isRunning() = running
}
