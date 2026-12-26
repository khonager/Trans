import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trans/models/journey.dart';
import 'package:trans/services/notification_manager.dart';
import 'package:trans/services/stop_cue.dart';
import 'package:trans/services/stop_cue_player.dart';
import 'package:trans/services/wake_alarm_settings.dart';

Map<String, dynamic> stop(int n) => {
      'stop': {
        'location': {'latitude': n, 'longitude': n + 10},
      },
    };

JourneyStep ride(List<dynamic> stops, {double? end = 5}) => JourneyStep(
      type: 'ride',
      line: '',
      instruction: '',
      duration: '',
      departureTime: '',
      arrivalTime: '',
      isWakeAlarmOn: true,
      startLat: 0,
      startLng: 10,
      endLat: end,
      endLng: 15,
      stopovers: stops,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('binary cues stay distinct at 20 ms resolution with 40 ms jitter', () {
    final signals = <List<bool>>[];
    final counts = <int>{};
    for (final cue in StopCue.values) {
      final times = cue.timing;
      expect(times.first, 0);
      expect(times.length.isEven, isTrue);
      expect(times.skip(1), everyElement(greaterThanOrEqualTo(140)));
      expect(times.reduce((a, b) => a + b), lessThan(1600));
      expect(counts.add(times.length ~/ 2), isTrue);
      for (final intensity in [-1, 1, 128, 255, 512]) {
        final levels = cue.amplitudes(intensity);
        expect(levels, hasLength(times.length ~/ 2));
        expect(
            levels, everyElement(inInclusiveRange(1, intensity.clamp(1, 255))));
      }
      final signal = [
        for (int i = 0; i < times.length; i++)
          ...List.filled((times[i] / 20).round(), i.isOdd),
      ];
      bool on(List<bool> s, int i) => i >= 0 && i < s.length && s[i];
      for (final prior in signals) {
        for (int lag = -2; lag <= 2; lag++) {
          int different = 0;
          for (int i = -2; i < 82; i++) {
            if (on(signal, i) != on(prior, i + lag)) different++;
          }
          expect(different, greaterThanOrEqualTo(24));
        }
      }
      signals.add(signal);
    }
    expect(counts, {1, 2, 3, 4});
    expect(StopCue.arrival.amplitudes(100), [80, 90, 100]);
  });

  test('0–3 stops resolve target, previous segment and truthful cue together',
      () {
    final step = ride([stop(1), stop(2), stop(3)]);
    for (final (offset, target, previous, cue) in [
      (0, 5, 3, StopCue.arrival),
      (1, 3, 2, StopCue.oneBefore),
      (2, 2, 1, StopCue.early),
      (3, 1, 0, StopCue.early),
    ]) {
      final result = wakeTargetFor(step, offset)!;
      expect(result.latitude, target);
      expect(result.originLat, previous);
      expect(result.cue, cue);
    }
  });

  test(
      'refresh, partial ride, missing stops and explicit target take precedence',
      () {
    final step = ride([stop(1), stop(2), stop(3)]);
    final fresh = step.copyWith(stopovers: [stop(3), stop(2)]);
    expect(wakeTargetFor(fresh, 1)!.latitude, 2);
    expect(wakeTargetFor(fresh, 1)!.originLat, 3);
    for (final partial in [
      fresh,
      ride([]),
      ride([null]),
      ride([stop(5)])
    ]) {
      final target = wakeTargetFor(partial, 3)!;
      expect(target.latitude, 5);
      expect(target.cue, StopCue.arrival);
    }
    expect(wakeTargetFor(ride([stop(5)]), 1)!.cue, StopCue.arrival);
    expect(wakeTargetFor(ride([{}]), 1)!.cue, StopCue.arrival);
    expect(wakeTargetFor(ride([], end: null), 0), isNull);
    final selected = fresh.copyWith(
        alarmTargetLat: 4,
        alarmTargetLng: 14,
        alarmTargetOriginLat: 3,
        alarmTargetOriginLng: 13);
    final custom = wakeTargetFor(selected, 1)!;
    expect((custom.latitude, custom.originLng, custom.cue),
        (4.0, 13.0, StopCue.selected));
  });

  test('iOS only requests pulse timing while in the foreground', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    const bridge = MethodChannel('de.khonager.trans/ios_haptics');
    const notices = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    final shown = <MethodCall>[];
    messenger.setMockMethodCallHandler(bridge, (call) async {
      calls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(notices, (call) async {
      shown.add(call);
      return null;
    });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(bridge, null);
      messenger.setMockMethodCallHandler(notices, null);
    });
    for (final foreground in [false, true]) {
      await NotificationManager.showStopCue(
          cue: StopCue.selected,
          foreground: foreground,
          vibrationEnabled: true,
          intensity: 95,
          soundId: WakeAlarmSettings.defaultSoundId,
          soundEnabled: true,
          german: true);
      if (!foreground) expect(calls, isEmpty);
    }
    expect(calls.single.arguments['pattern'], StopCue.selected.timing);
    expect(shown.map((call) => call.method), ['show', 'show']);
    expect(shown.first.arguments['body'], StopCue.selected.label(true));
    expect(shown.first.arguments['platformSpecifics']['sound'],
        'station_chime.wav');
  });

  group('real notification plugin with fake Android host', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    const motor = MethodChannel('de.khonager.trans/stop_cues');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<MethodCall> notifications;
    late List<MethodCall> haptics;
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      notifications = [];
      haptics = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        notifications.add(call);
        return null;
      });
      messenger.setMockMethodCallHandler(motor, (call) async {
        haptics.add(call);
        return 'envelope';
      });
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(motor, null);
      debugDefaultTargetPlatformOverride = null;
    });

    Future<void> trigger(
            {bool foreground = true,
            bool vibration = true,
            bool sound = true}) =>
        NotificationManager.showStopCue(
            cue: StopCue.arrival,
            foreground: foreground,
            vibrationEnabled: vibration,
            intensity: 100,
            soundId: 'tram_bell',
            soundEnabled: sound,
            german: false);

    Map details() {
      final call = notifications.single;
      expect(call.method, 'show');
      expect(call.arguments['id'], 0);
      expect(call.arguments['body'], StopCue.arrival.label(false));
      return call.arguments['platformSpecifics'] as Map;
    }

    test(
        'foreground haptics and one sound/visual notification never double buzz',
        () async {
      final owner = Object();
      await StopCuePlayer.play(StopCue.selected, 55, previewOwner: owner);
      haptics.clear();
      await trigger();
      await StopCuePlayer.stopPreview(owner);
      expect(haptics.single.arguments['pattern'], StopCue.arrival.timing);
      expect(haptics.single.arguments['levels'], [80, 90, 100]);
      expect(details()['enableVibration'], isFalse);
      expect(details()['vibrationPattern'], isNull);
      expect(details()['playSound'], isTrue);
      expect(details()['fullScreenIntent'], isTrue);
    });

    test('background OS owns timing, without a direct motor call', () async {
      await trigger(foreground: false);
      expect(haptics, isEmpty);
      expect(details()['vibrationPattern'], StopCue.arrival.timing);
      expect(details()['enableVibration'], isTrue);
      expect(details()['playSound'], isTrue);
    });

    test('vibration and sound opt-outs are independent', () async {
      await trigger(vibration: false, sound: false);
      expect(haptics, isEmpty);
      expect(details()['enableVibration'], isFalse);
      expect(details()['playSound'], isFalse);
      notifications.clear();
      await trigger(sound: false);
      expect(haptics, hasLength(1));
      expect(details()['playSound'], isFalse);
    });

    test('denied motor falls back to one OS notification and no retry',
        () async {
      messenger.setMockMethodCallHandler(
          motor, (call) async => throw PlatformException(code: 'denied'));
      await trigger();
      expect(details()['vibrationPattern'], StopCue.arrival.timing);
    });

    test('denied notifications do not throw or repeat the foreground cue',
        () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        notifications.add(call);
        throw PlatformException(code: 'denied');
      });
      await trigger();
      expect(haptics, hasLength(1));
      expect(notifications, hasLength(1));
    });

    test('immutable channel IDs split cues and sounds, keeping legacy intact',
        () {
      String id(StopCue? cue, {bool sound = true}) =>
          NotificationManager.buildWakeAlarmAndroidDetails(
                  cue: cue,
                  vibrationPattern: cue?.timing ?? [0, 500],
                  soundId: WakeAlarmSettings.defaultSoundId,
                  soundEnabled: sound)
              .channelId;
      expect(id(null), NotificationManager.wakeAlarmChannelId);
      expect({
        for (final cue in StopCue.values) ...[id(cue), id(cue, sound: false)]
      }, hasLength(8));
      expect(id(StopCue.arrival), isNot(id(null)));
    });
  });
}
