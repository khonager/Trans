import 'package:flutter_test/flutter_test.dart';
import 'package:trans/models/journey.dart';
import 'package:trans/services/boarding_platforms.dart';

void main() {
  final ride = JourneyStep(
    type: 'ride',
    line: 'RE2',
    tripId: 'trip-1',
    startStationId: 'boarding',
    instruction: 'Ride',
    duration: '20 min',
    departureTime: '11:42',
    arrivalTime: '12:02',
    plannedDeparture: DateTime(2026, 12, 14, 11, 42),
  );

  test('retains the platform through delay, empty response and tab switch', () {
    final platforms = BoardingPlatforms(() {});
    platforms.watch([ride.copyWith(platform: '1')]);
    platforms.pause();
    final delayed = ride.copyWith(
      dateTime: DateTime(2026, 12, 14, 11, 44),
      platform: '  ',
    );
    platforms.watch([delayed]);
    expect(platforms.display(delayed).platform, '1');
    platforms.watch([ride.copyWith(platform: '2')]);
    platforms.watch([ride]);
    expect(platforms.display(ride).platform, '2');
  });

  test(
      'never carries tracks across stations, trips, departures or cancellation',
      () {
    final platforms = BoardingPlatforms(() {});
    platforms.watch([ride.copyWith(platform: '1')]);
    for (final other in [
      ride.copyWith(startStationId: 'elsewhere'),
      ride.copyWith(tripId: 'trip-2'),
      ride.copyWith(plannedDeparture: DateTime(2026, 12, 15, 11, 42)),
    ]) {
      expect(platforms.display(other).platform, isNull);
    }
    platforms.watch([ride.copyWith(isCancelled: true)]);
    expect(platforms.display(ride).platform, isNull);
  });
}
