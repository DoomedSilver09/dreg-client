import 'package:dreg_client/core/api/auth_api.dart';
import 'package:dreg_client/features/auth/accounts.dart';
import 'package:dreg_client/features/auth/session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_school.dart';

void main() {
  group('AuthApi.login', () {
    late FakeSchool school;
    late AuthApi auth;

    setUp(() {
      school = FakeSchool();
      auth = AuthApi(school, origin: 'https://demo.digitalesregister.it');
    });

    test('success loads the user config', () async {
      final r = await auth.login('lena', 'secret');
      expect(r, isA<LoginSuccess>());
      final config = (r as LoginSuccess).config;
      expect(config.userId, 4711);
      expect(config.fullName, 'Lena Muster');
      expect(config.isStudentOrParent, isTrue);
    });

    test('wrong password', () async {
      final r = await auth.login('lena', 'nope');
      expect(r, isA<LoginFailed>());
      expect((r as LoginFailed).message, isNotEmpty);
    });

    test('two-factor: needed, wrong, right', () async {
      expect(await auth.login('tfa', 'secret'), isA<LoginNeedsTwoFactor>());
      final wrong = await auth.login('tfa', 'secret', twoFactorCode: '1');
      expect((wrong as LoginNeedsTwoFactor).wrongCode, isTrue);
      expect(
        await auth.login('tfa', 'secret', twoFactorCode: '123456'),
        isA<LoginSuccess>(),
      );
    });

    test('expired password', () async {
      expect(await auth.login('old', 'secret'), isA<LoginPasswordExpired>());
    });

    test('teacher', () async {
      final r = await auth.login('anna', 'secret') as LoginSuccess;
      expect(r.config.isStudentOrParent, isFalse);
    });
  });

  group('AccountStore', () {
    const a = Account(
      host: 'https://demo.digitalesregister.it',
      username: 'Lena',
      savePassword: true,
    );

    test('saves accounts and passwords in the secret store only', () async {
      final secrets = MemorySecretStore();
      final store = AccountStore(secrets);
      await store.save(a, password: 'secret');
      await store.setActive(a.id);
      expect(await store.load(), hasLength(1));
      expect(await store.password(a), 'secret');
      expect(await store.activeId(), a.id);
      // The account list itself never contains the password.
      expect(
        secrets.values.entries
            .where((e) => e.value.contains('secret'))
            .map((e) => e.key),
        ['password.${a.id}'],
      );
    });

    test('"stay signed in" off removes a saved password', () async {
      final store = AccountStore(MemorySecretStore());
      await store.save(a, password: 'secret');
      await store.save(a.copyWith(savePassword: false), password: 'secret');
      expect(await store.password(a), isNull);
      expect(await store.load(), hasLength(1));
    });

    test('remove forgets account, password and active id', () async {
      final store = AccountStore(MemorySecretStore());
      await store.save(a, password: 'secret');
      await store.setActive(a.id);
      await store.remove(a);
      expect(await store.load(), isEmpty);
      expect(await store.password(a), isNull);
      expect(await store.activeId(), isNull);
    });

    test('same user name with different case is the same account', () {
      const b = Account(
        host: 'https://demo.digitalesregister.it',
        username: 'lena',
      );
      expect(a.id, b.id);
    });

    test('corrupt storage gives an empty list', () async {
      final store = AccountStore(MemorySecretStore({'accounts.v1': '{oops'}));
      expect(await store.load(), isEmpty);
    });
  });

  group('SessionKeeper.shouldExtend', () {
    final now = DateTime(2026, 12, 18, 10);

    test('extends shortly before expiry after user activity', () {
      expect(
        SessionKeeper.shouldExtend(
          now: now,
          expiresAt: now.add(const Duration(seconds: 30)),
          lastInteraction: now.subtract(const Duration(minutes: 1)),
          extendedFor: now.subtract(const Duration(minutes: 4)),
        ),
        isTrue,
      );
    });

    test('lets an idle session expire', () {
      expect(
        SessionKeeper.shouldExtend(
          now: now,
          expiresAt: now.add(const Duration(seconds: 30)),
          lastInteraction: now.subtract(const Duration(minutes: 4)),
          extendedFor: now.subtract(const Duration(minutes: 4)),
        ),
        isFalse,
      );
    });

    test('does not extend early', () {
      expect(
        SessionKeeper.shouldExtend(
          now: now,
          expiresAt: now.add(const Duration(minutes: 3)),
          lastInteraction: now,
          extendedFor: now.subtract(const Duration(minutes: 2)),
        ),
        isFalse,
      );
    });
  });
}
