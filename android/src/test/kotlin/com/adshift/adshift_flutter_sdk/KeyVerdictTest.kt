package com.adshift.adshift_flutter_sdk

import com.adshift.sdk.core.ApiKeyStatus
import org.junit.Assert.assertEquals
import org.junit.Test

/** The server's answer on the API key, which comes when the SDK has it and not with the start. */
class KeyVerdictTest : BridgeTest() {

    @Test
    fun `listens for the answer once per process`() {
        Host().also { it.initialize() }
        Host().also { it.initialize() }

        assertEquals(1, sdk.verdictListenersSet)
    }

    @Test
    fun `sends the answer to dart`() {
        val host = Host().also { it.initialize() }
        host.plugin.deepLinkListenerReady()

        sdk.verdictListener?.onApiKeyVerdict(ApiKeyStatus.VALID)
        sdk.verdictListener?.onApiKeyVerdict(ApiKeyStatus.INVALID)
        idle()

        assertEquals(listOf(KeyStatusMessage.VALID, KeyStatusMessage.INVALID), host.dart.keyVerdicts)
    }

    @Test
    fun `holds the latest answer until dart listens, and sends it once`() {
        val host = Host().also { it.initialize() }

        sdk.verdictListener?.onApiKeyVerdict(ApiKeyStatus.VALID)
        sdk.verdictListener?.onApiKeyVerdict(ApiKeyStatus.INVALID)
        idle()
        assertEquals("sent before dart listens", emptyList<KeyStatusMessage>(), host.dart.keyVerdicts)

        host.plugin.deepLinkListenerReady()
        host.plugin.deepLinkListenerReady()
        idle()

        assertEquals(listOf(KeyStatusMessage.INVALID), host.dart.keyVerdicts)
    }

    @Test
    fun `sends the answer to the engine that owns the sdk only`() {
        val host = Host().also { it.initialize() }
        host.plugin.deepLinkListenerReady()
        val background = BackgroundEngine()
        background.plugin.deepLinkListenerReady()

        sdk.verdictListener?.onApiKeyVerdict(ApiKeyStatus.INVALID)
        idle()

        assertEquals(emptyList<KeyStatusMessage>(), background.dart.keyVerdicts)
        assertEquals(listOf(KeyStatusMessage.INVALID), host.dart.keyVerdicts)
    }

    @Test
    fun `sends an answer that came on another thread`() {
        val host = Host().also { it.initialize() }
        host.plugin.deepLinkListenerReady()

        Thread { sdk.verdictListener?.onApiKeyVerdict(ApiKeyStatus.INVALID) }.apply { start() }.join()
        idle()

        assertEquals(listOf(KeyStatusMessage.INVALID), host.dart.keyVerdicts)
    }
}
