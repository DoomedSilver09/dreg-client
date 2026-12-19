import 'dart:convert';
import 'dart:io';

/// Reads a fixture from `test/fixtures/` (tests run from the package root).
///
/// Synchronous read on purpose: real async file I/O never completes inside
/// `testWidgets`' fake-async zone.
Future<String> loadFixture(String name) async =>
    File('test/fixtures/$name').readAsStringSync();

/// [loadFixture], decoded.
Future<Object?> loadJsonFixture(String name) async =>
    jsonDecode(await loadFixture(name));
