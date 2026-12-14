import 'dart:convert';

import 'package:trans/models/station.dart';

class JourneyStep {
  final String type; // 'ride', 'wait', 'transfer', 'walk', 'bike'
  final String line;
  final String instruction;
  final String duration;
  final String departureTime;
  final String arrivalTime;
  final bool isWalking;
  final double? startLat;
  final double? startLng;
  final double? endLat;
  final double? endLng;
  final List<dynamic>? path; // [[lat, lng], ...]
  final String? startStationId;
  final String? destinationStationId;
  final String? platform;
  final String? arrivalPlatform;
  final String? scheduledPlatform;
  final String? scheduledArrivalPlatform;
  final String? departureStopLabel;
  final String? arrivalStopLabel;
  final List<dynamic>? stopovers;
  final int? chatCount;

  /// Index of the leg this step was built from, so a step can be traced back
  /// to its place in the raw journey.
  final int? legIndex;

  // NEW: Store exact time for alternatives search
  final DateTime? dateTime;

  // NEW: UI refinements
  final String? startStationName;
  final String? destinationName;
  final String? headsign;
  final String? tripId; // NEW

  // Real-time data
  final int? departureDelay; // minutes
  final int? arrivalDelay; // minutes
  final bool isCancelled;
  final DateTime? plannedDeparture;
  final DateTime? plannedArrival;

  // New: Alarm state
  final bool isWakeAlarmOn;
  final double? alarmTargetLat;
  final double? alarmTargetLng;
  final double? alarmTargetOriginLat;
  final double? alarmTargetOriginLng;
  final String? alarmTargetName;

  // New: Display breakdown
  final Duration? walkDuration;
  final Duration? bikeDuration;
  final Duration? waitDuration;

  JourneyStep({
    required this.type,
    required this.line,
    required this.instruction,
    required this.duration,
    required this.departureTime,
    required this.arrivalTime,
    this.isWalking = false,
    this.startLat,
    this.startLng,
    this.endLat,
    this.endLng,
    this.path,
    this.startStationId,
    this.destinationStationId,
    this.platform,
    this.arrivalPlatform,
    this.scheduledPlatform,
    this.scheduledArrivalPlatform,
    this.departureStopLabel,
    this.arrivalStopLabel,
    this.stopovers,
    this.chatCount,
    this.legIndex,
    this.dateTime,
    this.departureDelay,
    this.arrivalDelay,
    this.isCancelled = false,
    this.plannedDeparture,
    this.plannedArrival,
    this.startStationName,
    this.destinationName,
    this.headsign,
    this.tripId,
    this.isWakeAlarmOn = false,
    this.alarmTargetLat,
    this.alarmTargetLng,
    this.alarmTargetOriginLat,
    this.alarmTargetOriginLng,
    this.alarmTargetName,
    this.walkDuration,
    this.bikeDuration,
    this.waitDuration,
  });

