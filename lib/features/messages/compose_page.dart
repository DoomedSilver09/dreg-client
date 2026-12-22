import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import 'message_compose.dart';
import 'messages_models.dart';
import 'messages_providers.dart';

enum ComposeMode { new_, reply, forward }

/// "Neue Mitteilung", as on the website: 1. choose recipients (search),
/// 2. write, pick who exactly gets it, send.
class ComposePage extends ConsumerStatefulWidget {
  const ComposePage({super.key, this.replyTo, this.forward});

  /// Answer this message: a new message to its sender ("RE: …").
  final int? replyTo;

  /// Forward this message with its attachments ("WG: …").
  final int? forward;

  @override
  ConsumerState<ComposePage> createState() => _ComposePageState();
}

class _ComposePageState extends ConsumerState<ComposePage> {
  int _step = 1;
  final _search = TextEditingController();
  final _subject = TextEditingController();
  final _text = TextEditingController();
  Timer? _debounce;
  List<Map<String, Object?>> _results = const [];
  bool _searching = false;
  final _groups = <Map<String, Object?>>[];
  RecipientDetails? _details;
  bool _loadingDetails = false;
  MessageTypes? _types;
  Map<String, Object?>? _type;
  Map<String, Object?>? _permission;
  Object? _typesError;
  Message? _source;
  ComposeMode _mode = ComposeMode.new_;
  List<Map<String, Object?>> _forwarded = const [];
  bool _sending = false;
  bool _uploading = false;

  /// The website allows a few files of up to some MB; stay well below.
  static const _maxBytes = 20 * 1024 * 1024;

