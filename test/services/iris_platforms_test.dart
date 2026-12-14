import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trans/services/transport_api.dart';

void main() {
  setUp(TransportApi.clearCache);
  tearDown(TransportApi.clearCache);

  const plan = '''<timetable station="Rüsselsheim">
    <s id="east"><dp pt="2612140946" pp="2" l="S8" ppth="Raunheim|Offenbach(Main)Ost"/></s>
    <s id="west"><dp pt="2612140942" pp="1" l="S8" ppth="Rüsselsheim Opelwerk|Wiesbaden Hbf"/></s>
  </timetable>''';

  Future<String?> track(String changes,
      {String direction = 'Wiesbaden Hauptbahnhof'}) {
    return http.runWithClient(
      () => TransportApi.suburbanBoardingTrack(
        stopId: 'de-DELFI_de:06433:4912',
        station: 'Rüsselsheim Bahnhof',
        line: 'S8',
        direction: direction,
        departure: DateTime(2026, 12, 14, 9, 42),
      ),
      () => MockClient((req) async {
        if (req.url.path == '/iris-tts/timetable/plan/8005220/261214/09') {
          return http.Response(plan, 200,
              headers: {'content-type': 'application/xml; charset=utf-8'});
        }
        if (req.url.path == '/iris-tts/timetable/fchg/8005220') {
          return http.Response(
              '<timetable eva="8005220">$changes</timetable>', 200);
        }
        return http.Response('', 404);
      }),
    );
  }

  test('matches the scheduled S8 even if delayed past the opposite train',
      () async {
    expect(await track('<s id="west"><dp ct="2612140948"/></s>'), '1');
    expect(await track('', direction: 'Offenbach(Main)Ost'), isNull);
  });
  test('only applies changes to the same departure', () async {
    expect(
        await track(
            '<s id="east"><dp cp="4"/></s><s id="west"><dp cp="3"/></s>'),
        '3');
  });
  test('withholds the track for a cancelled departure', () async {
    expect(await track('<s id="west"><dp cs="c"/></s>'), isNull);
  });
  test('DB cannot substitute the 09:46 S8 when 09:42 is missing', () {
    expect(
        TransportApi.matchPlatformFromBahnBoardEventsForTesting([
          {
            'zeit': '2026-12-14T09:46:00',
            'gleis': '2',
            'terminus': 'Offenbach(Main)Ost',
            'verkehrmittel': {'mittelText': 'S8'},
          },
        ], leg: {
          'line': {'name': 'S8'},
          'direction': 'Wiesbaden Hauptbahnhof',
        }, expectedTime: DateTime(2026, 12, 14, 9, 42)),
        isNull);
  });
}
