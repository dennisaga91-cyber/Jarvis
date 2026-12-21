package com.privateagent.private_agent

import android.app.ActivityManager
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.os.SystemClock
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

        private const val MODEL_DIRECTORY = "models"
        private const val MODEL_PREFERENCES = "jarvis_on_device_ai"
        private const val SELECTED_MODEL_KEY = "selected_model_id"
        private const val DEFAULT_MODEL_ID = "gemma4_e4b"
        private const val COMPACT_MODEL_ID = "smollm2_360m"
        private const val GIB = 1024L * 1024L * 1024L
        private const val COMPACT_PROFILE_MAX_RAM_BYTES = 6L * GIB
        private const val BALANCED_PROFILE_MAX_RAM_BYTES = 9L * GIB
        private const val INFERENCE_TIMEOUT_MS = 120_000L
        private const val MAX_PENDING_INFERENCES = 4
        private const val MAX_LOCAL_OUTPUT_TOKENS = 512

        private data class ModelVariant(
            val id: String,
            val name: String,
            val fileName: String,
            val url: String,
            val sha256: String,
            val minimumBytes: Long,
            val requiredFreeBytes: Long,
            val downloadSizeLabel: String,
            val description: String,
            val licenseName: String,
            val licenseUrl: String,
            val modelCardUrl: String,
            val minimumRamBytes: Long,
            val supportsVision: Boolean,
            val supportsAudio: Boolean
        )

        // Both models are official LiteRT-LM exports. The selected E4B model is
        // the stronger default; E2B remains available as a smaller fallback.
        // Pinned Hugging Face revisions and SHA-256 checks protect model integrity.
        private val MODEL_VARIANTS = listOf(
            ModelVariant(
                id = "gemma4_e2b",
                name = "Gemma 4 E2B",
                fileName = "gemma-4-E2B-it.litertlm",
                url = "https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/ee5aff3/gemma-4-E2B-it.litertlm",
                sha256 = "3bbd6af6e175fec302cf1a0ebbbf13a0dd15a446215e20abec980042d9f27415",
                minimumBytes = 2_300_000_000L,
                requiredFreeBytes = 3_250_000_000L,
                downloadSizeLabel = "ca. 2,48 GB",
                description = "Ausgewogen · Text, Bild und Audio",
                licenseName = "Apache-2.0",
                licenseUrl = "https://www.apache.org/licenses/LICENSE-2.0",
                modelCardUrl = "https://gemma.ai/models/gemma-4/model-card/",
                minimumRamBytes = 6L * GIB,
                supportsVision = true,
                supportsAudio = true
            ),
            ModelVariant(
                id = "gemma4_e4b",
                name = "Gemma 4 E4B",
                fileName = "gemma-4-E4B-it.litertlm",
                url = "https://huggingface.co/litert-community/gemma-4-E4B-it-litert-lm/resolve/28299f3/gemma-4-E4B-it.litertlm",
                sha256 = "0b2a8980ce155fd97673d8e820b4d29d9c7d99b8fa6806f425d969b145bd52e0",
                minimumBytes = 3_500_000_000L,
                requiredFreeBytes = 4_500_000_000L,
                downloadSizeLabel = "ca. 3,66 GB",
                description = "Leistungsstärkstes lokales Profil · Text, Bild und Audio",
                licenseName = "Apache-2.0",
                licenseUrl = "https://www.apache.org/licenses/LICENSE-2.0",
                modelCardUrl = "https://gemma.ai/models/gemma-4/model-card/",
                minimumRamBytes = 9L * GIB,
                supportsVision = true,
                supportsAudio = true
            ),
            ModelVariant(
                id = "smollm2_360m",
                name = "SmolLM2 360M",
                fileName = "SmolLM2_360M_instruct.litertlm",
                url = "https://huggingface.co/litert-community/SmolLM2-360M-Instruct/resolve/507c99c/SmolLM2_360M_instruct.litertlm",
                sha256 = "8e2834da211b439751af968ed650febdde5a8cb8d88bc6c1a3059f049caa5c2e",
                minimumBytes = 350_000_000L,
                requiredFreeBytes = 700_000_000L,
                downloadSizeLabel = "ca. 374 MB",
                description = "RAM-sparsam · ideal für Geräte mit 4 GB RAM · nur Text",
                licenseName = "Apache-2.0",
                licenseUrl = "https://www.apache.org/licenses/LICENSE-2.0",
                modelCardUrl = "https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct",
                minimumRamBytes = 3L * GIB,
                supportsVision = false,
                supportsAudio = false
            )
        )
    }

    private class InferenceRequest(
        val id: String,
        val result: MethodChannel.Result,
        val queuedAtMs: Long = SystemClock.elapsedRealtime()
    ) {
        var completed = false
        var startedAtMs: Long? = null
        var timeout: Runnable? = null
    }

    private val appContext = context.applicationContext
    private val modelPreferences = appContext.getSharedPreferences(MODEL_PREFERENCES, Context.MODE_PRIVATE)
    private val totalRamBytes: Long = detectTotalRamBytes()
    private val recommendedDefaultModelId: String = when {
        // If Android cannot report physical RAM, choose the smallest model
        // profile rather than assuming a larger model will fit.
        totalRamBytes <= 0L -> COMPACT_MODEL_ID
        totalRamBytes < COMPACT_PROFILE_MAX_RAM_BYTES -> COMPACT_MODEL_ID
        totalRamBytes < BALANCED_PROFILE_MAX_RAM_BYTES -> "gemma4_e2b"
        else -> DEFAULT_MODEL_ID
    }
    @Volatile private var selectedModelId: String = run {
        val savedId = modelPreferences.getString(SELECTED_MODEL_KEY, null)
        val savedVariant = MODEL_VARIANTS.firstOrNull { it.id == savedId }
        if (savedVariant != null && (
            totalRamBytes <= 0L || totalRamBytes < savedVariant.minimumRamBytes
        )) {
            // Keep downloaded larger models on disk, but do not select them
            // automatically on a device with insufficient physical RAM.
            recommendedDefaultModelId
        } else {
            savedVariant?.id ?: recommendedDefaultModelId
        }
    }
    private val mainHandler = Handler(Looper.getMainLooper())
    private val inferenceExecutor = Executors.newSingleThreadExecutor()
    private val downloadExecutor = Executors.newSingleThreadExecutor()
    private val downloadRunning = AtomicBoolean(false)
    private val inferenceRequestsLock = Any()
    private val inferenceRequests = LinkedHashMap<String, InferenceRequest>()

    private val modelDirectory = File(appContext.filesDir, MODEL_DIRECTORY)

    init {
        if (modelPreferences.getString(SELECTED_MODEL_KEY, null) != selectedModelId) {
            modelPreferences.edit().putString(SELECTED_MODEL_KEY, selectedModelId).apply()
        }
    }

    private fun detectTotalRamBytes(): Long {
        return try {
            val manager = appContext.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val memoryInfo = ActivityManager.MemoryInfo()
            manager.getMemoryInfo(memoryInfo)
            memoryInfo.totalMem
        } catch (_: Exception) {
            0L
        }
    }

    private fun isCompatibleWithDevice(variant: ModelVariant): Boolean =
        totalRamBytes > 0L && totalRamBytes >= variant.minimumRamBytes

    private fun deviceProfileName(): String = when {
        totalRamBytes <= 0L -> "RAM unbekannt · kleinstes Profil angezeigt, Modellfreigabe gesperrt"
        totalRamBytes < COMPACT_PROFILE_MAX_RAM_BYTES -> "RAM-sparend · 4–6 GB"
        totalRamBytes < BALANCED_PROFILE_MAX_RAM_BYTES -> "Ausgewogen · 6–9 GB"
        else -> "Leistungsstark · 9 GB+"
    }

    private fun minimumRamLabel(bytes: Long): String =
        (bytes / GIB).toString() + " GiB RAM"

    @Volatile private var engine: Engine? = null
    @Volatile private var engineModelId: String? = null
    @Volatile private var activeBackend = "not loaded"
    @Volatile private var lastError: String? = null
    @Volatile private var verifiedModelFingerprint: String? = null
    @Volatile private var eventSink: EventChannel.EventSink? = null
    @Volatile private var modelState = "idle"
    @Volatile private var initializingModelId: String? = null
    @Volatile private var lastModelLoadDurationMs: Long? = null

    private val selectedVariant: ModelVariant
        get() = MODEL_VARIANTS.firstOrNull { it.id == selectedModelId }
            ?: MODEL_VARIANTS.first { it.id == DEFAULT_MODEL_ID }

    private fun modelFile(variant: ModelVariant): File =
        File(modelDirectory, variant.fileName)

    private fun partialModelFile(variant: ModelVariant): File =
        File(modelDirectory, "${variant.fileName}.part")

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
            "selectModel" -> selectModel(call, result)
            "downloadModel" -> startDownload(result)
            "generate" -> generate(call, result)
            "cancelGeneration" -> cancelGeneration(call, result)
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
        val variant = selectedVariant
        val currentModelFile = modelFile(variant)
        val options = MODEL_VARIANTS.map { item ->
            val file = modelFile(item)
            mapOf(
                "id" to item.id,
                "name" to item.name,
                "description" to item.description,
                "downloadSizeLabel" to item.downloadSizeLabel,
                "licenseName" to item.licenseName,
                "licenseUrl" to item.licenseUrl,
                "modelCardUrl" to item.modelCardUrl,
                "integrityVerified" to (
                    file.isFile &&
                        verifiedModelFingerprint == modelFingerprint(file)
                    ),
                "installed" to (file.isFile && file.length() >= item.minimumBytes),
                "sizeBytes" to if (file.isFile) file.length() else 0L,
                "requiredFreeBytes" to item.requiredFreeBytes,
                "minimumRamBytes" to item.minimumRamBytes,
                "minimumRamLabel" to minimumRamLabel(item.minimumRamBytes),
                "compatibleWithDevice" to isCompatibleWithDevice(item),
                "recommendedForDevice" to (item.id == recommendedDefaultModelId),
                "selected" to (item.id == variant.id),
                "supportsVision" to item.supportsVision,
                "supportsAudio" to item.supportsAudio
            )
        }
        return mapOf(
            "selectedModelId" to variant.id,
            "engine" to "LiteRT-LM",
            "recommendedModelId" to recommendedDefaultModelId,
            "deviceProfileName" to deviceProfileName(),
            "deviceRamBytes" to totalRamBytes,
            "deviceRamMb" to if (totalRamBytes > 0L) totalRamBytes / (1024L * 1024L) else 0L,
            "supportsVision" to variant.supportsVision,
            "supportsAudio" to variant.supportsAudio,
            "modelName" to variant.name,
            "modelFileName" to variant.fileName,
            "modelSelected" to true,
            "selectedModelInstalled" to (
                currentModelFile.isFile && currentModelFile.length() >= variant.minimumBytes
                ),
            "modelInstalled" to (currentModelFile.isFile && currentModelFile.length() >= variant.minimumBytes),
            "modelIntegrityVerified" to (
                currentModelFile.isFile &&
                    verifiedModelFingerprint == modelFingerprint(currentModelFile)
                ),
            "modelSizeBytes" to if (currentModelFile.isFile) currentModelFile.length() else 0L,
            "minimumModelBytes" to variant.minimumBytes,
            "downloadSizeLabel" to variant.downloadSizeLabel,
            "availableStorageBytes" to free,
            "requiredFreeBytes" to variant.requiredFreeBytes,
            "modelLoaded" to (engine != null && engineModelId == variant.id),
            "modelState" to modelState,
            "initializingModelId" to initializingModelId,
            "modelLoadDurationMs" to lastModelLoadDurationMs,
            "pendingInferenceCount" to synchronized(inferenceRequestsLock) {
                inferenceRequests.size
            },
            "backend" to activeBackend,
            "downloading" to downloadRunning.get(),
            "modelOptions" to options,
            "lastError" to lastError
        )
    }

    private fun selectModel(call: MethodCall, result: MethodChannel.Result) {
        val requestedId = call.argument<String>("modelId")?.trim().orEmpty()
        val variant = MODEL_VARIANTS.firstOrNull { it.id == requestedId }
        if (variant == null) {
            result.error("UNKNOWN_MODEL", "The requested local model is not supported.", null)
            return
        }
        if (downloadRunning.get()) {
            result.error("DOWNLOAD_BUSY", "Wait until the current model download has finished before switching models.", null)
            return
        }
        if (!isCompatibleWithDevice(variant)) {
            result.error(
                "INSUFFICIENT_RAM",
                "${variant.name} requires at least ${minimumRamLabel(variant.minimumRamBytes)}. " +
                    "This device profile recommends ${recommendedDefaultModelId}.",
                statusSnapshot()
            )
            return
        }
        inferenceExecutor.execute {
            try {
                closeEngine()
                selectedModelId = variant.id
                modelState = "idle"
                lastError = null
                modelPreferences.edit().putString(SELECTED_MODEL_KEY, variant.id).apply()
                mainHandler.post { result.success(statusSnapshot()) }
            } catch (error: Exception) {
                mainHandler.post {
                    result.error("MODEL_SELECTION_FAILED", error.message, null)
                }
            }
        }
    }

    private fun startDownload(result: MethodChannel.Result) {
        if (!downloadRunning.compareAndSet(false, true)) {
            result.error("DOWNLOAD_BUSY", "A model download is already running.", null)
            return
        }

        val variant = selectedVariant
        if (!isCompatibleWithDevice(variant)) {
            downloadRunning.set(false)
            result.error(
                "INSUFFICIENT_RAM",
                "${variant.name} is not recommended for this device. Choose ${recommendedDefaultModelId} instead.",
                statusSnapshot()
            )
            return
        }
        val targetModelFile = modelFile(variant)
        downloadExecutor.execute {
            try {
                modelDirectory.mkdirs()
                if (targetModelFile.isFile && targetModelFile.length() >= variant.minimumBytes) {
                    emitProgress("verifying", targetModelFile.length(), targetModelFile.length())
                    if (verifyModelIntegrity(variant, targetModelFile)) {
                        lastError = null
                        postSuccess(result, statusSnapshot())
                        return@execute
                    }
                    if (!targetModelFile.delete()) {
                        throw IllegalStateException("The installed model failed its integrity check and could not be removed.")
                    }
                }

                val freeBytes = StatFs(appContext.filesDir.absolutePath).availableBytes
                if (freeBytes < variant.requiredFreeBytes) {
                    throw IllegalStateException(
                        "Not enough free storage. ${variant.name} needs ${variant.downloadSizeLabel}; " +
                            "keep at least ${variant.requiredFreeBytes / 1_000_000_000.0} GB free before downloading."
                    )
                }

                emitProgress("starting", 0L, -1L)
                downloadModelFile(variant, targetModelFile, partialModelFile(variant))
                lastError = null
                emitProgress("complete", targetModelFile.length(), targetModelFile.length())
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

    private fun downloadModelFile(variant: ModelVariant, finalFile: File, partialFile: File) {
        var restartedFromZero = false
        while (true) {
            val offset = if (partialFile.isFile) partialFile.length() else 0L
            val connection = (URL(variant.url).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = true
                connectTimeout = 30_000
                readTimeout = 90_000
                setRequestProperty("User-Agent", "PrivateAgent-Android")
                if (offset > 0L) setRequestProperty("Range", "bytes=$offset-")
            }

            try {
                val responseCode = connection.responseCode
                val contentRange = connection.getHeaderField("Content-Range")
                val rangeStart = contentRange
                    ?.let { Regex("^bytes (\\d+)-(\\d+)/(\\d+|\\*)$").matchEntire(it) }
                    ?.groupValues?.getOrNull(1)
                    ?.toLongOrNull()

                // A stale/complete partial can make a server answer 416. A
                // malformed or mismatched 206 range is equally unsafe to append.
                val invalidResume = offset > 0L && (
                    responseCode == 416 ||
                        (responseCode == HttpURLConnection.HTTP_PARTIAL && rangeStart != offset)
                    )
                if (invalidResume) {
                    if (restartedFromZero) {
                        throw IllegalStateException(
                            "The model server returned an invalid range twice; download was stopped safely."
                        )
                    }
                    if (partialFile.exists() && !partialFile.delete()) {
                        throw IllegalStateException("Could not reset the incomplete model download.")
                    }
                    restartedFromZero = true
                    continue
                }

                val append = offset > 0L && responseCode == HttpURLConnection.HTTP_PARTIAL
                if (responseCode != HttpURLConnection.HTTP_OK && !append) {
                    throw IllegalStateException("Model server returned HTTP $responseCode.")
                }

                val effectiveOffset = if (append) offset else 0L
                if (!append && partialFile.exists() && !partialFile.delete()) {
                    throw IllegalStateException("Could not reset the incomplete model download.")
                }

                val responseLength = connection.contentLengthLong
                val totalBytes = if (contentRange != null) {
                    Regex("/(\\d+)$").find(contentRange)?.groupValues?.getOrNull(1)?.toLongOrNull()
                        ?: (if (responseLength > 0L) effectiveOffset + responseLength else -1L)
                } else if (responseLength > 0L) {
                    effectiveOffset + responseLength
                } else {
                    -1L
                }

                connection.inputStream.use { input ->
                    FileOutputStream(partialFile, append).use { output ->
                        val buffer = ByteArray(1024 * 1024)
                        var downloaded = effectiveOffset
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
                if (completedBytes < variant.minimumBytes) {
                    throw IllegalStateException(
                        "The model download is incomplete ($completedBytes bytes). " +
                            "Retry the download; the partial file will be resumed when supported."
                    )
                }

                val actualHash = sha256(partialFile)
                if (!actualHash.equals(variant.sha256, ignoreCase = true)) {
                    partialFile.delete()
                    throw IllegalStateException(
                        "Model integrity check failed (SHA-256 mismatch). The incomplete file was removed."
                    )
                }

                if (finalFile.exists() && !finalFile.delete()) {
                    throw IllegalStateException("Could not replace the previous model file.")
                }
                if (!partialFile.renameTo(finalFile)) {
                    throw IllegalStateException("Could not finalize the verified model file.")
                }
                rememberVerifiedModel(finalFile)
                return
            } finally {
                connection.disconnect()
            }
        }
    }


    /**
     * Avoids hashing a multi-gigabyte model before every prompt. A file is
     * verified once per process for its exact path, byte length and mtime.
     * Downloads are verified before being renamed into place.
     */
    private fun modelFingerprint(file: File): String =
        "${file.absolutePath}:${file.length()}:${file.lastModified()}"

    private fun rememberVerifiedModel(file: File) {
        verifiedModelFingerprint = modelFingerprint(file)
    }

    private fun verifyModelIntegrity(variant: ModelVariant, file: File): Boolean {
        if (!file.isFile || file.length() < variant.minimumBytes) return false
        val fingerprint = modelFingerprint(file)
        if (verifiedModelFingerprint == fingerprint) return true
        val valid = sha256(file).equals(variant.sha256, ignoreCase = true)
        if (valid) {
            verifiedModelFingerprint = fingerprint
        } else {
            verifiedModelFingerprint = null
        }
        return valid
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
        val requestId = arguments?.get("requestId")?.toString()?.trim().orEmpty()
        if (requestId.isEmpty()) {
            result.error("INVALID_REQUEST_ID", "A local inference request ID is required.", null)
            return
        }
        val userMessage = arguments?.get("message")?.toString()?.trim().orEmpty()
        val systemPrompt = arguments?.get("systemPrompt")?.toString().orEmpty()
        val rawHistory = arguments?.get("history") as? List<*> ?: emptyList<Any>()
        val imageBase64 = arguments?.get("imageBase64")?.toString()?.trim().orEmpty()
        val audioBase64 = arguments?.get("audioBase64")?.toString()?.trim().orEmpty()
        if (userMessage.isEmpty() && imageBase64.isEmpty() && audioBase64.isEmpty()) {
            result.error("EMPTY_PROMPT", "The message and attached media are empty.", null)
            return
        }

        val request = InferenceRequest(requestId, result)
        synchronized(inferenceRequestsLock) {
            if (inferenceRequests.containsKey(requestId)) {
                result.error("DUPLICATE_REQUEST", "This inference request is already queued or running.", null)
                return
            }
            if (inferenceRequests.size >= MAX_PENDING_INFERENCES) {
                result.error("INFERENCE_QUEUE_FULL", "The local inference queue is full. Wait for a request to finish and retry.", null)
                return
            }
            request.timeout = Runnable {
                completeInferenceRequest(
                    request,
                    "INFERENCE_TIMEOUT",
                    "Local inference exceeded the 120 second request limit."
                )
            }
            inferenceRequests[requestId] = request
            mainHandler.postDelayed(request.timeout!!, INFERENCE_TIMEOUT_MS)
        }

        inferenceExecutor.execute {
            val now = SystemClock.elapsedRealtime()
            val shouldRun = synchronized(inferenceRequestsLock) {
                if (request.completed) {
                    false
                } else {
                    request.startedAtMs = now
                    true
                }
            }
            if (!shouldRun) {
                finishInferenceRequest(request)
                emitInferenceTelemetry(request, "stale", "INFERENCE_EXPIRED")
                return@execute
            }
            emitInferenceTelemetry(request, "started")
            try {
                val variant = selectedVariant
                val currentModelFile = modelFile(variant)
                if (!currentModelFile.isFile || currentModelFile.length() < variant.minimumBytes) {
                    modelState = "unavailable"
                    throw IllegalStateException(
                        "The local ${variant.name} model is not installed yet. Open Settings → AI Intelligence Engine " +
                            "and download the selected on-device model first."
                    )
                }
                if (!verifyModelIntegrity(variant, currentModelFile)) {
                    closeEngine()
                    currentModelFile.delete()
                    throw IllegalStateException(
                        "The installed ${variant.name} model failed its SHA-256 integrity check and was removed. Download it again from Settings."
                    )
                }

                if (imageBase64.isNotEmpty() && !variant.supportsVision) {
                    throw IllegalStateException(
                        "${variant.name} is the RAM-saving text-only model. " +
                            "Select Gemma 4 E2B/E4B for local image analysis or use a cloud vision provider."
                    )
                }
                if (audioBase64.isNotEmpty() && !variant.supportsAudio) {
                    throw IllegalStateException(
                        "${variant.name} is the RAM-saving text-only model. " +
                            "Select Gemma 4 E2B/E4B for local audio input."
                    )
                }

                val activeEngine = ensureEngine(variant, currentModelFile)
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
                }.takeLast(if (variant.id == COMPACT_MODEL_ID) 4 else 12)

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
                    ),
                    maxOutputToken = if (variant.id == COMPACT_MODEL_ID) {
                        384
                    } else {
                        MAX_LOCAL_OUTPUT_TOKENS
                    }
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

                completeInferenceRequest(request, response = response)
            } catch (error: Exception) {
                lastError = error.message ?: "On-device inference failed."
                completeInferenceRequest(
                    request,
                    "ON_DEVICE_AI_FAILED",
                    lastError ?: "On-device inference failed."
                )
            } finally {
                finishInferenceRequest(request)
            }
        }
    }

    private fun cancelGeneration(call: MethodCall, result: MethodChannel.Result) {
        val requestId = call.argument<String>("requestId")?.trim().orEmpty()
        val request = synchronized(inferenceRequestsLock) {
            inferenceRequests[requestId]
        }
        if (request == null) {
            result.success(false)
            return
        }
        val wasCancelled = completeInferenceRequest(
            request,
            "INFERENCE_CANCELLED",
            "The local inference request was cancelled. Native inference may continue until LiteRT-LM returns."
        )
        result.success(wasCancelled)
    }

    private fun completeInferenceRequest(
        request: InferenceRequest,
        errorCode: String? = null,
        errorMessage: String? = null,
        response: String? = null
    ): Boolean {
        val completed = synchronized(inferenceRequestsLock) {
            if (request.completed) {
                false
            } else {
                request.completed = true
                request.timeout?.let(mainHandler::removeCallbacks)
                true
            }
        }
        if (!completed) return false

        val state = when (errorCode) {
            "INFERENCE_TIMEOUT" -> "timeout"
            "INFERENCE_CANCELLED" -> "cancelled"
            null -> "completed"
            else -> "failed"
        }
        emitInferenceTelemetry(request, state, errorCode)
        mainHandler.post {
            if (errorCode == null) {
                request.result.success(response)
            } else {
                request.result.error(errorCode, errorMessage, null)
            }
        }
        return true
    }

    private fun finishInferenceRequest(request: InferenceRequest) {
        synchronized(inferenceRequestsLock) {
            if (inferenceRequests[request.id] === request) {
                inferenceRequests.remove(request.id)
            }
        }
    }

    private fun emitInferenceTelemetry(
        request: InferenceRequest,
        state: String,
        errorCode: String? = null
    ) {
        val now = SystemClock.elapsedRealtime()
        val startedAt = request.startedAtMs
        val payload = mapOf(
            "type" to "inference",
            "requestId" to request.id,
            "state" to state,
            "queueDurationMs" to ((startedAt ?: now) - request.queuedAtMs),
            "executionDurationMs" to (if (startedAt == null) 0L else now - startedAt),
            "errorCode" to errorCode
        )
        mainHandler.post { eventSink?.success(payload) }
    }

    private fun ensureEngine(variant: ModelVariant, modelFile: File): Engine {
        engine?.let {
            if (engineModelId == variant.id) return it
            closeEngine()
        }

        val loadStartedAt = SystemClock.elapsedRealtime()
        modelState = "preparing"
        initializingModelId = variant.id
        val cachePath = appContext.cacheDir.absolutePath

        // The compact 360M profile intentionally uses CPU with two threads and
        // does not initialize GPU/vision/audio delegates on 4GB-class tablets.
        if (!variant.supportsVision && !variant.supportsAudio) {
            val compactEngine = Engine(
                EngineConfig(
                    modelPath = modelFile.absolutePath,
                    backend = Backend.CPU(threadCount = 2),
                    maxNumTokens = 2048,
                    cacheDir = cachePath
                )
            )
            try {
                compactEngine.initialize()
                engine = compactEngine
                engineModelId = variant.id
                modelState = "loaded"
                initializingModelId = null
                lastModelLoadDurationMs = SystemClock.elapsedRealtime() - loadStartedAt
                activeBackend = "CPU (2 Threads · RAM-sparend, Text)"
                lastError = null
                return compactEngine
            } catch (error: Exception) {
                modelState = "faulted"
                initializingModelId = null
                lastModelLoadDurationMs = SystemClock.elapsedRealtime() - loadStartedAt
                lastError = "Compact CPU model initialization failed: ${error.message}"
                throw IllegalStateException(lastError, error)
            }
        }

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
            engineModelId = variant.id
            modelState = "loaded"
            initializingModelId = null
            lastModelLoadDurationMs = SystemClock.elapsedRealtime() - loadStartedAt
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
                engineModelId = variant.id
                modelState = "loaded"
                initializingModelId = null
                lastModelLoadDurationMs = SystemClock.elapsedRealtime() - loadStartedAt
                activeBackend = "CPU (text, vision and audio)"
                lastError = "GPU backend unavailable; using CPU."
                return cpuEngine
            } catch (cpuError: Exception) {
                modelState = "faulted"
                initializingModelId = null
                lastModelLoadDurationMs = SystemClock.elapsedRealtime() - loadStartedAt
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
                val variant = selectedVariant
                closeEngine()
                val target = modelFile(variant)
                val partial = partialModelFile(variant)
                if (target.exists() && !target.delete()) {
                    throw IllegalStateException("Could not delete the installed model.")
                }
                if (partial.exists()) partial.delete()
                verifiedModelFingerprint = null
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
        engineModelId = null
        initializingModelId = null
        modelState = "idle"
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
