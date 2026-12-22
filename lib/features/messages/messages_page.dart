import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../shell/page_scaffold.dart';
import 'messages_models.dart';
import 'messages_providers.dart';

/// The website's folders ("Empfangen", "Gesendet", "Archiviert", "Alle").
enum MessageBox { inbox, sent, archived, all }

/// Like the website: a message is in a folder unless its label for it is
/// false. Without labels: by direction and archive flag.
bool inBox(Message m, MessageBox box) {
  final label =
      m.labels[switch (box) {
        MessageBox.inbox => 'incoming',
        MessageBox.sent => 'outgoing',
        MessageBox.archived => 'archived',
        MessageBox.all => 'all',
      }];
  if (m.labels.isNotEmpty && label != null) {
    // An archived message leaves the other folders (except "all").
    if (box != MessageBox.archived && box != MessageBox.all && m.archived) {
      return false;
    }
    return label;
  }
  return switch (box) {
    MessageBox.inbox => !m.outgoing && !m.archived,
    MessageBox.sent => m.outgoing && !m.archived,
    MessageBox.archived => m.archived,
    MessageBox.all => true,
  };
}

/// Which messages a tab shows, newest first, matching [query] (subject,
/// sender, recipients or text; case ignored).
List<Message> messagesIn(MessageBox box, List<Message> all, String query) {
  final q = query.trim().toLowerCase();
  return [
    for (final m in all)
      if (inBox(m, box) &&
          (q.isEmpty ||
              [
                m.subject,
                m.from,
                m.recipients,
                m.plainText,
              ].any((s) => s != null && s.toLowerCase().contains(q))))
        m,
  ];
}

class MessagesPage extends ConsumerStatefulWidget {
  const MessagesPage({super.key});

  @override
  ConsumerState<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends ConsumerState<MessagesPage> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final all = ref.watch(messagesProvider);
    final unread = all.value
        ?.where((m) => m.unread && !m.outgoing && !m.archived)
        .length;
    return DefaultTabController(
      length: MessageBox.values.length,
      child: PageScaffold(
        title: l10n.navMessages,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'messages_page',
          key: const Key('messages.new'),
          onPressed: () => context.push('/messages/new'),
          icon: const Icon(Icons.edit_outlined),
          label: Text(l10n.messageNew),
        ),
        body: Column(
          children: [
            MaxWidth(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: SearchBar(
                  key: const Key('messages.search'),
                  controller: _search,
                  hintText: l10n.messagesSearch,
                  leading: const Icon(Icons.search),
                  elevation: const WidgetStatePropertyAll(0),
                  trailing: [
                    if (_query.isNotEmpty)
                      IconButton(
                        tooltip: l10n.cancel,
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _search.clear();
                          _query = '';
                        }),
                      ),
                  ],
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ),
            TabBar(
              key: const Key('messages.tabs'),
              isScrollable: true,
              tabAlignment: TabAlignment.center,
              tabs: [
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          l10n.messagesInbox,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (unread != null && unread > 0) ...[
                        const SizedBox(width: 6),
                        Badge(label: Text('$unread')),
                      ],
                    ],
                  ),
                ),
                Tab(text: l10n.messagesSent),
                Tab(text: l10n.messagesArchived),
                Tab(text: l10n.messagesAll),
              ],
            ),
            Expanded(
              child: AsyncBody(
                value: all,
                onRetry: () => ref.invalidate(messagesProvider),
                data: (messages) => TabBarView(
                  children: [
                    for (final box in MessageBox.values)
                      _MessageList(
                        box: box,
                        messages: messagesIn(box, messages, _query),
                        searching: _query.trim().isNotEmpty,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageList extends ConsumerWidget {
  const _MessageList({
    required this.box,
    required this.messages,
    required this.searching,
  });

  final MessageBox box;
  final List<Message> messages;
  final bool searching;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return RefreshIndicator(
      onRefresh: () => refreshWithSnack(
        context,
        ref.read(messagesProvider.notifier).refresh,
      ),
      child: messages.isEmpty
          ? ListView(
              children: [
                SizedBox(
                  height: 320,
                  child: EmptyView(
                    icon: switch (box) {
                      MessageBox.inbox => Icons.mail_outline,
                      MessageBox.sent => Icons.send_outlined,
                      MessageBox.archived => Icons.archive_outlined,
                      MessageBox.all => Icons.all_inbox_outlined,
                    },
                    text: searching
                        ? l10n.messagesNoMatch
                        : switch (box) {
                            MessageBox.inbox => l10n.messagesEmpty,
                            MessageBox.sent => l10n.messagesSentEmpty,
                            MessageBox.archived => l10n.messagesArchivedEmpty,
                            MessageBox.all => l10n.messagesEmpty,
                          },
                  ),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: messages.length,
              itemBuilder: (context, i) => MaxWidth(
                child: _MessageTile(message: messages[i], box: box),
              ),
            ),
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message, required this.box});

  final Message message;
  final MessageBox box;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final m = message;
    // Like the website: "From: …" for received, "To: …" for sent ones.
    final from = (m.outgoing ? m.recipients : m.from) ?? '';
    final initial = from.isEmpty ? '?' : from.characters.first.toUpperCase();
    final strong = m.unread ? FontWeight.bold : null;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: m.unread
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerHighest,
        child: Text(initial),
      ),
      title: Text(
        m.subject,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: strong),
      ),
      subtitle: Text(
        [
          if (from.isNotEmpty)
            m.outgoing ? l10n.messageTo(from) : l10n.messageFrom(from),
          if (m.sentAt != null) dayAndTime(l10n, m.sentAt!),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (m.canReply && m.response == null && box == MessageBox.inbox)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(
                Icons.reply,
                size: 20,
                color: theme.colorScheme.tertiary,
                semanticLabel: l10n.messageAnswerWanted,
              ),
            ),
          if (m.attachments.isNotEmpty)
            Icon(
              Icons.attach_file,
              size: 20,
              semanticLabel: l10n.messageAttachments,
            ),
          if (m.unread)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Badge(
                smallSize: 10,
                backgroundColor: theme.colorScheme.primary,
                label: null,
              ),
            ),
        ],
      ),
      onTap: () => context.push('/messages/message/${m.id}'),
    );
  }
}
