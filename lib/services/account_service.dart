import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/sample_data.dart';
import '../models/app_settings.dart';
import '../models/task_label.dart';
import '../models/user_account.dart';
import 'storage_service.dart';

// Sign up, log in and log out. The accounts are saved in accounts.json and
// the one that is logged in is saved in session.json, so the user stays
// logged in when the app is opened again. Every account gets its own folder
// for its tasks, events and settings.

// Has a message that is ok to show to the user
class AccountException implements Exception {
  final String message;

  AccountException(this.message);

  @override
  String toString() => message;
}

// The account that is logged in, null on the login screens
final currentUser = ValueNotifier<UserAccount?>(null);

String _normalEmail(String email) => email.trim().toLowerCase();

Future<File> _accountsFile() async =>
    File('${(await getBaseFolder()).path}/accounts.json');

Future<File> _sessionFile() async =>
    File('${(await getBaseFolder()).path}/session.json');

Future<List<UserAccount>> _readAccounts() async {
  final file = await _accountsFile();
  if (!await file.exists()) return [];
  try {
    final list = jsonDecode(await file.readAsString()) as List;
    return list
        .map((item) => UserAccount.fromJson(item as Map<String, dynamic>))
        .toList();
  } catch (e) {
    debugPrint('Could not read the accounts: $e');
    throw AccountException(
        'Could not read the saved accounts. Try again or reinstall the app.');
  }
}

Future<void> _writeAccounts(List<UserAccount> accounts) async {
  final file = await _accountsFile();
  await file.writeAsString(
      jsonEncode(accounts.map((account) => account.toJson()).toList()));
}

// Makes a new account and logs in with it
Future<UserAccount> signUp({
  required String name,
  required String email,
  required String password,
}) async {
  final accounts = await _readAccounts();
  final normalEmail = _normalEmail(email);
  if (accounts.any((account) => account.email == normalEmail)) {
    throw AccountException('There is already an account with this email.');
  }

  final account = UserAccount(
    id: 'user_${DateTime.now().microsecondsSinceEpoch}',
    name: name.trim(),
    email: normalEmail,
    password: password,
  );
  try {
    await _writeAccounts([...accounts, account]);
  } catch (e) {
    debugPrint('Could not save the account: $e');
    throw AccountException('Could not save your account. Try again.');
  }

  await _openAccount(account);
  // the assistant calls the user by the name from the sign up
  await saveSettings(mySettings.value.copyWith(name: account.name));
  return account;
}

Future<UserAccount> logIn({
  required String email,
  required String password,
}) async {
  final accounts = await _readAccounts();
  final normalEmail = _normalEmail(email);
  final matches = accounts.where((account) => account.email == normalEmail);
  if (matches.isEmpty) {
    throw AccountException('There is no account with this email. '
        'Sign up to make one.');
  }
  final account = matches.first;
  if (account.password != password) {
    throw AccountException('Wrong password. Try again.');
  }
  await _openAccount(account);
  return account;
}

Future<void> logOut() async {
  try {
    final file = await _sessionFile();
    if (await file.exists()) await file.delete();
  } catch (e) {
    debugPrint('Could not remove the session: $e');
  }
  currentUser.value = null;
  userFolderName = null;
  _resetData();
}

// Logs in again with the account from last time, if there is one.
// Gives back null if nobody was logged in.
Future<UserAccount?> restoreSession() async {
  try {
    final file = await _sessionFile();
    if (!await file.exists()) return null;
    final id = jsonDecode(await file.readAsString())['user_id'];
    final accounts = await _readAccounts();
    final matches = accounts.where((account) => account.id == id);
    if (matches.isEmpty) return null;
    await _openAccount(matches.first, saveSession: false);
    return matches.first;
  } catch (e) {
    // then the user just has to log in again
    debugPrint('Could not restore the session: $e');
    return null;
  }
}

// Points the storage at the account's folder and loads its data
Future<void> _openAccount(UserAccount account, {bool saveSession = true}) async {
  currentUser.value = account;
  userFolderName = account.id;
  _resetData();
  await loadData();

  if (saveSession) {
    try {
      final file = await _sessionFile();
      await file.writeAsString(jsonEncode({'user_id': account.id}));
    } catch (e) {
      // logging in still works, the user only has to log in next time too
      debugPrint('Could not save the session: $e');
    }
  }
}

// What a new account starts with, so the last user's data is never shown
void _resetData() {
  myTasks
    ..clear()
    ..addAll(sampleTasks());
  myEvents
    ..clear()
    ..addAll(sampleEvents());
  myLabels
    ..clear()
    ..addAll(defaultLabels);
  mySettings.value = const AppSettings();
}
