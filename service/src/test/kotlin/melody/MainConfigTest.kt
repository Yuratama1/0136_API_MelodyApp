package melody

import kotlin.test.assertFailsWith
import kotlin.test.assertEquals
import org.junit.Test

class MainConfigTest {
    @Test fun acceptsPlainAndPoolerRoleUsernames() {
        assertEquals("melody_ktor_login", configuredRoleUsername("melody_ktor_login", "melody_ktor_login"))
        assertEquals("melody_ktor_login.projectref123", configuredRoleUsername("melody_ktor_login.projectref123", "melody_ktor_login"))
        assertEquals("melody_storage_login.projectref123", configuredRoleUsername("melody_storage_login.projectref123", "melody_storage_login"))
    }

    @Test fun rejectsUnexpectedRoleUsernameSuffixes() {
        assertFailsWith<IllegalArgumentException> { configuredRoleUsername("melody_ktor_login.Project", "melody_ktor_login") }
        assertFailsWith<IllegalArgumentException> { configuredRoleUsername("melody_ktor_login.project-ref", "melody_ktor_login") }
        assertFailsWith<IllegalArgumentException> { configuredRoleUsername("melody_storage_login.other", "melody_ktor_login") }
    }
}
