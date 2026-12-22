import 'dart:convert';
import 'dart:typed_data';

import 'package:dreg_client/core/api/api_transport.dart';
import 'package:dreg_client/core/preferences.dart';
import 'package:dreg_client/features/classbook/materials.dart';
import 'package:dreg_client/features/messages/attachments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'helpers.dart';
import 'm3_pages_test.dart' show FakeFileActions, settleFileIo;

/// Knows only the third download address, like a server we have not seen.
class _PickySchool extends FakeSchool {
  _PickySchool() : super(clock: () => DateTime(2026, 12, 15, 10));

  @override
  Future<Uint8List> download(String path, Map<String, Object?> query) async {
    if (path.startsWith('api/courseContent/') &&
        path != 'api/courseContent/downloadEntry') {
      requests.add('GET $path');
      throw ApiException('404', path: path);
    }
    return super.download(path, query);
  }
}

void main() {
  test('file entries and error pages', () {
    final e = MaterialEntry.fromJson({
      'id': 13,
      'type': 'file',
      'title': 'Formelsammlung',
      'file': '5f2c9a.pdf',
      'originalName': 'Formelsammlung.pdf',
    }, courseId: 7)!;
    expect(
      (e.isFile, e.courseContentId, e.saveName),
      (true, 7, 'Formelsammlung.pdf'),
    );
    expect(materialDownloads(e).first.$2, {'parentId': 7, 'submissionId': 13});
    final link = MaterialEntry.fromJson({
      'id': 14,
      'type': 'link',
      'title': 'Video',
      'link': 'https://example.org',
    }, courseId: 7)!;
    expect((link.isFile, link.url), (false, 'https://example.org'));

    Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));
    expect(looksLikeError(b('<!DOCTYPE html><title>Fehler</title>')), isTrue);
    expect(looksLikeError(b('{"error":"not found"}')), isTrue);
    expect(looksLikeError(Uint8List(0)), isTrue);
    expect(looksLikeError(b('%PDF-1.4 ...')), isFalse);
  });

  testWidgets('material files download, open, and the address is remembered', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final school = _PickySchool();
    final files = FakeFileActions();
    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      transport: (_) => school,
      overrides: [fileActionsProvider.overrideWithValue(files)],
    );
    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login.username')), 'lena');
    await tester.enterText(find.byKey(const Key('login.password')), 'secret');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Materialien').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mathematik'));
    await tester.pumpAndSettle();
    expect(find.text('Formelsammlung'), findsOneWidget);

    school.requests.clear();
    await tester.tap(find.text('Formelsammlung'));
    await settleFileIo(tester);
    expect(files.opened, ['%PDF-']);
    expect(school.requests, [
      'GET api/courseContent/courseContentDownloadEntry',
      'GET api/courseContent/courseContentDownloadEntry',
      'GET api/courseContent/downloadEntry',
    ]);
    final prefs = container.read(sharedPreferencesProvider);
    final key = prefs.getKeys().singleWhere(
      (k) => k.startsWith('materials.downloadVia.'),
    );
    expect(prefs.getInt(key), 2);

    // Saving uses the downloaded copy.
    school.requests.clear();
    await tester.tap(find.byTooltip('Speichern oder teilen'));
    await settleFileIo(tester);
    expect(files.saved, ['Formelsammlung.pdf']);
    expect(school.requests, isEmpty);
  });
}