  JourneyStep copyWith({
    String? type,
    String? line,
    String? instruction,
    String? duration,
    String? departureTime,
    String? arrivalTime,
    bool? isWalking,
    double? startLat,
    double? startLng,
    double? endLat,
    double? endLng,
    List<dynamic>? path,
    String? startStationId,
    String? destinationStationId,
    String? platform,
    String? arrivalPlatform,
    String? scheduledPlatform,
    String? scheduledArrivalPlatform,
    String? departureStopLabel,
    String? arrivalStopLabel,
    List<dynamic>? stopovers,
    int? chatCount,
    int? legIndex,
    DateTime? dateTime,
    int? departureDelay,
    int? arrivalDelay,
    bool clearDepartureDelay = false,
    bool clearArrivalDelay = false,
    bool? isCancelled,
    DateTime? plannedDeparture,
    DateTime? plannedArrival,
    String? startStationName,
    String? destinationName,
    String? headsign,
    String? tripId,
    bool? isWakeAlarmOn,
    double? alarmTargetLat,
    double? alarmTargetLng,
    double? alarmTargetOriginLat,
    double? alarmTargetOriginLng,
    String? alarmTargetName,
    bool clearAlarmTarget = false,
    Duration? walkDuration,
    Duration? bikeDuration,
    Duration? waitDuration,
  }) {
    return JourneyStep(
      type: type ?? this.type,
      line: line ?? this.line,
      instruction: instruction ?? this.instruction,
      duration: duration ?? this.duration,
      departureTime: departureTime ?? this.departureTime,
      arrivalTime: arrivalTime ?? this.arrivalTime,
      isWalking: isWalking ?? this.isWalking,
      startLat: startLat ?? this.startLat,
      startLng: startLng ?? this.startLng,
      endLat: endLat ?? this.endLat,
      endLng: endLng ?? this.endLng,
      path: path ?? this.path,
      startStationId: startStationId ?? this.startStationId,
      destinationStationId: destinationStationId ?? this.destinationStationId,
      platform: platform ?? this.platform,
      arrivalPlatform: arrivalPlatform ?? this.arrivalPlatform,
      scheduledPlatform: scheduledPlatform ?? this.scheduledPlatform,
      scheduledArrivalPlatform:
          scheduledArrivalPlatform ?? this.scheduledArrivalPlatform,
      departureStopLabel: departureStopLabel ?? this.departureStopLabel,
      arrivalStopLabel: arrivalStopLabel ?? this.arrivalStopLabel,
      stopovers: stopovers ?? this.stopovers,
      chatCount: chatCount ?? this.chatCount,
      legIndex: legIndex ?? this.legIndex,
      dateTime: dateTime ?? this.dateTime,
      departureDelay:
          clearDepartureDelay ? null : (departureDelay ?? this.departureDelay),
      arrivalDelay:
          clearArrivalDelay ? null : (arrivalDelay ?? this.arrivalDelay),
      isCancelled: isCancelled ?? this.isCancelled,
      plannedDeparture: plannedDeparture ?? this.plannedDeparture,
      plannedArrival: plannedArrival ?? this.plannedArrival,
      startStationName: startStationName ?? this.startStationName,
      destinationName: destinationName ?? this.destinationName,
      headsign: headsign ?? this.headsign,
      tripId: tripId ?? this.tripId,
      isWakeAlarmOn: isWakeAlarmOn ?? this.isWakeAlarmOn,
      alarmTargetLat:
          clearAlarmTarget ? null : (alarmTargetLat ?? this.alarmTargetLat),
      alarmTargetLng:
          clearAlarmTarget ? null : (alarmTargetLng ?? this.alarmTargetLng),
      alarmTargetOriginLat: clearAlarmTarget
          ? null
          : (alarmTargetOriginLat ?? this.alarmTargetOriginLat),
      alarmTargetOriginLng: clearAlarmTarget
          ? null
          : (alarmTargetOriginLng ?? this.alarmTargetOriginLng),
      alarmTargetName:
          clearAlarmTarget ? null : (alarmTargetName ?? this.alarmTargetName),
      walkDuration: walkDuration ?? this.walkDuration,
      bikeDuration: bikeDuration ?? this.bikeDuration,
      waitDuration: waitDuration ?? this.waitDuration,
    );
  }
}

class Journey {
  final List<JourneyStep> steps;
  final DateTime departure;
  final DateTime arrival;
  final Duration duration;
  final int transferCount;
  final Duration totalWaitTime;
  final Map<String, dynamic> rawSource;
  final String source; // 'motis', 'v6'
  final Duration totalWalkingDuration;
  final Duration totalBikingDuration;
  final DateTime? plannedDeparture; // NEW
  final DateTime? plannedArrival; // NEW

