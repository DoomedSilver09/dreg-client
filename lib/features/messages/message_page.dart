import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import 'attachments.dart';
import 'message_text.dart';
import 'messages_models.dart';
import 'messages_providers.dart';

/// One message. Opening it marks it as read, like on the website.
class MessagePage extends ConsumerStatefulWidget {
  const MessagePage({super.key, required this.messageId});

  final int messageId;

  @override
  ConsumerState<MessagePage> createState() => _MessagePageState();
}

class _MessagePageState extends ConsumerState<MessagePage> {
  bool _marked = false;

  void _markOnce(Message m) {
    if (_marked || !m.unread) return;
    _marked = true;
    Future.microtask(() => ref.read(messagesProvider.notifier).markRead(m));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final messages = ref.watch(messagesProvider);
    final message = messages.value
        ?.where((m) => m.id == widget.messageId)
        .firstOrNull;
    if (message != null) _markOnce(message);
    return Scaffold(
      appBar: AppBar(title: Text(message?.subject ?? l10n.navMessages)),
      body: AsyncBody(
        value: messages,
        onRetry: () => ref.invalidate(messagesProvider),
        data: (_) => message == null
            ? EmptyView(icon: Icons.mail_outline, text: l10n.messageGone)
            : _MessageBody(message: message),
      ),
    );
  }
}

class _MessageBody extends StatelessWidget {
  const _MessageBody({required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final m = message;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        MaxWidth(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.subject, style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                if (m.from != null)
                  Text(l10n.messageFrom(m.from!), style: muted),
                if (m.recipients != null)
                  Text(l10n.messageTo(m.recipients!), style: muted),
                if (m.sentAt != null)
                  Text(
                    l10n.messageSent(dayAndTime(l10n, m.sentAt!)),
                    style: muted,
                  ),
                const Divider(height: 32),
                MessageText(lines: m.lines),
              ],
            ),
          ),
        ),
        if (m.attachments.isNotEmpty) ...[
          MaxWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
              child: Text(
                l10n.messageAttachments,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
          for (final a in m.attachments)
            MaxWidth(child: _AttachmentTile(attachment: a)),
        ],
      ],
    );
  }
}

class _AttachmentTile extends ConsumerStatefulWidget {
  const _AttachmentTile({required this.attachment});

  final Attachment attachment;

  @override
  ConsumerState<_AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends ConsumerState<_AttachmentTile> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(describeError(AppLocalizations.of(context), e)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() => _run(() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final file = await fetchAttachment(ref.read, widget.attachment);
    final ok = await ref.read(fileActionsProvider).open(file);
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.fileOpenFailed)));
    }
  });

  Future<void> _save() => _run(() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final file = await fetchAttachment(ref.read, widget.attachment);
    final saved = await ref
        .read(fileActionsProvider)
        .saveOrShare(file, widget.attachment.name);
    if (saved != null) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.fileSaved(saved))));
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final a = widget.attachment;
    return ListTile(
      leading: _busy
          ? const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(fileIcon(a.name)),
      title: Text(a.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(l10n.attachmentOpenHint),
      onTap: _busy ? null : _open,
      trailing: IconButton(
        icon: const Icon(Icons.download_outlined),
        tooltip: l10n.attachmentSave,
        onPressed: _busy ? null : _save,
      ),
    );
  }
}

IconData fileIcon(String name) {
  final ext = name.toLowerCase().split('.').last;
  return switch (ext) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'jpg' || 'jpeg' || 'png' || 'gif' || 'webp' => Icons.image_outlined,
    'doc' || 'docx' || 'odt' || 'txt' => Icons.description_outlined,
    'xls' || 'xlsx' || 'ods' || 'csv' => Icons.table_chart_outlined,
    'ppt' || 'pptx' || 'odp' => Icons.slideshow_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}
