import 'dart:async';

import '../models/journey.dart';
import 'renfe_platforms.dart';
import 'transport_api.dart';

typedef _Call = (String, String, int);

/// A boarding call, shared by the walk, transfer and train cards. Keep the
/// last positive result across empty refreshes and card/tab rebuilds.
class BoardingPlatforms {
  BoardingPlatforms(this.onChange);
  final void Function() onChange;
  final _known = <_Call, String>{};
  final _feed = <_Call, String>{};
  final _watchers = <_Call, Timer>{};
  final _active = <_Call, JourneyStep>{};

  _Call? _key(JourneyStep step) {
    if (step.type != 'ride') return null;
    final station = step.startStationId ?? step.startStationName;
    final time = step.plannedDeparture ?? step.dateTime;
    if (station == null || station.isEmpty || time == null) return null;
    final trip = step.tripId?.trim();
    final service = trip != null && trip.isNotEmpty
        ? trip
        : '${step.line}|${step.headsign ?? step.destinationName}';
    return (station, service, time.millisecondsSinceEpoch);
  }

  /// Stop polling hidden routes without losing their known tracks.
  void pause() {
    for (final timer in _watchers.values) {
      timer.cancel();
    }
    _watchers.clear();
    _active.clear();
  }

  void watch(List<JourneyStep> steps) {
    _active.clear();
    for (final step in steps) {
      final key = _key(step);
      if (key == null) continue;
      if (step.isCancelled) {
        _known.remove(key);
        _feed.remove(key);
        continue;
      }
      final track = step.platform?.trim();
      // Rebuilding with the same snapshot must not undo a newer board result.
      if (track != null && track.isNotEmpty && _feed[key] != track) {
        _known[key] = track;
        _feed[key] = track;
      }
      final renfe = RenfePlatforms.supports(step);
      final iris = (track == null || track.isEmpty) &&
          step.startStationId != null &&
          (step.headsign ?? '').isNotEmpty &&
          RegExp(r'^S\s*\d', caseSensitive: false).hasMatch(step.line.trim());
      if (!renfe && !iris) continue;
      _active[key] = step;
      if (_watchers.containsKey(key)) continue;
      final timer = Timer.periodic(Duration(seconds: renfe ? 30 : 60),
          (_) => unawaited(_refresh(key, renfe)));
      _watchers[key] = timer;
      unawaited(_refresh(key, renfe));
    }
    _watchers.removeWhere((key, timer) {
      if (_active.containsKey(key)) return false;
      timer.cancel();
      return true;
    });
    // Bound session memory without evicting an active connection.
    if (_known.length > 256) {
      final keep = steps.map(_key).toSet();
      _known.removeWhere((key, _) => !keep.contains(key));
      _feed.removeWhere((key, _) => !keep.contains(key));
    }
  }

  Future<void> _refresh(_Call key, bool renfe) async {
    final step = _active[key]!;
    final timer = _watchers[key]!;
    final departure = step.plannedDeparture ?? step.dateTime!;
    if ((step.dateTime ?? departure)
        .isBefore(DateTime.now().subtract(const Duration(minutes: 10)))) {
      timer.cancel();
      return;
    }
    final result = renfe
        ? await RenfePlatforms.lookup(step)
        : await TransportApi.suburbanBoardingTrack(
            stopId: step.startStationId!,
            station: step.startStationName ?? '',
            latitude: step.startLat,
            longitude: step.startLng,
            line: step.line,
            direction: step.headsign!,
            departure: departure,
          );
    final track = result?.trim();
    if (!timer.isActive ||
        track == null ||
        track.isEmpty ||
        _known[key] == track) {
      return;
    }
    _known[key] = track;
    onChange();
  }

  JourneyStep display(JourneyStep step) {
    if (step.isCancelled) return step;
    final track = _known[_key(step)];
    if (track == null || track == step.platform) return step;
    return step.copyWith(
      platform: track,
      scheduledPlatform: step.scheduledPlatform ?? step.platform,
    );
  }
}
