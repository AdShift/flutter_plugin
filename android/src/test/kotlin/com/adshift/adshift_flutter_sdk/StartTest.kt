package com.adshift.adshift_flutter_sdk

import com.adshift.sdk.core.AdShiftLib
import com.adshift.sdk.core.AdShiftRequestListener
import com.adshift.sdk.core.AdShiftStartCallback
import com.adshift.sdk.core.AdShiftStartResult
import com.adshift.sdk.core.ApiKeyStatus
import io.mockk.every
import io.mockk.verify
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StartTest : BridgeTest() {

    private val host by lazy { Host().also { it.initialize() } }

    @Test
    fun `reports a start before initialize as not initialized`() {
        val start = dartCalls { Host().plugin.start() }

        assertFalse("success", start.value.success)
        assertEquals(ErrorCodeMessage.NOT_INITIALIZED, start.value.error?.code)
        assertEquals(0, sdk.count("start"))
    }

    @Test
    fun `answers as soon as the sdk has started, with the key not checked yet`() {
        val start = dartCalls { host.plugin.start() }

        assertTrue("success", start.value.success)
        assertEquals(KeyStatusMessage.PENDING, start.value.keyStatus)
        assertNull("error", start.value.error)
    }

    @Test
    fun `reports what the sdk knows about the key when it starts`() {
        sdk.startResult = AdShiftStartResult(true, ApiKeyStatus.VALID)
        val accepted = dartCalls { host.plugin.start() }
        sdk.startResult = AdShiftStartResult(true, ApiKeyStatus.INVALID)
        val rejected = dartCalls { host.plugin.start() }

        assertEquals(KeyStatusMessage.VALID, accepted.value.keyStatus)
        // The SDK has started; that the server takes no data is told through the verdict.
        assertTrue("success", rejected.value.success)
        assertEquals(KeyStatusMessage.INVALID, rejected.value.keyStatus)
        assertNull("error", rejected.value.error)
    }

    @Test
    fun `reports a device that opted out instead of a successful start`() {
        sdk.startResult = AdShiftStartResult(false, ApiKeyStatus.PENDING, SdkErrorCode.OPTED_OUT, "Device opted out of tracking")

        val start = dartCalls { host.plugin.start() }

        assertFalse("success", start.value.success)
        assertNull("key status", start.value.keyStatus)
        assertEquals(ErrorCodeMessage.OPTED_OUT, start.value.error?.code)
        assertEquals("Device opted out of tracking", start.value.error?.message)
        assertEquals("12", start.value.error?.nativeCode)
    }

    @Test
    fun `reports a start the sdk refused for another reason with the code it gave`() {
        sdk.startResult = AdShiftStartResult(false, ApiKeyStatus.PENDING, 99, "Something else")
        val coded = dartCalls { host.plugin.start() }
        sdk.startResult = AdShiftStartResult(false, ApiKeyStatus.PENDING)
        val bare = dartCalls { host.plugin.start() }

        assertEquals(ErrorCodeMessage.UNKNOWN, coded.value.error?.code)
        assertEquals("99", coded.value.error?.nativeCode)
        assertFalse("success", bare.value.success)
        assertEquals(ErrorCodeMessage.UNKNOWN, bare.value.error?.code)
        assertNull("native code", bare.value.error?.nativeCode)
    }

    @Test
    fun `starts without making the sdk ask the server about the key`() {
        // The start that takes a listener and isStarted() both ask at once, also without a screen.
        dartCalls { host.plugin.start() }

        verify(exactly = 0) { AdShiftLib.start(any<AdShiftRequestListener>()) }
        verify(exactly = 0) { AdShiftLib.isStarted() }
    }

    @Test
    fun `sets no time limit of its own on the sdk's answer`() {
        sdk.startResult = null

        val start = dartCalls { host.plugin.start() }
        wait(Duration.ofSeconds(60))

        assertEquals("answers", 0, start.count)
    }

    @Test
    fun `reports what the sdk throws at start`() {
        every { AdShiftLib.start(any<AdShiftStartCallback>()) } throws IllegalStateException("broken")

        val start = dartCalls { host.plugin.start() }

        assertFalse("success", start.value.success)
        assertEquals(ErrorCodeMessage.UNKNOWN, start.value.error?.code)
        assertEquals("broken", start.value.error?.message)
    }

    @Test
    fun `stops after a start called first`() {
        host.dart.call("start")
        host.dart.call("stop")
        idle()

        assertEquals(listOf("start", "stop"), startsAndStops())
    }

    @Test
    fun `starts after a stop called first`() {
        host.dart.call("stop")
        host.dart.call("start")
        idle()

        assertEquals(listOf("stop", "start"), startsAndStops())
    }

    @Test
    fun `runs a setting after an event tracked before it`() {
        // The event must carry the user id and the consent it was tracked under, not the later ones.
        host.dart.call("trackEvent", "logout", emptyMap<String, Any?>())
        host.dart.call("setCustomerUserId", "guest")
        host.dart.call("trackEvent", "browse", emptyMap<String, Any?>())
        host.dart.call("setConsentData", ConsentMessage(isUserSubjectToGdpr = false))
        idle()

        assertEquals(
            listOf("trackEvent", "setCustomerUserId", "trackEvent", "setConsentData"),
            sdk.calls.filter { it == "trackEvent" || it.startsWith("set") }.takeLast(4),
        )
    }

    @Test
    fun `runs the calls that answer and those that do not in the order dart made them`() {
        host.dart.call("trackEvent", "browse", emptyMap<String, Any?>())
        host.dart.call("addPushNotificationDeepLinkPath", listOf("data", "link"))
        host.dart.call("handlePushNotification", mapOf("data" to mapOf("link" to LINK)))
        host.dart.call("setConsentData", ConsentMessage(isUserSubjectToGdpr = false))
        host.dart.call("refreshConsent")
        host.dart.call("stop")
        assertEquals("calls run before their turn", 0, sdk.count("trackEvent"))
        idle()

        assertEquals(
            listOf(
                "trackEvent",
                "addPushNotificationDeepLinkPath",
                "handlePushNotification",
                "setConsentData",
                "refreshConsent",
                "stop",
            ),
            sdk.calls.takeLast(6),
        )
    }

    @Test
    fun `runs a session the app reports in the order dart made the calls`() {
        host.dart.call("start")
        host.dart.call("logSession")
        host.dart.call("stop")
        idle()

        assertEquals(listOf("start", "logSession", "stop"), sdk.calls.takeLast(3))
    }

    @Test
    fun `ignores a session reported before initialize`() {
        Host().plugin.logSession()
        idle()

        assertEquals(0, sdk.count("logSession"))
    }

    @Test
    fun `ignores a stop before initialize`() {
        Host().plugin.stop()
        idle()

        assertEquals(0, sdk.count("stop"))
    }

    private fun startsAndStops() = sdk.calls.filter { it == "start" || it == "stop" }
}
