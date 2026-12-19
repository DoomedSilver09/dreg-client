import 'dart:convert';

/// A short stand-in for an account id (host + user name) in preference
/// keys, database rows and folder names, so the user name never shows up
/// there. FNV-1a, 32 bit.
String accountKey(String accountId) {
  var h = 0x811c9dc5;
  for (final c in utf8.encode(accountId)) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16);
}
