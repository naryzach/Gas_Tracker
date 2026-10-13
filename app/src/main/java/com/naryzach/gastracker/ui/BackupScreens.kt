package com.naryzach.gastracker.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.naryzach.gastracker.data.backup.BackupCandidate
import com.naryzach.gastracker.data.backup.BackupHealth
import com.naryzach.gastracker.data.backup.BackupInterval
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType

private val KEEP_CHOICES = listOf(5, 10, 20, 50)

@Composable
private fun TextAction(text: String, onClick: () -> Unit, danger: Boolean = false) {
    val c = Gas.colors
    Text(
        text, Modifier.clip(RoundedCornerShape(8.dp)).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 10.dp, vertical = 8.dp),
        style = GasType.bodyStrong.copy(fontSize = 14.sp), color = if (danger) c.warn else c.accText,
    )
}

/** A small heading inside the padded column of cards. */
@Composable
private fun BlockLabel(text: String) {
    Caps(text, Modifier.padding(top = 10.dp))
}

@Composable
private fun IconBadge(icon: IconDef) {
    val c = Gas.colors
    Box(Modifier.size(42.dp).clip(CircleShape).background(c.soft), contentAlignment = Alignment.Center) { GasIcon(icon, c.accText, size = 20.dp) }
}

/**
 * One place backups can go. Before it is set up it is a single tap target; afterwards it shows what it is,
 * lets it be paused, changed or removed.
 */
@Composable
private fun DestinationCard(
    icon: IconDef,
    setUpTitle: String,
    setUpBody: String,
    name: String?,
    enabled: Boolean,
    onToggle: (Boolean) -> Unit,
    onSetUp: () -> Unit,
    onChange: () -> Unit,
    onRemove: () -> Unit,
    changeLabel: String = "Change",
) {
    val c = Gas.colors
    if (name == null) {
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.card).clickable(role = Role.Button, onClick = onSetUp).padding(14.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            IconBadge(icon)
            Column(Modifier.weight(1f)) {
                Text(setUpTitle, style = GasType.itemTitle, color = c.ink)
                Text(setUpBody, style = GasType.small, color = c.sub)
            }
            GasIcon(GasIcons.ChevronRight, c.sub, size = 18.dp)
        }
    } else {
        GasCard(padding = androidx.compose.foundation.layout.PaddingValues(start = 14.dp, end = 14.dp, top = 14.dp, bottom = 6.dp)) {
            Column {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    IconBadge(icon)
                    Column(Modifier.weight(1f)) {
                        Text(name, style = GasType.itemTitle, color = c.ink, maxLines = 2)
                        Text(if (enabled) "Backing up here" else "Paused", style = GasType.small, color = c.sub)
                    }
                    GasSwitch(enabled, onToggle, "Back up to $name")
                }
                Row(Modifier.padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    TextAction(changeLabel, onChange)
                    TextAction("Remove", onRemove, danger = true)
                }
            }
        }
    }
}

