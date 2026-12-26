import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trans/config/app_theme.dart';
import 'package:trans/l10n/app_localizations.dart';
import 'package:trans/screens/tabs/settings_tab.dart';
import 'package:trans/services/stop_cue.dart';
import 'package:trans/services/wake_alarm_settings.dart';
import 'package:trans/widgets/stop_cue_practice.dart';

Future<void> openSettings(WidgetTester tester) async {
  PackageInfo.setMockInitialValues(
      appName: 'Trans',
      packageName: 'trans.test',
      version: '1',
      buildNumber: '1',
      buildSignature: '');
  await tester.binding.setSurfaceSize(const Size(430, 840));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    theme: createTheme(Colors.blue, Brightness.light),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
        body: SettingsTab(
      isDarkMode: false,
      onThemeChanged: (_) {},
      useSystemTheme: false,
      onSystemSyncChanged: (_) {},
      onlyNahverkehr: false,
      onNahverkehrChanged: (_) {},
      signalLevel: 0,
      onSignalLevelChanged: (_) async {},
      onColorChanged: (_) async {},
      currentColor: Colors.blue,
      showTrainNumbers: false,
      onShowTrainNumbersChanged: (_) {},
      alwaysWakeMe: false,
      onAlwaysWakeMeChanged: (_) {},
      locale: const Locale('en'),
      onLocaleChanged: (_) {},
    )),
  ));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Practice stop cues'), 350,
      scrollable: find.byType(Scrollable).first);
  await Scrollable.ensureVisible(
      tester.element(find.text('Practice stop cues')),
      alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  const motor = MethodChannel('de.khonager.trans/stop_cues');
  final calls = <MethodCall>[];
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    calls.clear();
    SharedPreferences.setMockInitialValues({
      'vibration_pattern': 'heartbeat',
      'vibration_intensity': 125,
      'alarm_stops_before': 2,
      WakeAlarmSettings.soundPreferenceKey: 'tram_bell',
      WakeAlarmSettings.leaveVibrationEnabledPreferenceKey: false,
    });
    messenger.setMockMethodCallHandler(motor, (call) async {
      calls.add(call);
      return call.method == 'play' ? 'amplitude' : null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(motor, null));

  testWidgets(
      'Settings opt-in persists separately, quiz is blind, replayable and local',
      (tester) async {
    await openSettings(tester);
    final prefs = await SharedPreferences.getInstance();
    final toggle = find.widgetWithText(SwitchListTile, 'Stop cues');
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.tap(find.text('Stop cues'));
    await tester.pumpAndSettle();
    await prefs.reload();
    expect(prefs.getBool(StopCue.preferenceKey), isTrue);
    expect(prefs.getString('vibration_pattern'), 'heartbeat');
    expect(prefs.getInt('vibration_intensity'), 125);
    expect(prefs.getInt('alarm_stops_before'), 2);
    expect(prefs.getString(WakeAlarmSettings.soundPreferenceKey), 'tram_bell');
    expect(prefs.getBool(WakeAlarmSettings.leaveVibrationEnabledPreferenceKey),
        isFalse);
    final keys = prefs.getKeys();
    await tester.tap(find.text('Practice stop cues'));
    await tester.pumpAndSettle();
    expect(find.byType(StopCuePractice), findsOneWidget);
    await tester.tap(find.text(StopCue.arrival.label(false)));
    await tester.pump();
    expect(calls.single.arguments['levels'], StopCue.arrival.amplitudes(125));
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'cancel');
    await tester.tap(find.text('Start blind quiz'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();
    final pattern = calls.last.arguments['pattern'] as List;
    final answer =
        StopCue.values.singleWhere((c) => c.timing.length == pattern.length);
    for (final cue in StopCue.values) {
      expect(find.text(cue.label(false)), findsOneWidget);
      expect(find.text(cue.hint(false)), findsNothing);
    }
    await tester.tap(find.text('Replay'));
    await tester.pump();
    expect(calls.last.arguments['pattern'], pattern);
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();
    await tester.tap(find.text(answer.label(false)));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 / 1'), findsOneWidget);
    await tester.tap(find.text('Next round'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(calls.last.method, 'cancel');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Start blind quiz'), findsOneWidget);
    Navigator.of(tester.element(find.byType(StopCuePractice))).pop();
    await tester.pumpAndSettle();
    expect(prefs.getKeys(), keys);
    await tester.pumpWidget(const SizedBox.shrink());
    await openSettings(tester);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.tap(find.text('Stop cues'));
    await tester.pumpAndSettle();
    expect(prefs.getBool(StopCue.preferenceKey), isFalse);
  });

  testWidgets('wake vibration disabled blocks previews', (tester) async {
    SharedPreferences.setMockInitialValues(
        {WakeAlarmSettings.wakeVibrationEnabledPreferenceKey: false});
    await openSettings(tester);
    expect(
        tester
            .widget<ListTile>(
                find.widgetWithText(ListTile, 'Practice stop cues'))
            .enabled,
        isFalse);
    expect(calls, isEmpty);
  });

  testWidgets('narrow German practice reports a missing motor and no score',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    messenger.setMockMethodCallHandler(motor, (call) async => null);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      theme: createTheme(Colors.blue, Brightness.dark),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(
          body: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: StopCuePractice(intensity: 125),
      )),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Blindtest starten'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blindtest starten'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Keine Vibration'), findsOneWidget);
    expect(find.textContaining('/ 1'), findsNothing);
  });
}
