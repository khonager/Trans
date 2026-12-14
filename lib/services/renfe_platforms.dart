import 'dart:convert';

import 'package:http/http.dart' as http;
import '../models/journey.dart';

/// Renfe Operadora, Ubicación de los vehículos (CC BY 4.0).
/// https://data.renfe.com/dataset/ubicacion-vehiculos
/// The label refers only to the current or incoming stop, never the whole trip.
class RenfePlatforms {
  static const _prefix = 'es-Cercanías-Renfe_';
  static final _trip =
      RegExp(r'^\d{8}_\d{2}:\d{2}_es-Cercanías-Renfe_([^_]+)$');
  static final _track = RegExp(r'-PLATF\.\(([0-9]+[A-Za-z]?)\)$');
  static final _url = Uri.https('gtfsrt.renfe.com', '/vehicle_positions.json');
  static Future<List<dynamic>>? _snapshot;
  static DateTime? _requested;

  static bool supports(JourneyStep step) =>
      step.type == 'ride' &&
      !step.isCancelled &&
      _trip.hasMatch(step.tripId ?? '') &&
      (step.startStationId ?? '').startsWith(_prefix);

  static bool isNearDeparture(JourneyStep step, DateTime now) {
    final departure = step.dateTime ?? step.plannedDeparture;
    if (departure == null) return false;
    final remaining = departure.difference(now);
    return remaining >= const Duration(minutes: -5) &&
        remaining <= const Duration(minutes: 15);
  }

  static Future<List<dynamic>> _load() async {
    final response = await http.get(_url).timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) return const [];
    return jsonDecode(utf8.decode(response.bodyBytes))['entity'] as List;
  }

  static Future<String?> lookup(JourneyStep step) async {
    final now = DateTime.now();
    if (!supports(step) || !isNearDeparture(step, now)) return null;
    // The nationwide feed is shared by all visible rides. No journey or
    // location information is sent to Renfe.
    if (_requested == null ||
        now.difference(_requested!) >= const Duration(seconds: 20)) {
      _requested = now;
      _snapshot = _load();
    }
    try {
      return match(await _snapshot!, step, DateTime.now());
    } catch (_) {
      return null;
    }
  }

  static String? match(List<dynamic> entities, JourneyStep step, DateTime now) {
    if (!supports(step) || !isNearDeparture(step, now)) return null;
    final trip = _trip.firstMatch(step.tripId!)!.group(1);
    final stop = step.startStationId!.substring(_prefix.length);
    final tracks = <String>{};
    for (final entity in entities.whereType<Map>()) {
      final vehicle = entity['vehicle'];
      if (vehicle is! Map ||
          vehicle['stopId'] != stop ||
          vehicle['trip']?['tripId'] != trip ||
          (vehicle['currentStatus'] != 'STOPPED_AT' &&
              vehicle['currentStatus'] != 'INCOMING_AT')) {
        continue;
      }
      final timestamp = int.tryParse('${vehicle['timestamp']}');
      if (timestamp == null) continue;
      final age = now.millisecondsSinceEpoch ~/ 1000 - timestamp;
      if (age < -15 || age > 90) continue;
      final label = vehicle['vehicle']?['label']?.toString() ?? '';
      final track = _track.firstMatch(label)?.group(1);
      if (track != null) tracks.add(track);
    }
    return tracks.length == 1 ? tracks.single : null;
  }
}