@Composable
fun BackupScreen(vm: MainViewModel, backup: BackupViewModel, onBack: () -> Unit, onServer: () -> Unit) {
    val c = Gas.colors
    val config by backup.config.collectAsStateWithLifecycle()
    val status by backup.status.collectAsStateWithLifecycle()
    val say = vm::showMessage
    val folderPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri -> uri?.let { backup.chooseFolder(it, say) } }
    val filePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri -> uri?.let(backup::pickFile) }
    var removeFolder by remember { mutableStateOf(false) }
    var removeServer by remember { mutableStateOf(false) }
    val health = BackupHealth.of(config, status, System.currentTimeMillis())

    Column(Modifier.fillMaxSize()) {
        SettingsHeader("Backup", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(bottom = 32.dp)) {
            Column(Modifier.padding(horizontal = ScreenPadding), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                StatusCard(health, status.lastSuccessAt, status.lastCheckedAt, status.lastAttemptAt, status.lastError, status.lastDestinations)
                PrimaryButton(
                    if (backup.busy) "Backing up…" else "Back up now", { backup.backupNow(say) },
                    enabled = config.hasDestination && !backup.busy, icon = GasIcons.Upload,
                )

                BlockLabel("Where to back up")
                DestinationCard(
                    icon = GasIcons.Folder,
                    setUpTitle = "A folder",
                    setUpBody = "On this phone, or in Google Drive, OneDrive, Dropbox or Nextcloud",
                    name = config.folder?.label,
                    enabled = config.folder?.enabled == true,
                    onToggle = backup::setFolderEnabled,
                    onSetUp = { folderPicker.launch(null) },
                    onChange = { folderPicker.launch(null) },
                    onRemove = { removeFolder = true },
                    changeLabel = "Choose another folder",
                )
                DestinationCard(
                    icon = GasIcons.Server,
                    setUpTitle = "A NAS or home server",
                    setUpBody = "Synology, QNAP, Nextcloud and others, using WebDAV",
                    name = config.webdav?.displayName,
                    enabled = config.webdav?.enabled == true,
                    onToggle = backup::setWebDavEnabled,
                    onSetUp = onServer,
                    onChange = onServer,
                    onRemove = { removeServer = true },
                    changeLabel = "Edit",
                )

                BlockLabel("Automatic backups")
                Segmented(BackupInterval.entries.map { it.label }, BackupInterval.entries.indexOf(config.interval), { backup.setInterval(BackupInterval.entries[it]) })
                Text(
                    when {
                        config.interval == BackupInterval.OFF -> "Backups happen only when you tap Back up now."
                        !config.hasDestination -> "Choose a place above and this will start."
                        else -> "About once a ${if (config.interval == BackupInterval.DAILY) "day" else "week"}, when your phone isn't low on battery. Nothing is uploaded if nothing changed."
                    },
                    style = GasType.small, color = c.sub,
                )
                ToggleRowFlush("Only on Wi-Fi", "Skip automatic backups on mobile data", config.wifiOnly, backup::setWifiOnly)

                BlockLabel("Copies to keep at each place")
                Segmented(KEEP_CHOICES.map { it.toString() }, KEEP_CHOICES.indexOf(config.keep), { backup.setKeep(KEEP_CHOICES[it]) })
                Text("Older backups made by this app are deleted automatically. Other files in the folder are never touched.", style = GasType.small, color = c.sub)
            }

            SectionLabel("Restore")
            Hairline(Modifier.padding(start = ScreenPadding + 4.dp))
            SettingsRow(GasIcons.Restore, "Restore from a backup", null, backup::startRestore)
            SettingsRow(GasIcons.Download, "Restore from a file", null, { filePicker.launch(arrayOf("*/*")) })
            if (backup.canUndoRestore) SettingsRow(GasIcons.Swap, "Undo the last restore", null, { backup.undoRestore(say) })

            Row(Modifier.padding(horizontal = ScreenPadding + 4.dp).padding(top = 24.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                GasIcon(GasIcons.Lock, c.sub, size = 18.dp)
                Text(
                    "Backups are plain files that anyone who can open that folder can read. The password for your server is kept encrypted on this phone and is never included in a backup.",
                    style = GasType.small, color = c.sub,
                )
            }
        }
    }

    if (removeFolder) {
        ConfirmDialog(
            "Stop backing up to this folder?", "Backups already in the folder stay there. You can pick a folder again any time.", "Remove",
            onConfirm = backup::removeFolder, onDismiss = { removeFolder = false },
        )
    }
    if (removeServer) {
        ConfirmDialog(
            "Stop backing up to this server?", "Backups already on the server stay there, and the saved password is deleted from this phone.", "Remove",
            onConfirm = { backup.removeServer {} }, onDismiss = { removeServer = false },
        )
    }
    RestoreDialog(vm, backup)
}

@Composable
private fun StatusCard(
    health: BackupHealth, lastSuccess: Long?, lastChecked: Long?, lastAttempt: Long?, error: String?, destinations: String?,
) {
    val c = Gas.colors
    val nowZoned = java.time.ZonedDateTime.now()
    GasCard {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f)) {
                    Caps("Last backup")
                    Text(lastSuccess?.let { BackupText.whenText(it, nowZoned) } ?: "None yet", style = GasType.heading, color = c.ink)
                }
                when (health) {
                    BackupHealth.OK -> Pill("All good")
                    BackupHealth.PROBLEM -> Pill("Needs attention", warn = true)
                    BackupHealth.OVERDUE -> Pill("Overdue", warn = true)
                    BackupHealth.WAITING -> Pill("Not yet", neutral = true)
                    BackupHealth.NOT_SET_UP -> Pill("Not set up", neutral = true)
                }
            }
            val detail = when (health) {
                BackupHealth.NOT_SET_UP -> "Choose a folder or a server below, then tap Back up now."
                BackupHealth.WAITING -> "Tap Back up now to make the first one."
                BackupHealth.OK -> buildString {
                    if (destinations != null) append("Saved to $destinations.")
                    if (lastChecked != null && lastSuccess != null && lastChecked > lastSuccess + 60_000) append(" Checked ${BackupText.whenText(lastChecked, nowZoned)}; nothing new to save.")
                }.trim().ifEmpty { null }
                BackupHealth.PROBLEM -> lastAttempt?.let { "Last attempt: ${BackupText.whenText(it, nowZoned)}." }
                BackupHealth.OVERDUE -> "Automatic backups haven't run for a while. Android holds them back on a low battery or off Wi-Fi; Back up now works any time."
            }
            if (detail != null) Text(detail, style = GasType.small, color = c.sub)
            if (error != null) Text(error, style = GasType.small.copy(fontWeight = FontWeight.SemiBold), color = c.warn)
        }
    }
}

