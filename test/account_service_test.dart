import 'dart:io';

import 'package:chrono/data/sample_data.dart';
import 'package:chrono/models/app_settings.dart';
import 'package:chrono/models/task.dart';
import 'package:chrono/services/account_service.dart';
import 'package:chrono/services/storage_service.dart';
import 'package:chrono/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('chrono_accounts');
    storageFolder = folder;
  });

  tearDown(() async {
    await logOut();
    storageFolder = null;
    folder.deleteSync(recursive: true);
  });

  Future<void> signUpAnna() => signUp(
        name: ' Anna ',
        email: 'Anna@Test.com',
        password: 'secret1',
      );

  test('signing up logs in and sets the name for the assistant', () async {
    await signUpAnna();
    expect(currentUser.value!.name, 'Anna');
    expect(currentUser.value!.email, 'anna@test.com');
    expect(mySettings.value.name, 'Anna');
  });

  test('the same email can not sign up twice', () async {
    await signUpAnna();
    await logOut();
    expect(
      () => signUp(name: 'Other', email: 'anna@test.COM', password: 'secret2'),
      throwsA(isA<AccountException>()),
    );
  });

  test('log in works with the right password only', () async {
    await signUpAnna();
    await logOut();
    expect(currentUser.value, isNull);

    await expectLater(
      logIn(email: 'anna@test.com', password: 'wrong'),
      throwsA(isA<AccountException>()
          .having((e) => e.message, 'message', contains('Wrong password'))),
    );
    await expectLater(
      logIn(email: 'nobody@test.com', password: 'secret1'),
      throwsA(isA<AccountException>()
          .having((e) => e.message, 'message', contains('no account'))),
    );

    await logIn(email: ' ANNA@test.com ', password: 'secret1');
    expect(currentUser.value!.name, 'Anna');
  });

  test('the login is remembered until logging out', () async {
    await signUpAnna();
    currentUser.value = null;

    final user = await restoreSession();
    expect(user!.email, 'anna@test.com');

    await logOut();
    expect(await restoreSession(), isNull);
  });

  test('every account has its own tasks and settings', () async {
    await signUpAnna();
    myTasks
      ..clear()
      ..add(Task(title: 'Anna task', minutes: 30));
    await saveData();
    await logOut();

    await signUp(name: 'Ben', email: 'ben@test.com', password: 'secret2');
    expect(myTasks.length, sampleTasks().length);
    expect(mySettings.value.name, 'Ben');
    await logOut();

    await logIn(email: 'anna@test.com', password: 'secret1');
    expect(myTasks.single.title, 'Anna task');
    expect(mySettings.value.name, 'Anna');
  });

  test('logging out resets the data in memory', () async {
    await signUpAnna();
    myTasks.clear();
    await logOut();
    expect(myTasks.length, sampleTasks().length);
    expect(mySettings.value.name, const AppSettings().name);
  });

  test('a broken accounts file gives a message instead of a crash', () async {
    File('${folder.path}/accounts.json').writeAsStringSync('not json');
    await expectLater(
      logIn(email: 'anna@test.com', password: 'secret1'),
      throwsA(isA<AccountException>()),
    );
    expect(await restoreSession(), isNull);
  });

  test('field checks', () {
    expect(checkName('  '), isNotNull);
    expect(checkName('a' * (maxNameLength + 1)), isNotNull);
    expect(checkName('Anna'), isNull);
    expect(checkEmail('anna'), isNotNull);
    expect(checkEmail('anna@test'), isNotNull);
    expect(checkEmail('anna@test.com'), isNull);
    expect(checkNewPassword('12345'), isNotNull);
    expect(checkNewPassword('123456'), isNull);
  });
}
