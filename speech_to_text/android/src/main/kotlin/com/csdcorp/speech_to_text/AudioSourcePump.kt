package com.csdcorp.speech_to_text

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

/** Bounded live PCM pipe. No audio is persisted. Fails closed if not consumed. */
internal class AudioSourcePump private constructor(
    private val record: AudioRecord,
    val readFd: ParcelFileDescriptor,
    private val writeFd: ParcelFileDescriptor,
) {
    private val running = AtomicBoolean(false)
    private val closed = AtomicBoolean(false)
    private val recordReleased = AtomicBoolean(false)

    companion object {
        const val SAMPLE_RATE = 16000
        @SuppressLint("MissingPermission")
        fun create(): AudioSourcePump {
            val min = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            require(min > 0)
            val record = AudioRecord.Builder()
                .setAudioSource(MediaRecorder.AudioSource.VOICE_RECOGNITION)
                .setAudioFormat(AudioFormat.Builder().setSampleRate(SAMPLE_RATE)
                    .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
                .setBufferSizeInBytes(maxOf(min * 2, 6400)).build()
            if (record.state != AudioRecord.STATE_INITIALIZED) {
                record.release(); error("AudioRecord unavailable")
            }
            var pipe: Array<ParcelFileDescriptor>? = null
            try {
                pipe = ParcelFileDescriptor.createPipe()
                val flags = Os.fcntlInt(pipe[1].fileDescriptor, OsConstants.F_GETFL, 0)
                Os.fcntlInt(pipe[1].fileDescriptor, OsConstants.F_SETFL, flags or OsConstants.O_NONBLOCK)
                return AudioSourcePump(record, pipe[0], pipe[1])
            } catch (e: Exception) {
                pipe?.forEach { try { it.close() } catch (_: Exception) {} }
                record.release(); throw e
            }
        }
    }

    @Synchronized
    fun start(onDrained: () -> Unit, onFailure: () -> Unit) {
        if (closed.get() || !running.compareAndSet(false, true)) return
        thread(name = "SpeechToTextAudioSource", isDaemon = true) {
            var delivered = 0L
            var confirmed = false
            try {
                // Serialize opening with close(), including cancellation before the worker starts.
                synchronized(this@AudioSourcePump) {
                    if (!running.get() || recordReleased.get()) return@thread
                    record.startRecording()
                }
                val bytes = ByteArray(3200)
                while (running.get()) {
                    val count = record.read(bytes, 0, bytes.size)
                    if (count <= 0) { if (running.get()) error("Audio capture failed"); break }
                    var offset = 0
                    var progressAt = SystemClock.elapsedRealtime()
                    while (running.get() && offset < count) {
                        try {
                            val written = Os.write(writeFd.fileDescriptor, bytes, offset, count - offset)
                            if (written > 0) {
                                offset += written; delivered += written
                                progressAt = SystemClock.elapsedRealtime()
                            }
                        } catch (e: ErrnoException) {
                            if (e.errno != OsConstants.EAGAIN && e.errno != OsConstants.EINTR) throw e
                        }
                        if (offset < count) {
                            if (SystemClock.elapsedRealtime() - progressAt > 2500) error("Audio source not consumed")
                            Thread.sleep(10)
                        }
                    }
                    // More than the pipe capacity was delivered: a reader is draining it.
                    // This is not proof the service recognizes it; speech tests establish that.
                    if (!confirmed && delivered >= 256000) { confirmed = true; onDrained() }
                }
            } catch (_: Exception) {
                if (running.get()) onFailure()
            } finally {
                synchronized(this@AudioSourcePump) {
                    running.set(false)
                    releaseRecord()
                    closeDescriptors()
                }
            }
        }
    }

    @Synchronized
    fun close() {
        val wasRunning = running.getAndSet(false)
        if (wasRunning) {
            // stop() unblocks the worker's read; the worker owns the release.
            if (!recordReleased.get()) {
                try { record.stop() } catch (_: Exception) {}
            }
        } else {
            releaseRecord()
        }
        closeDescriptors()
    }

    private fun releaseRecord() {
        if (!recordReleased.compareAndSet(false, true)) return
        try { record.stop() } catch (_: Exception) {}
        record.release()
    }

    private fun closeDescriptors() {
        if (!closed.compareAndSet(false, true)) return
        try { writeFd.close() } catch (_: Exception) {}
        try { readFd.close() } catch (_: Exception) {}
    }
}
