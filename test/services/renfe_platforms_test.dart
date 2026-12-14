import 'package:flutter_test/flutter_test.dart';
import 'package:trans/models/journey.dart';
import 'package:trans/services/renfe_platforms.dart';

void main() {
  // Paired Transitous and Renfe observations at Atocha, 14 Dec 2026.
  final now = DateTime.fromMillisecondsSinceEpoch(1797231822000, isUtc: true);
  final step = JourneyStep(
    type: 'ride',
    line: 'C4a',
    instruction: '',
    duration: '',
    departureTime: '08:07',
    arrivalTime: '08:20',
    tripId: '20261214_07:32_es-Cercanías-Renfe_1047L20230C4a',
    startStationId: 'es-Cercanías-Renfe_18000',
    dateTime: DateTime.utc(2026, 12, 14, 7, 7),
  );
  Map<String, dynamic> observation({
    String trip = '1047L20230C4a',
    String stop = '18000',
    String label = 'C4a-20230-PLATF.(7)',
    String status = 'STOPPED_AT',
  }) =>
      {
        'vehicle': {
          'trip': {'tripId': trip},
          'stopId': stop,
          'currentStatus': status,
          'timestamp': '1797231822',
          'vehicle': {'label': label},
        },
      };

  test('matches a live Madrid train at or approaching the boarding stop', () {
    for (final status in ['STOPPED_AT', 'INCOMING_AT']) {
      expect(
          RenfePlatforms.match([observation(status: status)], step, now), '7');
    }
  });

  test('never borrows a track from another stop, trip or ambiguous report', () {
    for (final list in [
      [observation(stop: '17000')],
      [observation(trip: '1047L20231C4a')],
      [observation(status: 'IN_TRANSIT_TO')],
      [observation(label: 'C4a-20230')],
      [observation(), observation(label: 'C4a-20230-PLATF.(2)')],
    ]) {
      expect(RenfePlatforms.match(list, step, now), isNull);
    }
  });

  test('rejects stale observations, cancelled rides and other service days',
      () {
    expect(
        RenfePlatforms.match(
            [observation()], step, now.add(const Duration(seconds: 91))),
        isNull);
    expect(
        RenfePlatforms.match(
            [observation()], step.copyWith(isCancelled: true), now),
        isNull);
    expect(
        RenfePlatforms.match([observation()],
            step.copyWith(dateTime: now.add(const Duration(days: 1))), now),
        isNull);
  });
}
