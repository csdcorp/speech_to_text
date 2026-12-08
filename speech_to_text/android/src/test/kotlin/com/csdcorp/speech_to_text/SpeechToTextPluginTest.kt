package com.csdcorp.speech_to_text

import android.content.Intent
import android.os.Looper
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.nio.ByteBuffer
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.annotation.LooperMode
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowSpeechRecognizer
import org.robolectric.util.ReflectionHelpers

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [30], shadows = [SpeechToTextPluginTest.BindingSpeechRecognizer::class])
@LooperMode(LooperMode.Mode.PAUSED)
class SpeechToTextPluginTest {
    private lateinit var plugin: SpeechToTextPlugin
    private lateinit var recognizer: BindingSpeechRecognizer
    private lateinit var messenger: RecordingMessenger

    @Before
    fun setUp() {
        BindingSpeechRecognizer.rejectNewBindings = true
        val context = RuntimeEnvironment.getApplication()
        val speechRecognizer = SpeechRecognizer.createSpeechRecognizer(context)
        recognizer = Shadow.extract(speechRecognizer)
        messenger = RecordingMessenger()
        plugin = SpeechToTextPlugin()
        ReflectionHelpers.setField(plugin, "pluginContext", context)
        ReflectionHelpers.setField(plugin, "initializedSuccessfully", true)
        ReflectionHelpers.setField(plugin, "speechRecognizer", speechRecognizer)
        ReflectionHelpers.setField(plugin, "channel", MethodChannel(messenger, pluginChannelName))
    }

    @Test
    fun rejectedServiceBindingReportsClientErrorAndAllowsAnotherListen() {
        val result = listen()
        // Binding and the method reply are posted outside onMethodCall's catch.
        assertTrue(result.replies.isEmpty())
        assertEquals(0, recognizer.startAttempts)
        assertEquals(listOf("listening"), statuses())

        // The SecurityException must not escape the main-looper callback.
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(1, recognizer.startAttempts)
        assertEquals(1, recognizer.destroyAttempts)
        assertNull(ReflectionHelpers.getField<SpeechRecognizer?>(plugin, "speechRecognizer"))
        assertEquals(listOf("listening", "notListening", "doneNoResult"), statuses())
        val errors = messenger.calls.filter { it.method == "notifyError" }
        assertEquals(1, errors.size)
        val error = JSONObject(errors.single().arguments as String)
        assertEquals("error_client", error.getString("errorMsg"))
        assertTrue(error.getBoolean("permanent"))
        assertEquals("The method reply must not be sent twice", listOf(true), result.replies)

        BindingSpeechRecognizer.rejectNewBindings = false
        val retry = listen()
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf(true), retry.replies)
        val replacement = ReflectionHelpers.getField<SpeechRecognizer>(plugin, "speechRecognizer")
        val replacementShadow = Shadow.extract<BindingSpeechRecognizer>(replacement)
        assertNotSame(recognizer, replacementShadow)
        assertEquals(1, replacementShadow.startAttempts)
        assertEquals("listening", statuses().last())
        assertEquals(1, messenger.calls.count { it.method == "notifyError" })
    }

    @Test
    fun cleanupFailureStillReportsTheRejectedBindingAndStopsListening() {
        recognizer.destroyFailure = IllegalArgumentException("Service not registered")
        val result = listen()
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(listOf(true), result.replies)
        assertEquals(listOf("listening", "notListening", "doneNoResult"), statuses())
        assertEquals(1, messenger.calls.count { it.method == "notifyError" })
        assertNull(ReflectionHelpers.getField<SpeechRecognizer?>(plugin, "speechRecognizer"))
    }

    @Test
    fun successfulBindingKeepsListeningWithoutReportingAnError() {
        recognizer.rejectBinding = false
        val result = listen()
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(listOf(true), result.replies)
        assertEquals(1, recognizer.startAttempts)
        assertEquals(listOf("listening"), statuses())
        assertFalse(messenger.calls.any { it.method == "notifyError" })
    }

    private fun listen(): RecordingResult = RecordingResult().also {
        plugin.onMethodCall(MethodCall("listen", mapOf("listenMode" to 1)), it)
    }

    private fun statuses() = messenger.calls
        .filter { it.method == "notifyStatus" }
        .map { it.arguments }

    @Implements(SpeechRecognizer::class)
    class BindingSpeechRecognizer : ShadowSpeechRecognizer() {
        companion object {
            var rejectNewBindings = true
        }

        var rejectBinding = rejectNewBindings
        var startAttempts = 0
        var destroyAttempts = 0
        var destroyFailure: RuntimeException? = null

        @Implementation
        override fun startListening(intent: Intent) {
            startAttempts++
            if (rejectBinding) {
                throw SecurityException("Not allowed to bind to service")
            }
        }

        @Implementation
        override fun destroy() {
            destroyAttempts++
            destroyFailure?.let { throw it }
        }
    }

    private class RecordingResult : MethodChannel.Result {
        val replies = mutableListOf<Any?>()
        override fun success(result: Any?) { replies.add(result) }
        override fun error(code: String, message: String?, details: Any?) {
            fail("Unexpected method error: $code $message")
        }
        override fun notImplemented() { fail("Unexpected unimplemented method") }
    }

    private class RecordingMessenger : BinaryMessenger {
        val calls = mutableListOf<MethodCall>()
        override fun send(channel: String, message: ByteBuffer?) {
            val readable = message!!.duplicate()
            readable.flip()
            calls.add(StandardMethodCodec.INSTANCE.decodeMethodCall(readable))
        }
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
            send(channel, message)
            callback?.reply(null)
        }
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }
}
