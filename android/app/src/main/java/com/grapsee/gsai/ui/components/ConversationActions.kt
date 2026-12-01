package com.grapsee.gsai.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import android.view.HapticFeedbackConstants
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.grapsee.gsai.ui.theme.GsMotion
import com.grapsee.gsai.ui.theme.gsHaptic
import com.grapsee.gsai.ui.theme.kineticPress
import com.grapsee.gsai.ui.icons.GsIcons

/**
 * Pin / rename / archive / delete — the full benchmark action set (ChatGPT's
 * drawer recents and chat rows). Shared by GsDrawer, ChatsScreen and the
 * Archive shelf so every surface behaves identically.
 */
@Composable
@OptIn(ExperimentalMaterial3Api::class)
fun ConversationActionsSheet(
    title: String,
    pinned: Boolean,
    archiveLabel: String = "Archive",
    onDismiss: () -> Unit,
    onTogglePin: () -> Unit,
    onArchive: () -> Unit,
    onDelete: () -> Unit,
    onRename: (String) -> Unit
) {
    var renameOpen by remember { mutableStateOf(false) }
    var renameDraft by remember { mutableStateOf(title) }
    // Delete is terminal — repository.delete removes the conversation local
    // AND server-side — so it gets the benchmark confirmation step instead of
    // firing straight from the sheet row. (No undo snackbar is honest here:
    // there is nothing to restore with once the server copy is gone.)
    var confirmDelete by remember { mutableStateOf(false) }
    GsModalSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = GsMotion.spaceM)
                .padding(bottom = GsMotion.spaceL),
            verticalArrangement = Arrangement.spacedBy(GsMotion.spaceXS)
        ) {
            Text(
                title,
                style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onBackground,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(bottom = GsMotion.spaceS)
            )
            SheetAction(
                icon = GsIcons.Pin,
                label = if (pinned) "Unpin" else "Pin to top",
                onClick = onTogglePin
            )
            SheetAction(
                icon = GsIcons.Pencil,
                label = "Rename",
                onClick = { renameDraft = title; renameOpen = true }
            )
            SheetAction(icon = GsIcons.Archive, label = archiveLabel, onClick = onArchive)
            // The delete moment gets the heavy long-press haptic the system
            // lists play on destructive rows — gated by the Haptics setting.
            val view = LocalView.current
            SheetAction(
                icon = GsIcons.Trash2,
                label = "Delete",
                tone = MaterialTheme.colorScheme.error,
                onClick = {
                    view.gsHaptic(HapticFeedbackConstants.LONG_PRESS)
                    confirmDelete = true
                }
            )
        }
    }

    if (confirmDelete) {
        GsConfirmDialog(
            title = "Delete this chat?",
            message = "\"$title\" and its messages will be removed from this device and the server. This cannot be undone.",
            confirmLabel = "Delete",
            dismissLabel = "Keep",
            destructive = true,
            onConfirm = onDelete,
            onDismiss = { confirmDelete = false },
        )
    }

    if (renameOpen) {
        GsPromptDialog(
            title = "Rename chat",
            message = "The name is shown in Your chats and on this conversation's info page.",
            label = "Chat name",
            initial = renameDraft,
            confirmLabel = "Rename",
            onConfirm = { onRename(it) },
            onDismiss = { renameOpen = false },
        )
    }
}

@Composable
fun SheetAction(
    icon: ImageVector,
    label: String,
    tone: Color = MaterialTheme.colorScheme.onSurface,
    onClick: () -> Unit
) {
    val actionInteraction = remember { MutableInteractionSource() }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(androidx.compose.ui.graphics.Color.Transparent)
            .kineticPress(actionInteraction)
            .clickable(
                interactionSource = actionInteraction,
                indication = LocalIndication.current,
                role = Role.Button,
                onClick = onClick
            )
            .heightIn(min = 54.dp)
            .padding(horizontal = GsMotion.spaceM, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(GsMotion.spaceM)
    ) {
        Box(
            modifier = Modifier.size(38.dp).gsGlass(GsGlassRole.CardLight, CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = tone, modifier = Modifier.size(20.dp))
        }
        Text(label, style = MaterialTheme.typography.bodyLarge, color = tone)
    }
}