  Future<void> _attach() async {
    final l10n = AppLocalizations.of(context);
    final picked = await FilePicker.pickFiles();
    final file = picked.firstOrNull;
    if (file == null || !mounted) return;
    if ((await file.length() ?? 0) > _maxBytes) {
      if (mounted) _snack(l10n.messageFileTooBig);
      return;
    }
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() => _uploading = true);
    try {
      final a = await _api!.upload(bytes, file.name);
      if (mounted) setState(() => _forwarded = [..._forwarded, a]);
    } on Object catch (e) {
      if (mounted) {
        _snack(
          e is SendRefused
              ? l10n.messageUploadFailed(e.code)
              : describeError(l10n, e),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  ComposeApi? get _api {
    final s = ref.read(sessionProvider);
    return s == null ? null : ComposeApi(s.transport);
  }

  @override
  void initState() {
    super.initState();
    final id = widget.replyTo ?? widget.forward;
    if (id != null) {
      _source = ref
          .read(messagesProvider)
          .value
          ?.where((m) => m.id == id)
          .firstOrNull;
    }
    final src = _source;
    if (src != null && widget.replyTo != null) {
      _mode = ComposeMode.reply;
      _subject.text = 'RE: ${src.subject}';
      if (src.fromUserId case final uid?) unawaited(_addInitial(uid));
    } else if (src != null && widget.forward != null) {
      _mode = ComposeMode.forward;
      _subject.text =
          RegExp(r'^(WG|FW):', caseSensitive: false).hasMatch(src.subject)
          ? src.subject
          : 'WG: ${src.subject}';
      _forwarded = [
        for (final a in src.attachments)
          {
            'kind': 'forwarded',
            'sourceMessageId': src.id,
            'sourceSubmissionId': a.id,
            'originalName': a.name,
          },
      ];
    }
    unawaited(_loadTypes());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _subject.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _addInitial(int userId) async {
    try {
      final r = await _api?.initialRecipients([userId]) ?? const [];
      if (mounted) setState(() => _groups.addAll(r));
    } on Object {
      // The user can still search for the sender.
    }
  }

  Future<void> _loadTypes() async {
    setState(() => _typesError = null);
    try {
      final t = await _api?.types();
      if (!mounted || t == null) return;
      setState(() {
        _types = t;
        _type = t.types.firstOrNull;
        _permission = t.permissions.firstOrNull;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _typesError = e);
    }
  }

  /// Like the website: from two characters on; but waits for a pause in
  /// typing instead of asking on every key.
  void _onSearch(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.length < 2) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _searching = true);
      try {
        final r = await _api?.search(q) ?? const [];
        if (mounted && _search.text.trim() == q) {
          setState(() => _results = r);
        }
      } on Object catch (e) {
        if (mounted) _snack(describeError(AppLocalizations.of(context), e));
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toStep2() async {
    if (_groups.isEmpty) return;
    setState(() {
      _step = 2;
      _loadingDetails = true;
      _details = null;
    });
    try {
      final d = await _api?.details(_groups);
      if (mounted) setState(() => _details = d);
    } on Object catch (e) {
      if (mounted) {
        _snack(describeError(AppLocalizations.of(context), e));
        setState(() => _step = 1);
      }
    } finally {
      if (mounted) setState(() => _loadingDetails = false);
    }
  }

  bool get _canSend {
    final d = _details;
    return !_sending &&
        d != null &&
        d.total > 0 &&
        d.selected > 0 &&
        _type != null &&
        _permission != null &&
        _subject.text.trim().isNotEmpty &&
        _text.text.trim().isNotEmpty;
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    final d = _details!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.messageSendConfirm(d.selected)),
        content: Text(_subject.text.trim()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('compose.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.messageSend),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final src = _source;
      await _api!.send(
        recipients: d,
        subject: _subject.text.trim(),
        text: deltaText(
          _text.text.trim(),
          quoteHeading: switch (_mode) {
            ComposeMode.reply => l10n.messageQuoteReply,
            ComposeMode.forward => l10n.messageQuoteForward,
            ComposeMode.new_ => null,
          },
          quote: src == null || _mode == ComposeMode.new_
              ? const []
              : deltaOps(src.rawText),
        ),
        type: _type!,
        permission: _permission!,
        submissions: [
          for (final f in _forwarded)
            f['kind'] == 'temporary'
                ? {'kind': 'temporary', 'submissionId': f['submissionId']}
                : {
                    'kind': 'forwarded',
                    'sourceMessageId': f['sourceMessageId'],
                    'sourceSubmissionId': f['sourceSubmissionId'],
                  },
        ],
      );
      unawaited(
        ref.read(messagesProvider.notifier).refresh().catchError((_) {}),
      );
      messenger.showSnackBar(SnackBar(content: Text(l10n.messageSentDone)));
      navigator.pop();
    } on SendRefused catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.messageSendRefused(e.code))),
      );
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(l10n, e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (_subject.text.trim().isEmpty && _text.text.trim().isEmpty) {
      return true;
    }
    final l10n = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l10n.messageDiscard),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.messageDiscardYes),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: _subject.text.trim().isEmpty && _text.text.trim().isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _step == 1 ? l10n.messageChooseRecipients : l10n.messageWrite,
          ),
        ),
        body: _step == 1 ? _recipientsStep(l10n) : _writeStep(l10n),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium,
    ),
  );

  Widget _recipientsStep(AppLocalizations l10n) {
    final shown = [
      for (final r in _results)
        if (!_groups.any((g) => sameRecipient(g, r))) r,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        MaxWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _label(l10n.messageSearch),
              TextField(
                key: const Key('compose.search'),
                controller: _search,
                autofocus: _groups.isEmpty,
                decoration: InputDecoration(
                  hintText: l10n.messageSearchHint,
                  border: const OutlineInputBorder(),
                  suffixIcon: _searching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                ),
                onChanged: _onSearch,
              ),
              for (final r in shown)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(recipientName(r)),
                  trailing: TextButton(
                    key: Key('compose.add.${r['type']}.${r['id']}'),
                    onPressed: () => setState(() => _groups.add(r)),
                    child: Text(l10n.messageAdd),
                  ),
                ),
              _label(l10n.messageRecipients),
              if (_groups.isEmpty)
                Text(l10n.messageRecipientsHint)
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in _groups)
                      InputChip(
                        label: Text(recipientName(g)),
                        onDeleted: () => setState(() => _groups.remove(g)),
                        deleteButtonTooltipMessage: l10n.messageRemove,
                      ),
                  ],
                ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('compose.next'),
                onPressed: _groups.isEmpty ? null : _toStep2,
                child: Text(l10n.messageNext),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _writeStep(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final d = _details;
    final types = _types;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        MaxWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _label(l10n.messageRecipients),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final g in _groups) Chip(label: Text(recipientName(g))),
                  TextButton(
                    key: const Key('compose.edit'),
                    onPressed: () => setState(() {
                      _step = 1;
                      _details = null;
                    }),
                    child: Text(l10n.messageEditRecipients),
                  ),
                ],
              ),
              _label(l10n.messageSubject),
              TextField(
                key: const Key('compose.subject'),
                controller: _subject,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
              _label(l10n.messageBody),
              TextField(
                key: const Key('compose.text'),
                controller: _text,
                minLines: 6,
                maxLines: 16,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: l10n.messageBodyHint,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (_mode != ComposeMode.new_ && _source != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _mode == ComposeMode.reply
                        ? l10n.messageQuotedBelow
                        : l10n.messageForwardedBelow,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              _label(l10n.messageAttachments),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('compose.attach'),
                  onPressed: _uploading || _sending ? null : _attach,
                  icon: _uploading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.attach_file),
                  label: Text(l10n.messageAttachFile),
                ),
              ),
              if (_forwarded.isNotEmpty) ...[
                for (final f in _forwarded)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.attach_file),
                    title: Text('${f['originalName']}'),
                    trailing: IconButton(
                      tooltip: l10n.messageRemove,
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(
                        () => _forwarded = [..._forwarded]..remove(f),
                      ),
                    ),
                  ),
              ],
              if (types == null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: _typesError == null
                      ? const LinearProgressIndicator()
                      : Row(
                          children: [
                            Expanded(
                              child: Text(describeError(l10n, _typesError!)),
                            ),
                            TextButton(
                              onPressed: _loadTypes,
                              child: Text(l10n.retry),
                            ),
                          ],
                        ),
                )
              else ...[
                _label(l10n.messageResponseOptions),
                DropdownButtonFormField<Map<String, Object?>>(
                  key: const Key('compose.type'),
                  initialValue: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final t in types.types)
                      DropdownMenuItem(value: t, child: Text(optionName(t))),
                  ],
                  onChanged: (v) => setState(() => _type = v),
                ),
                _label(l10n.messageWhoSeesReplies),
                DropdownButtonFormField<Map<String, Object?>>(
                  key: const Key('compose.permission'),
                  initialValue: _permission,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final p in types.permissions)
                      DropdownMenuItem(value: p, child: Text(optionName(p))),
                  ],
                  onChanged: (v) => setState(() => _permission = v),
                ),
              ],
              if (_loadingDetails)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: LinearProgressIndicator(),
                )
              else if (d != null) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n
                              .messageRecipientDetails(d.selected, d.total)
                              .toUpperCase(),
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => d.selectAll(true)),
                        child: Text(l10n.messageSelectAll),
                      ),
                      TextButton(
                        onPressed: () => setState(() => d.selectAll(false)),
                        child: Text(l10n.messageSelectNone),
                      ),
                    ],
                  ),
                ),
                for (final g in d.groups) ...[
                  if (d.groups.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        recipientName(g),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  for (final p
                      in (g['details'] as List).cast<Map<String, Object?>>())
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(recipientName(p)),
                      value: p['selected'] == true,
                      onChanged: (v) => setState(() => p['selected'] = v),
                    ),
                ],
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const Key('compose.send'),
                onPressed: _canSend ? _send : null,
                icon: _sending
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                label: Text(l10n.messageSend),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