// ---- NAS / WebDAV setup ----

@Composable
fun BackupServerScreen(vm: MainViewModel, backup: BackupViewModel, onBack: () -> Unit) {
    val c = Gas.colors
    val form = backup.form
    val test = backup.test
    var confirmRemove by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { backup.loadForm() }
    val ready = form.url.isNotBlank() && form.username.isNotBlank() && (form.password.isNotEmpty() || form.hasSavedPassword)

    Column(Modifier.fillMaxSize()) {
        SettingsHeader("NAS or home server", onBack)
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = ScreenPadding).padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(
                "Backups are saved with WebDAV, which most NAS boxes can turn on (Synology: WebDAV Server; QNAP: WebDAV in Network & File Services) and Nextcloud has built in.",
                style = GasType.body, color = c.sub,
            )
            GasTextField(
                form.url, { v -> backup.edit { it.copy(url = v) } }, "Folder address",
                placeholder = "https://nas.local:5006/GasTracker", keyboardType = KeyboardType.Uri, plain = true,
                error = if (form.url.isNotBlank() && !form.url.trim().startsWith("https://", ignoreCase = true)) "Must start with https://" else null,
            )
            GasTextField(form.username, { v -> backup.edit { it.copy(username = v) } }, "Username", plain = true)
            GasTextField(
                form.password, { v -> backup.edit { it.copy(password = v) } }, "Password", secret = true,
                placeholder = if (form.hasSavedPassword) "Saved. Leave blank to keep it." else "",
                imeAction = androidx.compose.ui.text.input.ImeAction.Done,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                GasIcon(GasIcons.Lock, c.sub, size = 18.dp)
                Text(
                    "Only secure (https) addresses are accepted, so your password is never sent in the open. If the folder doesn't exist yet it will be created.",
                    style = GasType.small, color = c.sub,
                )
            }

            if (form.pinned != null) {
                GasCard {
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Caps("Certificate you chose to trust")
                        Text(BackupText.fingerprintLines(form.pinned).joinToString("\n"), style = MONO, color = c.ink)
                        TextAction("Stop trusting it", { backup.edit { it.copy(pinned = null) } }, danger = true)
                    }
                }
            }

            GhostButton(if (test is TestUi.Testing) "Checking…" else "Test connection", { if (test !is TestUi.Testing) backup.testConnection() }, Modifier.fillMaxWidth())
            when (test) {
                is TestUi.Ok -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    GasIcon(GasIcons.Check, c.accText, size = 18.dp, strokeWidth = 2.4f)
                    Text(
                        "Connected." + when (test.backupsFound) { 0 -> ""; 1 -> " 1 earlier backup is in that folder."; else -> " ${test.backupsFound} earlier backups are in that folder." },
                        style = GasType.bodyStrong, color = c.accText,
                    )
                }
                is TestUi.Failed -> Text(test.message, style = GasType.bodyStrong, color = c.warn)
                else -> Unit
            }

            PrimaryButton("Save server", { backup.saveServer { onBack(); vm.showMessage("Server saved") } }, enabled = ready, icon = GasIcons.Check)
            if (form.exists) GhostButton("Remove this server", { confirmRemove = true }, Modifier.fillMaxWidth(), danger = true)
        }
    }

    if (test is TestUi.AskTrust) {
        val cert = test.certificate
        AlertDialog(
            onDismissRequest = backup::dismissTrustPrompt,
            containerColor = c.card,
            title = { Text(if (test.changed) "This server's certificate changed" else "Trust this server?", style = GasType.heading, color = c.ink) },
            text = {
                Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        if (test.changed) {
                            "The certificate no longer matches the one you trusted. That can be normal if the server renewed it, but it can also mean someone is intercepting the connection. Only continue if you know why it changed."
                        } else {
                            "Your phone doesn't recognise who vouches for this server's security certificate. That's normal for a NAS at home. Check that the fingerprint below matches the one your server shows before trusting it."
                        },
                        style = GasType.body, color = if (test.changed) c.warn else c.sub,
                    )
                    Caps("Server")
                    Text(cert.host, style = GasType.bodyStrong, color = c.ink)
                    Caps("SHA-256 fingerprint")
                    Text(BackupText.fingerprintLines(cert.sha256).joinToString("\n"), style = MONO, color = c.ink)
                    Caps("Issued to")
                    Text(cert.subject, style = GasType.small, color = c.ink)
                    Caps("Issued by")
                    Text(if (cert.selfSigned) "The server itself (self-signed)" else cert.issuer, style = GasType.small, color = c.ink)
                }
            },
            confirmButton = { TextButton(onClick = { backup.trustCertificate(cert) }) { Text("Trust this certificate", color = if (test.changed) c.warn else c.accText) } },
            dismissButton = { TextButton(onClick = backup::dismissTrustPrompt) { Text("Don't trust", color = c.sub) } },
        )
    }
    if (confirmRemove) {
        ConfirmDialog(
            "Remove this server?", "Backups already on the server stay there, and the saved password is deleted from this phone.", "Remove",
            onConfirm = { backup.removeServer { onBack() } }, onDismiss = { confirmRemove = false },
        )
    }
}

