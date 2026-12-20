package com.privateagent.private_agent

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.util.Base64
import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.Content
import com.google.ai.edge.litertlm.Contents
import com.google.ai.edge.litertlm.ConversationConfig
import com.google.ai.edge.litertlm.Engine
import com.google.ai.edge.litertlm.EngineConfig
import com.google.ai.edge.litertlm.Message
import com.google.ai.edge.litertlm.SamplerConfig
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * App-owned on-device LLM runtime.
 *
 * The model is downloaded only after the user starts the download from Settings.
 * It is stored in the application's private files directory, never in the APK
 * or shared storage. All LiteRT-LM Engine/Conversation operations are serialized
 * on one executor, as required by the LiteRT-LM Android integration guide.
 */
class OnDeviceAiManager(context: Context) :
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler {

    companion object {
        private const val METHOD_CHANNEL = "com.privateagent/on_device_ai"
        private const val EVENT_CHANNEL = "com.privateagent/on_device_ai/events"

        private const val MODEL_NAME = "Gemma 4 E2B"
        private const val MODEL_FILE_NAME = "gemma-4-E2B-it.litertlm"
        private const val MODEL_DIRECTORY = "models"

        // Pinned Hugging Face revision. The SHA-256 below is checked before the
        // completed file is atomically moved into its final location.
        private const val MODEL_URL =
            "https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/ee5aff3/gemma-4-E2B-it.litertlm"
        private const val MODEL_SHA256 =
            "3bbd6af6e175fec302cf1a0ebbbf13a0dd15a446215e20abec980042d9f27415"

        // The published file is approximately 2.48 GB. Hash verification is the
        // authoritative integrity check; this lower bound catches short files.
        private const val MIN_MODEL_BYTES = 2_300_000_000L
        private const val REQUIRED_FREE_BYTES = 3_250_000_000L
    }

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val inferenceExecutor = Executors.newSingleThreadExecutor()
    private val downloadExecutor = Executors.newSingleThreadExecutor()
    private val downloadRunning = AtomicBoolean(false)

    private val modelDirectory = File(appContext.filesDir, MODEL_DIRECTORY)
    private val modelFile = File(modelDirectory, MODEL_FILE_NAME)
    private val partialFile = File(modelDirectory, "$MODEL_FILE_NAME.part")

    @Volatile private var engine: Engine? = null
    @Volatile private var activeBackend = "not loaded"
    @Volatile private var lastError: String? = null
    @Volatile private var eventSink: EventChannel.EventSink? = null

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler(this)
        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(statusSnapshot())
            "downloadModel" -> startDownload(result)
            "generate" -> generate(call, result)
            "unloadModel" -> unloadModel(result)
            "deleteModel" -> deleteModel(result)
            else -> result.notImplemented()
        }
    }

    private fun statusSnapshot(): Map<String, Any?> {
        val free = try {
            StatFs(appContext.filesDir.absolutePath).availableBytes
        } catch (_: Exception) {
            0L
        }
        return mapOf(
            "modelName" to MODEL_NAME,
            "modelFileName" to MODEL_FILE_NAME,
            "modelInstalled" to (modelFile.isFile && modelFile.length() >= MIN_MODEL_BYTES),
            "modelSizeBytes" to if (modelFile.isFile) modelFile.length() else 0L,
            "minimumModelBytes" to MIN_MODEL_BYTES,
            "availableStorageBytes" to free,
            "requiredFreeBytes" to REQUIRED_FREE_BYTES,
            "modelLoaded" to (engine != null),
            "backend" to activeBackend,
            "downloading" to downloadRunning.get(),
            "lastError" to lastError
        )
    }

    private fun startDownload(result: MethodChannel.Result) {
        if (!downloadRunning.compareAndSet(false, true)) {
            result.error("DOWNLOAD_BUSY", "A model download is already running.", null)
            return
        }

        downloadExecutor.execute {
            try {
                modelDirectory.mkdirs()
                if (modelFile.isFile && modelFile.length() >= MIN_MODEL_BYTES) {
                    postSuccess(result, statusSnapshot())
                    return@execute
                }

                val freeBytes = StatFs(appContext.filesDir.absolutePath).availableBytes
                if (freeBytes < REQUIRED_FREE_BYTES) {
                    throw IllegalStateException(
                        "Not enough free storage. Gemma 4 E2B needs about 2.48 GB (2.31 GiB); " +
                            "keep at least 3.25 GB (about 3.0 GiB) free before downloading."
                    )
                }

                emitProgress("starting", 0L, -1L)
                downloadModelFile()
                lastError = null
                emitProgress("complete", modelFile.length(), modelFile.length())
                postSuccess(result, statusSnapshot())
            } catch (error: Exception) {
                lastError = error.message ?: "Model download failed."
                emitProgress("error", 0L, -1L, lastError)
                mainHandler.post {
                    result.error("MODEL_DOWNLOAD_FAILED", lastError, statusSnapshot())
                }
            } finally {
                downloadRunning.set(false)
            }
        }
    }

    private fun downloadModelFile() {
        var offset = if (partialFile.isFile) partialFile.length() else 0L
        val connection = (URL(MODEL_URL).openConnection() as HttpURLConnection).apply {
            instanceFollowRedirects = true
            connectTimeout = 30_000
            readTimeout = 90_000
            setRequestProperty("User-Agent", "PrivateAgent-Android")
            if (offset > 0L) setRequestProperty("Range", "bytes=$offset-")
        }

        try {
            val responseCode = connection.responseCode
            val append = offset > 0L && responseCode == HttpURLConnection.HTTP_PARTIAL
            if (responseCode != HttpURLConnection.HTTP_OK && !append) {
                throw IllegalStateException("Model server returned HTTP $responseCode.")
            }

            if (!append) {
                offset = 0L
                if (partialFile.exists() && !partialFile.delete()) {
                    throw IllegalStateException("Could not reset the incomplete model download.")
                }
            }

            val responseLength = connection.contentLengthLong
            val contentRange = connection.getHeaderField("Content-Range")
            val totalBytes = if (contentRange != null) {
                Regex("/(\\d+)$").find(contentRange)?.groupValues?.getOrNull(1)?.toLongOrNull()
                    ?: (if (responseLength > 0) offset + responseLength else -1L)
            } else if (responseLength > 0L) {
                offset + responseLength
            } else {
                -1L
            }

            connection.inputStream.use { input ->
                FileOutputStream(partialFile, append).use { output ->
                    val buffer = ByteArray(1024 * 1024)
                    var downloaded = offset
                    var lastReport = 0L
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        output.write(buffer, 0, count)
                        downloaded += count
                        val now = System.currentTimeMillis()
                        if (now - lastReport >= 300L) {
                            emitProgress("downloading", downloaded, totalBytes)
                            lastReport = now
                        }
                    }
                    output.fd.sync()
                    emitProgress("verifying", downloaded, totalBytes)
                }
            }

            val completedBytes = partialFile.length()
            if (completedBytes < MIN_MODEL_BYTES) {
                throw IllegalStateException(
                    "The model download is incomplete ($completedBytes bytes). " +
                        "Retry the download; the partial file will be resumed when supported."
                )
            }

            val actualHash = sha256(partialFile)
            if (!actualHash.equals(MODEL_SHA256, ignoreCase = true)) {
                partialFile.delete()
                throw IllegalStateException(
                    "Model integrity check failed (SHA-256 mismatch). The incomplete file was removed."
                )
            }

            if (modelFile.exists() && !modelFile.delete()) {
                throw IllegalStateException("Could not replace the previous model file.")
            }
            if (!partialFile.renameTo(modelFile)) {
                throw IllegalStateException("Could not finalize the verified model file.")
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val buffer = ByteArray(1024 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private fun generate(call: MethodCall, result: MethodChannel.Result) {
        val arguments = call.arguments as? Map<*, *>
        val userMessage = arguments?.get("message")?.toString()?.trim().orEmpty()
        if (userMessage.isEmpty()) {
            result.error("EMPTY_PROMPT", "The message is empty.", null)
            return
        }

        val systemPrompt = arguments?.get("systemPrompt")?.toString().orEmpty()
        val rawHistory = arguments?.get("history") as? List<*> ?: emptyList<Any>()
        val imageBase64 = arguments?.get("imageBase64")?.toString()?.trim().orEmpty()
        val audioBase64 = arguments?.get("audioBase64")?.toString()?.trim().orEmpty()

        inferenceExecutor.execute {
            try {
                if (!modelFile.isFile || modelFile.length() < MIN_MODEL_BYTES) {
                    throw IllegalStateException(
                        "The local Gemma model is not installed yet. Open Settings → AI Intelligence Engine " +
                            "and download the on-device model first."
                    )
                }

                val activeEngine = ensureEngine()
                val initialMessages = rawHistory.mapNotNull { entry ->
                    val item = entry as? Map<*, *> ?: return@mapNotNull null
                    val role = item["role"]?.toString()
                    val content = item["content"]?.toString()?.trim().orEmpty()
                    if (content.isEmpty()) return@mapNotNull null
                    when (role) {
                        "user" -> Message.user(content)
                        "assistant" -> Message.model(content)
                        else -> null
                    }
                }.takeLast(12)

                val config = ConversationConfig(
                    systemInstruction = Contents.of(
                        systemPrompt.ifBlank {
                            "You are Jarvis, a helpful personal assistant. Answer in the same language as the user."
                        }
                    ),
                    initialMessages = initialMessages,
                    samplerConfig = SamplerConfig(
                        topK = 10,
                        topP = 0.9,
                        temperature = 0.45
                    )
                )

                val mediaContents = mutableListOf<Content>()
                if (imageBase64.isNotEmpty()) {
                    val payload = imageBase64.substringAfter("base64,", imageBase64)
                    mediaContents.add(Content.ImageBytes(Base64.decode(payload, Base64.DEFAULT)))
                }
                if (audioBase64.isNotEmpty()) {
                    val payload = audioBase64.substringAfter("base64,", audioBase64)
                    mediaContents.add(Content.AudioBytes(Base64.decode(payload, Base64.DEFAULT)))
                }
                mediaContents.add(Content.Text(userMessage))

                val conversation = activeEngine.createConversation(config)
                // LiteRT-LM 0.21.0 returns the completed answer through Message.toString().
                // Image/audio bytes are consumed on-device and are never uploaded.
                val response = conversation.use {
                    if (imageBase64.isNotEmpty() || audioBase64.isNotEmpty()) {
                        it.sendMessage(Contents.of(mediaContents)).toString().trim()
                    } else {
                        it.sendMessage(userMessage).toString().trim()
                    }
                }
                if (response.isEmpty()) {
                    throw IllegalStateException("The on-device model returned an empty response.")
                }

                mainHandler.post { result.success(response) }
            } catch (error: Exception) {
                lastError = error.message ?: "On-device inference failed."
                mainHandler.post {
                    result.error("ON_DEVICE_AI_FAILED", lastError, null)
                }
            }
        }
    }

    private fun ensureEngine(): Engine {
        engine?.let { return it }

        val cachePath = appContext.cacheDir.absolutePath
        val gpuEngine = Engine(
            EngineConfig(
                modelPath = modelFile.absolutePath,
                backend = Backend.GPU(),
                visionBackend = Backend.GPU(),
                audioBackend = Backend.CPU(),
                maxNumImages = 1,
                cacheDir = cachePath
            )
        )
        try {
            gpuEngine.initialize()
            engine = gpuEngine
            activeBackend = "GPU (vision GPU, audio CPU)"
            lastError = null
            return gpuEngine
        } catch (gpuError: Exception) {
            // LiteRT-LM engines whose initialization failed must not be closed.
            // Fall back to the CPU backend and keep all future operations on this
            // same single-thread executor.
            val cpuEngine = Engine(
                EngineConfig(
                    modelPath = modelFile.absolutePath,
                    backend = Backend.CPU(),
                    visionBackend = Backend.CPU(),
                    audioBackend = Backend.CPU(),
                    maxNumImages = 1,
                    cacheDir = cachePath
                )
            )
            try {
                cpuEngine.initialize()
                engine = cpuEngine
                activeBackend = "CPU (text, vision and audio)"
                lastError = "GPU backend unavailable; using CPU."
                return cpuEngine
            } catch (cpuError: Exception) {
                lastError = "GPU initialization failed: ${gpuError.message}; " +
                    "CPU initialization failed: ${cpuError.message}"
                throw IllegalStateException(lastError, cpuError)
            }
        }
    }

    private fun unloadModel(result: MethodChannel.Result) {
        inferenceExecutor.execute {
            try {
                closeEngine()
                mainHandler.post { result.success(statusSnapshot()) }
            } catch (error: Exception) {
                mainHandler.post {
                    result.error("MODEL_UNLOAD_FAILED", error.message, null)
                }
            }
        }
    }

    private fun deleteModel(result: MethodChannel.Result) {
        inferenceExecutor.execute {
            try {
                closeEngine()
                if (modelFile.exists() && !modelFile.delete()) {
                    throw IllegalStateException("Could not delete the installed model.")
                }
                if (partialFile.exists()) partialFile.delete()
                mainHandler.post { result.success(statusSnapshot()) }
            } catch (error: Exception) {
                mainHandler.post {
                    result.error("MODEL_DELETE_FAILED", error.message, null)
                }
            }
        }
    }

    private fun closeEngine() {
        val current = engine
        engine = null
        activeBackend = "not loaded"
        current?.close()
    }

    fun shutdown() {
        inferenceExecutor.execute {
            try {
                closeEngine()
            } catch (_: Exception) {
            } finally {
                inferenceExecutor.shutdown()
            }
        }
        downloadExecutor.shutdown()
    }

    private fun emitProgress(
        state: String,
        downloadedBytes: Long,
        totalBytes: Long,
        error: String? = null
    ) {
        val progress = if (totalBytes > 0L) {
            (downloadedBytes.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0)
        } else {
            -1.0
        }
        val payload = mapOf(
            "state" to state,
            "downloadedBytes" to downloadedBytes,
            "totalBytes" to totalBytes,
            "progress" to progress,
            "error" to error
        )
        mainHandler.post { eventSink?.success(payload) }
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any) {
        mainHandler.post { result.success(value) }
    }
}
