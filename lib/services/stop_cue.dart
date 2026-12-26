import '../models/journey.dart';

/// Alternating rest/on times in milliseconds. Identification must survive
/// binary motors, so every cue has a unique pulse count and spacing.
enum StopCue {
  early([0, 170, 480, 170], [75, 75]),
  oneBefore([0, 620], [95]),
  arrival([0, 260, 140, 260, 140, 380], [80, 90, 100]),
  selected([0, 140, 160, 140, 480, 140, 160, 140], [85, 100, 85, 100]);

  const StopCue(this.timing, this._strength);
  final List<int> timing;
  final List<int> _strength;

  static const preferenceKey = 'wake_stop_cues_v1';

  List<int> amplitudes(int intensity) => [
        for (final strength in _strength)
          (intensity.clamp(1, 255) * strength / 100).round().clamp(1, 255),
      ];

  String label(bool german) => switch (this) {
        early => german ? '2–3 Halte vorher' : '2–3 stops before',
        oneBefore => german ? '1 Halt vorher' : '1 stop before',
        arrival => german ? 'Ausstieg naht' : 'Approaching your stop',
        selected => german ? 'Gewählter Zwischenhalt' : 'Selected stop',
      };

  String hint(bool german) => switch (this) {
        early => german ? 'Zwei mit langer Pause' : 'Two spaced taps',
        oneBefore => german ? 'Ein langer Impuls' : 'One long buzz',
        arrival => german ? 'Drei kräftige Impulse' : 'Three strong pulses',
        selected => german ? 'Zwei schnelle Paare' : 'Two quick pairs',
      };

  static StopCue forOffset(int stopsBefore) => switch (stopsBefore) {
        0 => arrival,
        1 => oneBefore,
        _ => early,
      };
}

/// Resolve the existing alarm target and its cue together from the current
/// step. Partial and refreshed journeys may have a different stop list.
typedef WakeTarget = ({
  double latitude,
  double longitude,
  double? originLat,
  double? originLng,
  StopCue cue,
});

(double?, double?) _coordinates(dynamic entry) {
  if (entry is! Map) return (null, null);
  final stop = entry['stop'];
  if (stop is! Map) return (null, null);
  final location = stop['location'];
  if (location is! Map) return (null, null);
  double? number(dynamic value) => value is num ? value.toDouble() : null;
  return (number(location['latitude']), number(location['longitude']));
}

WakeTarget? wakeTargetFor(JourneyStep step, int stopsBefore) {
  var lat = step.endLat;
  var lng = step.endLng;
  var originLat = step.startLat;
  var originLng = step.startLng;
  var cue = StopCue.arrival;
  final stops = step.stopovers;
  if (step.alarmTargetLat != null && step.alarmTargetLng != null) {
    lat = step.alarmTargetLat;
    lng = step.alarmTargetLng;
    originLat = step.alarmTargetOriginLat ?? originLat;
    originLng = step.alarmTargetOriginLng ?? originLng;
    cue = StopCue.selected;
  } else if (stops != null && stops.isNotEmpty) {
    final index = stops.length - stopsBefore;
    if (stopsBefore <= 0) {
      (originLat, originLng) = _coordinates(stops.last);
    } else if (index >= 0) {
      final (stopLat, stopLng) = _coordinates(stops[index]);
      if (stopLat != null && stopLng != null) {
        lat = stopLat;
        lng = stopLng;
        if (index > 0) {
          (originLat, originLng) = _coordinates(stops[index - 1]);
        }
        if (lat != step.endLat || lng != step.endLng) {
          cue = StopCue.forOffset(stopsBefore);
        }
      }
    }
  }
  if (lat == null || lng == null) return null;
  return (
    latitude: lat,
    longitude: lng,
    originLat: originLat,
    originLng: originLng,
    cue: cue,
  );
}
