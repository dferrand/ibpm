package com.dferrand.ibpm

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

@Service
class EventStore(private val repository: EventRepository) {
    private val emitters = CopyOnWriteArrayList<SseEmitter>()

    @Synchronized
    fun add(node: JsonNode) {
        if (node.path("version").asInt() != 1 ||
            node.path("agent").asText().isBlank() ||
            node.path("runId").asText().isBlank() ||
            !(node.path("sequence").isIntegralNumber || node.path("sequence").isTextual) ||
            !node.path("sequence").asText().matches(Regex("[0-9]{1,20}")) ||
            node.path("timestamp").asText().isBlank() ||
            node.path("source").asText().isBlank() ||
            node.path("event").asText().isBlank()) return
        val normalized = node.deepCopy<com.fasterxml.jackson.databind.node.ObjectNode>()
        normalized.put("sequence", node.path("sequence").asText())
        if (!repository.insert(normalized)) return
        emitters.forEach { emitter ->
            try { emitter.send(SseEmitter.event().name("event").data(normalized)) }
            catch (_: Exception) { emitters.remove(emitter); emitter.complete() }
        }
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

@Component
class UdpReceiver(
    private val mapper: ObjectMapper,
    private val store: EventStore,
    @Value("\${ibpm.udp-port:5514}") private val port: Int,
    @Value("\${ibpm.udp-bind:127.0.0.1}") private val bind: String
) : SmartLifecycle {
    private val logger = org.slf4j.LoggerFactory.getLogger(UdpReceiver::class.java)
    private val executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "ibpm-udp-receiver").apply { isDaemon = true }
    }
    @Volatile private var running = false
    private var socket: DatagramSocket? = null

    override fun start() {
        if (running) return
        socket = DatagramSocket(port, InetAddress.getByName(bind))
        running = true
        executor.submit {
            val buffer = ByteArray(8192)
            while (running) {
                try {
                    val packet = DatagramPacket(buffer, buffer.size)
                    socket?.receive(packet)
                    if (packet.length > 0) {
                        val node = mapper.readTree(packet.data, packet.offset, packet.length)
                        if (node.isObject) store.add(node)
                    }
                } catch (ex: Exception) { if (!running) break; logger.warn("Event receive or persistence failed", ex) }
            }
        }
    }
    override fun stop() {
        running = false
        socket?.close()
        executor.shutdownNow()
    }
    override fun isRunning() = running
}
