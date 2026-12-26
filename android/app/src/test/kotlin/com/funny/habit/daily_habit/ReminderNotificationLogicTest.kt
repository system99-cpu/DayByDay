package com.funny.habit.daily_habit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ReminderNotificationLogicTest {
    @Test
    fun defaultSoundUsesDefaultChannel() {
        assertEquals("habit_reminder_default", ReminderNotificationLogic.channelIdFor(null))
        assertEquals(
            ReminderNotificationLogic.SoundState.DEFAULT,
            ReminderNotificationLogic.soundStateOf(null),
        )
    }

    @Test
    fun muteSentinelsUseMuteChannel() {
        for (raw in listOf("", "  ", "mute", "SILENT", "none", "off")) {
            assertEquals("habit_reminder_mute", ReminderNotificationLogic.channelIdFor(raw))
            assertEquals(
                ReminderNotificationLogic.SoundState.MUTE,
                ReminderNotificationLogic.soundStateOf(raw),
            )
        }
        assertEquals("", ReminderNotificationLogic.normalizeSoundUri(" MUTE "))
    }

    @Test
    fun customSoundUsesSha256ChannelId() {
        // 与 Dart crypto.sha256("content://sound/1") 结果保持一致。
        assertEquals(
            "64891e366a1d19888f647c3a1183fc665fab990157f8dcc8e389193f93d6a5d5",
            ReminderNotificationLogic.sha256Hex("content://sound/1"),
        )
        assertEquals(
            "habit_reminder_64891e366a1d19888f647c3a1183fc665fab990157f8dcc8e389193f93d6a5d5",
            ReminderNotificationLogic.channelIdFor("content://sound/1"),
        )
        assertEquals(
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            ReminderNotificationLogic.sha256Hex("abc"),
        )
    }

    @Test
    fun differentUrisProduceDifferentChannelIds() {
        val a = ReminderNotificationLogic.channelIdFor("content://sound/1")
        val b = ReminderNotificationLogic.channelIdFor("content://sound/2")
        assertNotEquals(a, b)
        assertEquals(a, ReminderNotificationLogic.channelIdFor(" content://sound/1 "))
    }

    @Test
    fun invalidCustomSoundFallsBackToDefaultChannel() {
        val resolution = ReminderNotificationLogic.resolveChannel("content://broken/1", false)
        assertTrue(resolution.fallback)
        assertEquals("habit_reminder_default", resolution.channelId)
        assertEquals(
            "habit_reminder_" + ReminderNotificationLogic.sha256Hex("content://broken/1"),
            resolution.requestedChannelId,
        )
        assertEquals(ReminderNotificationLogic.SoundState.CUSTOM, resolution.soundState)

        val usable = ReminderNotificationLogic.resolveChannel("content://sound/1", true)
        assertFalse(usable.fallback)
        assertEquals(ReminderNotificationLogic.channelIdFor("content://sound/1"), usable.channelId)
    }

    @Test
    fun muteAndDefaultNeverFallBack() {
        assertFalse(ReminderNotificationLogic.resolveChannel(null, false).fallback)
        assertFalse(ReminderNotificationLogic.resolveChannel("", false).fallback)
    }

    @Test
    fun permissionStatusRequiresRuntimePermissionOnAndroid13Plus() {
        assertEquals(
            "granted",
            ReminderNotificationLogic.effectivePermissionStatus(true, true, true),
        )
        assertEquals(
            "denied",
            ReminderNotificationLogic.effectivePermissionStatus(true, false, true),
        )
        assertEquals(
            "denied",
            ReminderNotificationLogic.effectivePermissionStatus(true, true, false),
        )
        // Android 12 及以下不申请运行时权限，只看系统通知总开关。
        assertEquals(
            "granted",
            ReminderNotificationLogic.effectivePermissionStatus(false, false, true),
        )
        assertEquals(
            "denied",
            ReminderNotificationLogic.effectivePermissionStatus(false, false, false),
        )
    }

    @Test
    fun canRequestPermissionOnlyWhenSystemCanStillShowDialog() {
        // 首次申请：可以申请。
        assertTrue(ReminderNotificationLogic.canRequestPermission(true, false, false, false))
        // 已拒绝一次但系统仍可弹窗：可以再次申请。
        assertTrue(ReminderNotificationLogic.canRequestPermission(true, false, true, true))
        // 系统不再弹窗（拒绝两次）：不能再申请。
        assertFalse(ReminderNotificationLogic.canRequestPermission(true, false, true, false))
        // 已授权或无需运行时权限：不能再申请。
        assertFalse(ReminderNotificationLogic.canRequestPermission(true, true, false, false))
        assertFalse(ReminderNotificationLogic.canRequestPermission(false, false, false, true))
    }

    @Test
    fun testNotificationIdentityIsStableForRepeatedSends() {
        // 同一 tag + id 重复 notify 会替换旧通知，不会叠加。
        assertEquals("daily_habit_test_reminder", ReminderNotificationLogic.TEST_NOTIFICATION_TAG)
        assertEquals(42001, ReminderNotificationLogic.TEST_NOTIFICATION_ID)
    }

    @Test
    fun tapIntentBringsExistingActivityToFront() {
        val flags = ReminderNotificationLogic.TAP_INTENT_FLAGS
        assertTrue(flags and 0x20000000 != 0) // FLAG_ACTIVITY_SINGLE_TOP
        assertTrue(flags and 0x04000000 != 0) // FLAG_ACTIVITY_CLEAR_TOP
    }

    @Test
    fun notificationBodyIsFixed() {
        assertEquals("到时间打卡了", ReminderNotificationLogic.BODY_DEFAULT)
        assertEquals("习惯提醒", ReminderNotificationLogic.CHANNEL_NAME)
    }
}