  /// The persisted identity of the saved journey this object was opened from.
  ///
  /// Realtime refreshes can replace provider payloads and adjust their times,
  /// so rebuilding the saved-journey key from [rawSource] is not always stable.
  final String? savedConnectionKey;

  /// The journey this one was branched off from by picking an alternative,
  /// so the traveller can step back out of it.
  final Journey? parentJourney;

  /// Index of the alternative's first ride. Everything before it - including
  /// the walk and wait leading to it - is still the original route.
  final int? branchStepIndex;

  Journey({
    required this.steps,
    required this.departure,
    required this.arrival,
    required this.duration,
    required this.transferCount,
    required this.totalWaitTime,
    required this.rawSource,
    required this.source,
    this.totalWalkingDuration = Duration.zero,
    this.totalBikingDuration = Duration.zero,
    this.plannedDeparture,
    this.plannedArrival,
    this.savedConnectionKey,
    this.parentJourney,
    this.branchStepIndex,
  });

  /// Shared by result cards, selection, and platform lookups. A common
  /// first bus and arrival time can hide two different onward trains.
  String get resultKey => jsonEncode([
        (plannedDeparture ?? departure).millisecondsSinceEpoch,
        (plannedArrival ?? arrival).millisecondsSinceEpoch,
        for (final step in steps)
          if (step.type == 'ride')
            [
              step.line.trim().toUpperCase(),
              step.tripId,
              step.startStationName,
              step.destinationName,
            ],
      ]);

  Journey copyWith({
    List<JourneyStep>? steps,
    DateTime? departure,
    DateTime? arrival,
    Duration? duration,
    int? transferCount,
    Duration? totalWaitTime,
    Map<String, dynamic>? rawSource,
    String? source,
    Duration? totalWalkingDuration,
    Duration? totalBikingDuration,
    DateTime? plannedDeparture,
    DateTime? plannedArrival,
    String? savedConnectionKey,
    bool clearSavedConnectionKey = false,
    Journey? parentJourney,
    int? branchStepIndex,
  }) {
    return Journey(
      steps: steps ?? this.steps,
      departure: departure ?? this.departure,
      arrival: arrival ?? this.arrival,
      duration: duration ?? this.duration,
      transferCount: transferCount ?? this.transferCount,
      totalWaitTime: totalWaitTime ?? this.totalWaitTime,
      rawSource: rawSource ?? this.rawSource,
      source: source ?? this.source,
      totalWalkingDuration: totalWalkingDuration ?? this.totalWalkingDuration,
      totalBikingDuration: totalBikingDuration ?? this.totalBikingDuration,
      plannedDeparture: plannedDeparture ?? this.plannedDeparture,
      plannedArrival: plannedArrival ?? this.plannedArrival,
      savedConnectionKey: clearSavedConnectionKey
          ? null
          : (savedConnectionKey ?? this.savedConnectionKey),
      parentJourney: parentJourney ?? this.parentJourney,
      branchStepIndex: branchStepIndex ?? this.branchStepIndex,
    );
  }

  bool get isCancelled => steps.any((s) => s.isCancelled);

  int get departureDelay =>
      steps
          .firstWhere((s) => s.type == 'ride', orElse: () => steps.first)
          .departureDelay ??
      0;

  int get arrivalDelay =>
      steps
          .lastWhere((s) => s.type == 'ride', orElse: () => steps.last)
          .arrivalDelay ??
      0;
}

class RouteSearchSettings {
  final DateTime when;
  final bool isArrival;
  final int? minTransferTimeMinutes;
  final int? additionalTransferTimeMinutes;
  final double? transferTimeFactor;
  final double? pedestrianSpeedKmh;
  final int? maxWalkingTimeMinutes;

  const RouteSearchSettings({
    required this.when,
    required this.isArrival,
    this.minTransferTimeMinutes,
    this.additionalTransferTimeMinutes,
    this.transferTimeFactor,
    this.pedestrianSpeedKmh,
    this.maxWalkingTimeMinutes,
  });

