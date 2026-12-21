package com.privateagent.private_agent

/**
 * Pure decisions for a loaded on-device engine.
 *
 * [OnDeviceAiManager] applies these results. The rules stay free of Android
 * and LiteRT types so a JVM unit test can prove an inference OOM cannot reuse
 * the failed engine.
 */
internal data class LoadedEngineState(
    val present: Boolean,
    val modelState: String,
    val modelId: String?,
    val supportsVision: Boolean,
    val supportsAudio: Boolean
) {
    fun canServe(
        requestedModelId: String,
        needsVision: Boolean,
        needsAudio: Boolean
    ): Boolean = OnDeviceInferenceGuard.canReuseLoadedEngine(
        enginePresent = present,
        modelState = modelState,
        sameModel = modelId == requestedModelId,
        visionReady = !needsVision || supportsVision,
        audioReady = !needsAudio || supportsAudio
    )

    fun afterRecoverableFailure(error: Throwable): LoadedEngineState {
        if (!OnDeviceInferenceGuard.isRecoverable(error)) throw error
        if (!OnDeviceInferenceGuard.shouldDiscardLoadedEngine(error, present)) {
            return this
        }
        return copy(
            present = false,
            modelState = "faulted",
            modelId = null,
            supportsVision = false,
            supportsAudio = false
        )
    }
}

internal enum class NextInferenceStep {
    ReuseLoadedEngine,
    RejectInsufficientRam,
    AllocateAfterRamCheck
}

internal object OnDeviceInferenceGuard {
    /**
     * Errors the on-device runtime converts into a Flutter error.
     * [OutOfMemoryError] is included on purpose. Other [VirtualMachineError]s,
     * [ThreadDeath] and [AssertionError] stay fatal.
     */
    fun isRecoverable(error: Throwable): Boolean {
        if (error is OutOfMemoryError) return true
        if (error is LinkageError) return true
        if (error is Exception) return true
        return false
    }

    fun shouldDiscardLoadedEngine(error: Throwable, enginePresent: Boolean): Boolean =
        enginePresent && error is OutOfMemoryError

    fun canReuseLoadedEngine(
        enginePresent: Boolean,
        modelState: String,
        sameModel: Boolean,
        visionReady: Boolean,
        audioReady: Boolean
    ): Boolean = enginePresent &&
        modelState == "loaded" &&
        sameModel &&
        visionReady &&
        audioReady
}

internal fun planNextInference(
    state: LoadedEngineState,
    requestedModelId: String,
    needsVision: Boolean,
    needsAudio: Boolean,
    ramSufficient: Boolean
): NextInferenceStep {
    if (state.canServe(requestedModelId, needsVision, needsAudio)) {
        return NextInferenceStep.ReuseLoadedEngine
    }
    if (!ramSufficient) return NextInferenceStep.RejectInsufficientRam
    return NextInferenceStep.AllocateAfterRamCheck
}

/** Close a discarded engine without hiding a fatal JVM error. */
internal inline fun runProtectedEngineClose(close: () -> Unit) {
    try {
        close()
    } catch (error: Throwable) {
        if (!OnDeviceInferenceGuard.isRecoverable(error)) throw error
    }
}
