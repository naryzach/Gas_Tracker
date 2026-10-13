package com.naryzach.gastracker.ui

import com.naryzach.gastracker.data.BackupFormat
import java.time.Instant
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Wording for the backup screens, kept apart from the layout so it can be tested. */
object BackupText {
    /** "Just now", "Today at 9:30 AM", "Yesterday at 3:05 PM", "Oct 4 at 9:30 AM", "Oct 4, 2025". */
    fun whenText(millis: Long, now: ZonedDateTime = ZonedDateTime.now(), locale: Locale = Locale.getDefault()): String {
        val then = Instant.ofEpochMilli(millis).atZone(now.zone)
        val time = then.format(DateTimeFormatter.ofPattern("h:mm a", locale))
        val today = now.toLocalDate()
        return when {
            millis >= now.toInstant().toEpochMilli() - 60_000 -> "Just now"
            then.toLocalDate() == today -> "Today at $time"
            then.toLocalDate() == today.minusDays(1) -> "Yesterday at $time"
            then.year == now.year -> then.format(DateTimeFormatter.ofPattern("MMM d", locale)) + " at " + time
            else -> then.format(DateTimeFormatter.ofPattern("MMM d, yyyy", locale))
        }
    }

    /** The time a backup file was made, read from its name; the name itself if it isn't one of ours. */
    fun fileTitle(name: String, locale: Locale = Locale.getDefault()): String =
        BackupFormat.timeOf(name)?.format(DateTimeFormatter.ofPattern("MMM d, yyyy 'at' h:mm a", locale)) ?: name

    fun size(bytes: Long?): String? = when {
        bytes == null -> null
        bytes < 1024 -> "$bytes B"
        bytes < 1024 * 1024 -> "${(bytes + 512) / 1024} KB"
        else -> String.format(Locale.US, "%.1f MB", bytes / 1048576.0)
    }

    /** A SHA-256 fingerprint split over four lines of eight pairs, so it can be compared with the one on the server. */
    fun fingerprintLines(sha256: String): List<String> = sha256.split(':').filter { it.isNotEmpty() }.chunked(8).map { it.joinToString(":") }
}