  RouteSearchSettings copyWith({
    DateTime? when,
    bool? isArrival,
    int? minTransferTimeMinutes,
    bool clearMinTransferTimeMinutes = false,
    int? additionalTransferTimeMinutes,
    bool clearAdditionalTransferTimeMinutes = false,
    double? transferTimeFactor,
    bool clearTransferTimeFactor = false,
    double? pedestrianSpeedKmh,
    bool clearPedestrianSpeedKmh = false,
    int? maxWalkingTimeMinutes,
    bool clearMaxWalkingTimeMinutes = false,
  }) {
    return RouteSearchSettings(
      when: when ?? this.when,
      isArrival: isArrival ?? this.isArrival,
      minTransferTimeMinutes: clearMinTransferTimeMinutes
          ? null
          : (minTransferTimeMinutes ?? this.minTransferTimeMinutes),
      additionalTransferTimeMinutes: clearAdditionalTransferTimeMinutes
          ? null
          : (additionalTransferTimeMinutes ??
              this.additionalTransferTimeMinutes),
      transferTimeFactor: clearTransferTimeFactor
          ? null
          : (transferTimeFactor ?? this.transferTimeFactor),
      pedestrianSpeedKmh: clearPedestrianSpeedKmh
          ? null
          : (pedestrianSpeedKmh ?? this.pedestrianSpeedKmh),
      maxWalkingTimeMinutes: clearMaxWalkingTimeMinutes
          ? null
          : (maxWalkingTimeMinutes ?? this.maxWalkingTimeMinutes),
    );
  }
}

class RouteTab {
  final String id;
  final String title;
  final String subtitle;
  final String eta;
  final String totalDuration;
  final Station destination;
  final Station? origin; // NEW: Store origin station for pagination context
  final List<JourneyStep> steps; // Kept for legacy/active view
  final String? source;

  // NEW: Multiple candidates (Search Results)
  final List<Journey>? candidates;
  // NEW: Manually opened journeys (The Stack)
  final List<Journey> stack;
  // NEW: Currently selected journey (if any)
  final Journey? activeJourney;
  // NEW: State for expanding/collapsing the secondary row
  final bool isStackExpanded;
  final RouteSearchSettings searchSettings;

  /// Set when the tab holds somebody else's route: the companion's half of a
  /// joint plan, or a route a friend shared. Such a tab is never treated as a
  /// journey the user is travelling on, so it stays out of journey detection
  /// and out of published presence.
  final String? companionName;

  RouteTab({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.eta,
    required this.totalDuration,
    required this.destination,
    this.origin,
    required this.steps,
    this.source,
    this.candidates,
    this.stack = const [],
    this.activeJourney,
    this.isStackExpanded = true, // Default open
    required this.searchSettings,
    this.companionName,
  });

  bool get isCompanionRoute => companionName != null;

  RouteTab copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? eta,
    String? totalDuration,
    Station? destination,
    Station? origin,
    List<JourneyStep>? steps,
    String? source,
    List<Journey>? candidates,
    List<Journey>? stack,
    Journey? activeJourney,
    bool clearActiveJourney = false,
    bool? isStackExpanded,
    RouteSearchSettings? searchSettings,
    String? companionName,
  }) {
    return RouteTab(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      eta: eta ?? this.eta,
      totalDuration: totalDuration ?? this.totalDuration,
      destination: destination ?? this.destination,
      origin: origin ?? this.origin,
      steps: steps ?? this.steps,
      source: source ?? this.source,
      candidates: candidates ?? this.candidates,
      stack: stack ?? this.stack,
      activeJourney:
          clearActiveJourney ? null : (activeJourney ?? this.activeJourney),
      isStackExpanded: isStackExpanded ?? this.isStackExpanded,
      searchSettings: searchSettings ?? this.searchSettings,
      companionName: companionName ?? this.companionName,
    );
  }
}
