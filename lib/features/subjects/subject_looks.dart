import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account_key.dart';
import '../../core/preferences.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session.dart';

/// The user's own colour, short name and "focus" mark for a subject. Only
/// on this device, per account, keyed by the subject's name; never sent.
class SubjectLook {
  const SubjectLook({this.color, this.short, this.focus = false});

  final int? color;
  final String? short;

  /// Shown first and given more study days in the study plan.
  final bool focus;

  bool get isEmpty => color == null && short == null && !focus;

  Map<String, Object?> toJson() => {
    if (color != null) 'c': color,
    if (short != null) 's': short,
    if (focus) 'f': true,
  };

  static SubjectLook fromJson(Object? j) {
    if (j is! Map) return const SubjectLook();
    final c = j['c'], s = j['s'];
    return SubjectLook(
      color: c is int ? c : null,
      short: s is String && s.trim().isNotEmpty ? s.trim() : null,
      focus: j['f'] == true,
    );
  }

  static const palette = [
    0xFFE53935,
    0xFFFB8C00,
    0xFFFDD835,
    0xFF7CB342,
    0xFF00897B,
    0xFF039BE5,
    0xFF3949AB,
    0xFF8E24AA,
    0xFFD81B60,
    0xFF6D4C41,
    0xFF546E7A,
    0xFF00ACC1,
  ];
}

/// "Mathematik" → "MAT"; the user's short name wins.
String subjectShort(String name, SubjectLook? look) {
  if (look?.short case final s?) return s;
  final letters = name.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
  if (letters.isEmpty) return '?';
  return letters
      .substring(0, letters.length < 3 ? letters.length : 3)
      .toUpperCase();
}

class SubjectLooksController extends Notifier<Map<String, SubjectLook>> {
  String? get _key {
    final id = ref.read(sessionProvider)?.account.id;
    return id == null ? null : 'subjects.looks.${accountKey(id)}';
  }

  @override
  Map<String, SubjectLook> build() {
    ref.watch(sessionProvider.select((s) => s?.account.id));
    final key = _key;
    final raw = key == null
        ? null
        : ref.read(sharedPreferencesProvider).getString(key);
    if (raw == null) return const {};
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const {};
      return {
        for (final e in m.entries) '${e.key}': SubjectLook.fromJson(e.value),
      };
    } on FormatException {
      return const {};
    }
  }

  Future<void> set(String subject, SubjectLook look) async {
    final next = {...state};
    if (look.isEmpty) {
      next.remove(subject);
    } else {
      next[subject] = look;
    }
    state = next;
    final key = _key;
    if (key == null) return;
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          key,
          jsonEncode({for (final e in next.entries) e.key: e.value.toJson()}),
        );
  }
}

final subjectLooksProvider =
    NotifierProvider<SubjectLooksController, Map<String, SubjectLook>>(
      SubjectLooksController.new,
    );

/// Coloured circle with the subject's short name.
class SubjectAvatar extends ConsumerWidget {
  const SubjectAvatar({super.key, required this.subject, this.radius = 20});

  final String subject;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(subjectLooksProvider)[subject];
    final scheme = Theme.of(context).colorScheme;
    final bg = look?.color == null
        ? scheme.secondaryContainer
        : Color(look!.color!);
    final fg = look?.color == null
        ? scheme.onSecondaryContainer
        : (ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
              ? Colors.white
              : Colors.black);
    return CircleAvatar(
      radius: radius,
      backgroundColor: bg,
      child: Text(
        subjectShort(subject, look),
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: fg, fontWeight: FontWeight.w800),
        maxLines: 1,
      ),
    );
  }
}

Future<void> editSubjectLook(
  BuildContext context,
  WidgetRef ref,
  String subject,
) async {
  final current =
      ref.read(subjectLooksProvider)[subject] ?? const SubjectLook();
  final result = await showDialog<SubjectLook>(
    context: context,
    builder: (_) => _LookDialog(subject: subject, look: current),
  );
  if (result != null && context.mounted) {
    await ref.read(subjectLooksProvider.notifier).set(subject, result);
  }
}

class _LookDialog extends StatefulWidget {
  const _LookDialog({required this.subject, required this.look});

  final String subject;
  final SubjectLook look;

  @override
  State<_LookDialog> createState() => _LookDialogState();
}

class _LookDialogState extends State<_LookDialog> {
  late final _short = TextEditingController(text: widget.look.short ?? '');
  late int? _color = widget.look.color;
  late bool _focus = widget.look.focus;

  @override
  void dispose() {
    _short.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    Widget swatch(int? c) {
      final selected = _color == c;
      return InkResponse(
        key: Key('look.color.${c ?? 'none'}'),
        onTap: () => setState(() => _color = c),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c == null ? scheme.secondaryContainer : Color(c),
            border: Border.all(
              color: selected ? scheme.onSurface : Colors.transparent,
              width: 3,
            ),
          ),
          child: c == null
              ? const Icon(Icons.format_color_reset, size: 18)
              : null,
        ),
      );
    }

    return AlertDialog(
      title: Text(widget.subject),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('look.short'),
              controller: _short,
              maxLength: 4,
              decoration: InputDecoration(
                labelText: l10n.subjectShort,
                hintText: subjectShort(widget.subject, null),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.subjectColor,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                swatch(null),
                for (final c in SubjectLook.palette) swatch(c),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('look.focus'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.subjectFocus),
              subtitle: Text(l10n.subjectFocusSubtitle),
              value: _focus,
              onChanged: (v) => setState(() => _focus = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('look.save'),
          onPressed: () => Navigator.of(context).pop(
            SubjectLook(
              color: _color,
              short: _short.text.trim().isEmpty ? null : _short.text.trim(),
              focus: _focus,
            ),
          ),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
