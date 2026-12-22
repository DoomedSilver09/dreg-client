import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

  Future<void> _delete(Message m) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final withdraw = m.deleteMode == 2;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          withdraw ? l10n.messageWithdrawConfirm : l10n.messageDeleteConfirm,
        ),
        content: Text(m.subject),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('message.deleteConfirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(withdraw ? l10n.messageWithdraw : l10n.messageDelete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(messagesProvider.notifier).delete(m);
      messenger.showSnackBar(
        SnackBar(
          content: Text(withdraw ? l10n.messageWithdrawn : l10n.messageDeleted),
        ),
      );
      if (router.canPop()) router.pop();
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(l10n, e))));
    }
  }

  Future<void> _archive(Message m) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final archive = !m.archived;
    try {
      await ref.read(messagesProvider.notifier).setArchived(m, archive);
      messenger.showSnackBar(
        SnackBar(
          content: Text(archive ? l10n.messageArchived : l10n.messageRestored),
        ),
      );
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(l10n, e))));
    }
  }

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
      appBar: AppBar(
        title: Text(message?.subject ?? l10n.navMessages),
        actions: [
          if (message != null &&
              !message.outgoing &&
              message.fromUserId != null)
            IconButton(
              key: const Key('message.answer'),
              tooltip: l10n.messageAnswer,
              icon: const Icon(Icons.reply),
              onPressed: () =>
                  context.push('/messages/new?reply=${message.id}'),
            ),
          if (message != null)
            IconButton(
              key: const Key('message.forward'),
              tooltip: l10n.messageForward,
              icon: const Icon(Icons.forward),
              onPressed: () =>
                  context.push('/messages/new?forward=${message.id}'),
            ),
          if (message != null && message.deleteMode > 0)
            IconButton(
              key: const Key('message.delete'),
              tooltip: message.deleteMode == 2
                  ? l10n.messageWithdraw
                  : l10n.messageDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(message),
            ),
          if (message != null && message.canArchive)
            IconButton(
              key: const Key('message.archive'),
              tooltip: message.archived
                  ? l10n.messageUnarchive
                  : l10n.messageArchive,
              icon: Icon(
                message.archived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined,
              ),
              onPressed: () => _archive(message),
            ),
        ],
      ),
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
                if (m.history.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    l10n.messageHistory,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  MessageText(lines: m.history),
                ],
                if (m.response != null) ...[
                  const SizedBox(height: 16),
                  Chip(
                    avatar: const Icon(Icons.check, size: 18),
                    label: Text(l10n.messageYourAnswer(m.response!)),
                  ),
                ],
                if (m.canReply) ...[
                  const SizedBox(height: 24),
                  _ReplyBox(message: m),
                ],
                if (m.outgoing) _SentDetail(messageId: m.id),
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

/// Answer to a message that asks for one. Sent only on "Send".
class _ReplyBox extends ConsumerStatefulWidget {
  const _ReplyBox({required this.message});

  final Message message;

  @override
  ConsumerState<_ReplyBox> createState() => _ReplyBoxState();
}

class _ReplyBoxState extends ConsumerState<_ReplyBox> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(messagesProvider.notifier).reply(widget.message, text);
      _text.clear();
      messenger.showSnackBar(SnackBar(content: Text(l10n.messageReplySent)));
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(l10n, e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('message.reply'),
          controller: _text,
          enabled: !_sending,
          minLines: 3,
          maxLines: 8,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l10n.messageReply,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton.icon(
            key: const Key('message.send'),
            onPressed: _sending || _text.text.trim().isEmpty ? null : _send,
            icon: _sending
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: Text(l10n.messageSend),
          ),
        ),
      ],
    );
  }
}

/// Who a sent message went to and who answered (loaded on opening).
class _SentDetail extends ConsumerWidget {
  const _SentDetail({required this.messageId});

  final int messageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final detail = ref.watch(sentMessageDetailProvider(messageId));
    final d = detail.value;
    if (detail.isLoading) {
      return const Padding(
        padding: EdgeInsets.only(top: 24),
        child: LinearProgressIndicator(),
      );
    }
    if (d == null) return const SizedBox.shrink();
    final heading = theme.textTheme.titleSmall?.copyWith(
      color: theme.colorScheme.primary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (d.recipients.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            l10n.messageRecipientsCount(d.recipients.length),
            style: heading,
          ),
          const SizedBox(height: 4),
          Text(d.recipients.join(', ')),
        ],
        const SizedBox(height: 24),
        Text(l10n.messageReplies(d.replies.length), style: heading),
        for (final r in d.replies)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.reply_outlined),
            title: Text(r.who),
            subtitle: Text(
              [?r.text, if (r.at != null) dayAndTime(l10n, r.at!)].join('\n'),
            ),
          ),
      ],
    );
  }
}
