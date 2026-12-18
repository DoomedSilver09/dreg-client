import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../shell/page_scaffold.dart';
import 'messages_models.dart';
import 'messages_providers.dart';

class MessagesPage extends ConsumerWidget {
  const MessagesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PageScaffold(
      title: l10n.navMessages,
      body: AsyncBody(
        value: ref.watch(messagesProvider),
        onRetry: () => ref.invalidate(messagesProvider),
        data: (messages) => RefreshIndicator(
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
                        icon: Icons.mail_outline,
                        text: l10n.messagesEmpty,
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  itemCount: messages.length,
                  itemBuilder: (context, i) =>
                      MaxWidth(child: _MessageTile(message: messages[i])),
                ),
        ),
      ),
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final m = message;
    final from = m.from ?? '';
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
          if (from.isNotEmpty) from,
          if (m.sentAt != null) dayAndTime(l10n, m.sentAt!),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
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