private val MONO = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 13.sp, lineHeight = 20.sp)

// ---- restore ----

@Composable
private fun RestoreDialog(vm: MainViewModel, backup: BackupViewModel) {
    val step = backup.restore ?: return
    val c = Gas.colors
    val vehicles by vm.vehicles.collectAsStateWithLifecycle()
    val fillUps by vm.fillUps.collectAsStateWithLifecycle()
    val working = step is RestoreUi.Working || step is RestoreUi.Loading

    AlertDialog(
        onDismissRequest = { if (!working) backup.cancelRestore() },
        containerColor = c.card,
        title = {
            Text(
                when (step) {
                    is RestoreUi.Confirm -> "Replace what's on this phone?"
                    is RestoreUi.Failed -> "That didn't work"
                    else -> "Restore from a backup"
                },
                style = GasType.heading, color = c.ink,
            )
        },
        text = {
            Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                when (step) {
                    is RestoreUi.Loading -> Text("Looking for backups…", style = GasType.body, color = c.sub)
                    is RestoreUi.Working -> Text(step.text, style = GasType.body, color = c.sub)
                    is RestoreUi.Failed -> Text(step.message, style = GasType.body, color = c.warn)
                    is RestoreUi.Choose -> {
                        if (step.candidates.isEmpty()) {
                            Text("No backups were found in the places you've set up.", style = GasType.body, color = c.sub)
                        } else {
                            step.candidates.forEach { candidate -> CandidateRow(candidate) { backup.pick(candidate) } }
                        }
                        step.problems.forEach { Text(it, style = GasType.small, color = c.warn) }
                    }
                    is RestoreUi.Confirm -> {
                        val d = step.data
                        Caps("Backup")
                        Text(step.source, style = GasType.bodyStrong, color = c.ink)
                        Text("It holds ${d.fillUps.size} fill-ups and ${d.vehicles.size} vehicles.", style = GasType.body, color = c.ink)
                        Text(
                            "This phone has ${fillUps.size} fill-ups and ${vehicles.size} vehicles now. They will be replaced. A copy is kept, so you can undo from the Backup screen.",
                            style = GasType.body, color = c.sub,
                        )
                        if (d.prefs != null) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("Also restore my settings (units, theme)", Modifier.weight(1f), style = GasType.bodyStrong, color = c.ink)
                                Spacer(Modifier.width(12.dp))
                                GasSwitch(step.restoreSettings, backup::setRestoreSettings, "Also restore settings")
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            if (step is RestoreUi.Confirm) TextButton(onClick = { backup.confirmRestore(vm::showMessage) }) { Text("Restore", color = c.warn) }
        },
        dismissButton = {
            if (!working) TextButton(onClick = backup::cancelRestore) { Text(if (step is RestoreUi.Choose || step is RestoreUi.Failed) "Close" else "Cancel", color = c.sub) }
        },
    )
}

@Composable
private fun CandidateRow(candidate: BackupCandidate, onClick: () -> Unit) {
    val c = Gas.colors
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(c.bg).clickable(role = Role.Button, onClick = onClick).padding(12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(BackupText.fileTitle(candidate.file.name), style = GasType.bodyStrong, color = c.ink)
            Text(listOfNotNull(candidate.target.label, BackupText.size(candidate.file.sizeBytes)).joinToString(" · "), style = GasType.tiny, color = c.sub)
        }
        GasIcon(GasIcons.ChevronRight, c.sub, size = 16.dp)
    }
}
