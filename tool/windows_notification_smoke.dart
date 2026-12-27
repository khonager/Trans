// Separate CI-native entrypoint. This is not the shipped Trans app.
// Runs the actual WinRT plugin on a disposable Windows runner without login.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:trans/services/notification_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final resultPath = Platform.environment['TRANS_NATIVE_SMOKE_RESULT'];
  if (!Platform.isWindows || resultPath == null || resultPath.isEmpty) {
    exit(2);
  }
  try {
    await NotificationManager.init().timeout(const Duration(seconds: 30));
    if (!NotificationManager.windowsNotificationsReady) {
      throw StateError('WinRT notification initialization did not succeed');
    }
    File(resultPath).writeAsStringSync('PASS: native Windows notification init');
    runApp(const MaterialApp(
      home: Scaffold(body: Center(child: Text('Native Windows QA'))),
    ));
  } catch (error) {
    // No credentials, account state or error payload in the marker file.
    File(resultPath).writeAsStringSync('FAIL: ${error.runtimeType}');
    exit(3);
  }
}
