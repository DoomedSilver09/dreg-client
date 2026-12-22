import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../shell/page_scaffold.dart';

/// The report card as the server sends it: an HTML fragment (docs/API.md →
/// Certificate). Tables become rows of cells; anything else, paragraphs.
class Certificate {
  const Certificate({
    this.headings = const [],
    this.rows = const [],
    this.text = const [],
  });

  final List<String> headings;
  final List<List<String>> rows;
  final List<String> text;

  bool get isEmpty => rows.isEmpty && text.isEmpty;

  static String _plain(String html) => html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static Certificate parse(String html) {
    final clean = html
        .replaceAll(
          RegExp(r'<script[\s\S]*?</script>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<style[\s\S]*?</style>', caseSensitive: false),
          '',
        );
    final headings = [
      for (final m in RegExp(
        r'<h[1-6][^>]*>([\s\S]*?)</h[1-6]>',
        caseSensitive: false,
      ).allMatches(clean))
        if (_plain(m[1]!) case final t when t.isNotEmpty) t,
    ];
    final rows = <List<String>>[];
    for (final tr in RegExp(
      r'<tr[^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    ).allMatches(clean)) {
      final cells = [
        for (final td in RegExp(
          r'<t[dh][^>]*>([\s\S]*?)</t[dh]>',
          caseSensitive: false,
        ).allMatches(tr[1]!))
          _plain(td[1]!),
      ];
      if (cells.any((c) => c.isNotEmpty)) rows.add(cells);
    }
    final rest = clean
        .replaceAll(
          RegExp(r'<table[\s\S]*?</table>', caseSensitive: false),
          ' ',
        )
        .replaceAll(
          RegExp(r'<h[1-6][^>]*>[\s\S]*?</h[1-6]>', caseSensitive: false),
          ' ',
        );
    final text = [
      for (final p in rest.split(
        RegExp(r'<(?:p|div|br)[^>]*>', caseSensitive: false),
      ))
        if (_plain(p) case final t when t.isNotEmpty) t,
    ];
    return Certificate(headings: headings, rows: rows, text: text);
  }
}

final certificateProvider = FutureProvider<Certificate>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null) return const Certificate();
  return Certificate.parse(
    await session.transport.getText('student/certificate'),
  );
});

class CertificatePage extends ConsumerWidget {
  const CertificatePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PageScaffold(
      title: l10n.navCertificate,
      body: AsyncBody(
        value: ref.watch(certificateProvider),
        onRetry: () => ref.invalidate(certificateProvider),
        data: (c) => RefreshIndicator(
          onRefresh: () => ref.refresh(certificateProvider.future),
          child: _Body(certificate: c),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.certificate});

  final Certificate certificate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = certificate;
    if (c.isEmpty) {
      return ListView(
        children: [
          SizedBox(
            height: 260,
            child: EmptyView(
              icon: Icons.workspace_premium_outlined,
              text: l10n.certificateEmpty,
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final h in c.headings)
          MaxWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                h,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        if (c.rows.isNotEmpty)
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                children: [
                  for (final r in c.rows)
                    ListTile(
                      title: Text(r.first),
                      subtitle: r.length > 2
                          ? Text(
                              r
                                  .sublist(1, r.length - 1)
                                  .where((x) => x.isNotEmpty)
                                  .join(' · '),
                            )
                          : null,
                      trailing: r.length > 1
                          ? Text(
                              r.last,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ),
        for (final t in c.text)
          MaxWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(t),
            ),
          ),
      ],
    );
  }
}
