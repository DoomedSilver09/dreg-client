import 'package:dreg_client/core/school_host.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tfobz = 'https://tfobz.digitalesregister.it';

  test('accepts the usual ways of typing a school', () {
    for (final input in [
      'tfobz',
      ' TFOBZ ',
      'tfobz.digitalesregister.it',
      'https://tfobz.digitalesregister.it',
      'https://tfobz.digitalesregister.it/v2/login',
      'tfobz.digitalesregister.it/v2/',
    ]) {
      expect(parseSchoolHost(input).origin, tfobz, reason: input);
    }
  });

  test('demo school', () {
    expect(parseSchoolHost('Demo').origin, SchoolHost.demo);
    expect(SchoolHost.isDemo(SchoolHost.demo), isTrue);
  });

  test('rejects empty, insecure and foreign hosts', () {
    expect(parseSchoolHost('  ').error, SchoolHostError.empty);
    expect(
      parseSchoolHost('http://tfobz.digitalesregister.it').error,
      SchoolHostError.insecure,
    );
    expect(
      parseSchoolHost('https://evil.example.com').error,
      SchoolHostError.notDigitalesRegister,
    );
    expect(
      parseSchoolHost('tfobz.digitalesregister.it.evil.com').error,
      SchoolHostError.notDigitalesRegister,
    );
    expect(
      parseSchoolHost('https://user:pw@tfobz.digitalesregister.it').error,
      SchoolHostError.invalid,
    );
    expect(parseSchoolHost('not a host').error, SchoolHostError.invalid);
  });

  test('custom hosts only when explicitly allowed, and still HTTPS only', () {
    expect(
      parseSchoolHost('register.example.org', allowCustom: true).origin,
      'https://register.example.org',
    );
    expect(
      parseSchoolHost(
        'https://register.example.org:8443/x',
        allowCustom: true,
      ).origin,
      'https://register.example.org:8443',
    );
    expect(
      parseSchoolHost('http://register.example.org', allowCustom: true).error,
      SchoolHostError.insecure,
    );
  });

  test('short names', () {
    expect(SchoolHost.shortName(tfobz), 'tfobz');
    expect(SchoolHost.shortName(SchoolHost.demo), 'Demo');
    expect(
      SchoolHost.shortName('https://register.example.org'),
      'register.example.org',
    );
  });
}
