package com.privateagent.private_agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class OnDeviceInferenceGuardTest {
    private fun loadedEngine() = LoadedEngineState(
        present = true,
        modelState = "loaded",
        modelId = "gemma4_e4b",
        supportsVision = true,
        supportsAudio = true
    )

    @Test
    fun inferenceOomDiscardsLoadedEngineAndNextAttemptRechecksRam() {
        val loaded = loadedEngine()
        val oom = OutOfMemoryError("during sendMessage")
        assertTrue(OnDeviceInferenceGuard.isRecoverable(oom))
        assertTrue(OnDeviceInferenceGuard.shouldDiscardLoadedEngine(oom, enginePresent = true))

        val faulted = loaded.afterRecoverableFailure(oom)
        assertFalse(faulted.present)
        assertEquals("faulted", faulted.modelState)
        assertNull(faulted.modelId)
        assertFalse(faulted.supportsVision)
        assertFalse(faulted.supportsAudio)
        assertFalse(faulted.canServe("gemma4_e4b", needsVision = false, needsAudio = false))

        assertEquals(
            NextInferenceStep.RejectInsufficientRam,
            planNextInference(
                faulted,
                requestedModelId = "gemma4_e4b",
                needsVision = false,
                needsAudio = false,
                ramSufficient = false
            )
        )
        assertEquals(
            NextInferenceStep.AllocateAfterRamCheck,
            planNextInference(
                faulted,
                requestedModelId = "gemma4_e4b",
                needsVision = false,
                needsAudio = false,
                ramSufficient = true
            )
        )
        assertEquals(
            NextInferenceStep.ReuseLoadedEngine,
            planNextInference(
                loaded,
                requestedModelId = "gemma4_e4b",
                needsVision = false,
                needsAudio = false,
                ramSufficient = false
            )
        )
    }

    @Test
    fun protectedCloseSwallowsOomAndPropagatesFatalErrors() {
        var closed = false
        runProtectedEngineClose {
            closed = true
            throw OutOfMemoryError("close after inference")
        }
        assertTrue(closed)

        val fatal = AssertionError("close")
        try {
            runProtectedEngineClose { throw fatal }
            throw AssertionError("fatal close error was swallowed")
        } catch (error: Throwable) {
            assertSame(fatal, error)
        }
    }

    @Test
    fun linkageErrorsAndExceptionsStayRecoverableWithoutReusingAnOomEngine() {
        val loaded = loadedEngine()
        assertTrue(OnDeviceInferenceGuard.isRecoverable(UnsatisfiedLinkError("lib")))
        assertTrue(OnDeviceInferenceGuard.isRecoverable(NoClassDefFoundError("Missing")))
        assertTrue(OnDeviceInferenceGuard.isRecoverable(IllegalStateException("not installed")))
        assertEquals(loaded, loaded.afterRecoverableFailure(UnsatisfiedLinkError("lib")))
        assertEquals(loaded, loaded.afterRecoverableFailure(IllegalStateException("not installed")))
    }

    @Test
    @Suppress("DEPRECATION")
    fun fatalJvmErrorsPropagateAndLeaveTheLoadedEngineUntouched() {
        val loaded = loadedEngine()
        val fatalErrors = listOf(
            AssertionError("assert"),
            ThreadDeath(),
            StackOverflowError("stack"),
            InternalError("vm")
        )
        for (fatal in fatalErrors) {
            assertFalse(OnDeviceInferenceGuard.isRecoverable(fatal))
            var state = loaded
            try {
                state = state.afterRecoverableFailure(fatal)
                throw AssertionError("expected ${fatal.javaClass.simpleName} to propagate")
            } catch (error: Throwable) {
                assertSame(fatal, error)
            }
            assertTrue(state.present)
            assertEquals("loaded", state.modelState)
            assertEquals("gemma4_e4b", state.modelId)
        }
    }
}
