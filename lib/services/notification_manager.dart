import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../config/app_config.dart';
import 'stop_cue.dart';
import 'stop_cue_player.dart';
import 'wake_alarm_settings.dart';
import 'wake_alarm_preview_player.dart';
import 'wake_alarm_sound_storage.dart';

class NotificationManager {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static const int wakeAlarmPreviewNotificationId = 9001;
  static const String wakeAlarmChannelId = 'wake_alarm_channel';
  static const String leaveAlarmChannelId = 'saved_route_leave_alarm_channel';
  static const String leaveCountdownChannelId =
      'saved_route_leave_countdown_channel';
  static const String savedRouteStatusChannelId = 'saved_route_status_channel';
  static const MethodChannel _timezoneChannel =
      MethodChannel('de.khonager.trans/device_timezone');
  static bool _timezonesInitialized = false;
  static bool _requestedExactAlarmPermission = false;
  static bool _requestedFullScreenIntentPermission = false;
  static bool _requestedNotificationPolicyAccess = false;
  static bool _hasFullScreenIntentPermission = false;
  static bool _hasNotificationPolicyAccess = false;
  static bool _windowsNotificationsReady = false;

  @visibleForTesting
  static bool get windowsNotificationsReady => _windowsNotificationsReady;

  @visibleForTesting
  static InitializationSettings startupSettings({required bool development}) {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const linuxSettings = LinuxInitializationSettings(
        defaultActionName: 'Open notification');
    // The Windows plugin requires explicit native application identity.
    // Keep Development and Stable toasts separate and identity stable
    // across upgrades; these are public application identifiers, not keys.
    final windowsSettings = WindowsInitializationSettings(
      appName: development ? 'Trans Development' : 'Trans',
      appUserModelId: development
          ? 'de.khonager.trans.development'
          : 'de.khonager.trans',
      guid: development
          ? '47b4cc48-a954-4a14-9ee5-84ac5e2a41f3'
          : '65bf3cb4-2841-4581-8a8c-1145896ba087',
    );
    return InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      linux: linuxSettings,
      windows: windowsSettings,
    );
  }

  static Future<void> init() async {
    final isWindows =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    if (isWindows) _windowsNotificationsReady = false;
    await WakeAlarmSettings.loadPersistedCustomSound();
    final initialized = await _notifications.initialize(
      settings: startupSettings(development: AppConfig.isDevBuild),
    );
    if (isWindows) {
      _windowsNotificationsReady = initialized == true;
      if (!_windowsNotificationsReady) {
        throw StateError('Windows notification initialization unavailable');
      }
    }
    await _configureLocalTimezone();
    await _ensureDarwinWakeAlarmSounds();

    // Create Channels (Android)
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation != null) {
      await androidImplementation
          .createNotificationChannel(const AndroidNotificationChannel(
        'private_messages',
        'Private Messages',
        description: 'Notifications for encrypted private chats',
        importance: Importance.max,
      ));
      await androidImplementation
          .createNotificationChannel(const AndroidNotificationChannel(
        'friend_requests',
        'Friend Requests',
        description: 'Notifications for new friend requests',
        importance: Importance.high,
      ));
      await androidImplementation
          .createNotificationChannel(const AndroidNotificationChannel(
        wakeAlarmChannelId,
        'Wake Alarm',
        description: 'Alarms for arriving at station',
        importance: Importance.max,
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ));
      await androidImplementation
          .createNotificationChannel(const AndroidNotificationChannel(
        leaveAlarmChannelId,
        'Saved Route Reminders',
        description: 'Alarm-style reminders for saved-route departure times',
        importance: Importance.max,
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ));
      await androidImplementation
          .createNotificationChannel(const AndroidNotificationChannel(
        leaveCountdownChannelId,
        'Saved Route Countdown',
        description: 'Live countdown reminders for saved routes',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
      ));
      await androidImplementation
          .createNotificationChannel(const AndroidNotificationChannel(
        savedRouteStatusChannelId,
        'Saved Route Status',
        description: 'Important delay and connection updates for saved routes',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ));
    }
  }

  static Future<void> requestPermissions() async {
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation != null) {
      await androidImplementation.requestNotificationsPermission();
    }
    final iosImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    if (iosImplementation != null) {
      await iosImplementation.requestPermissions(
          alert: true, badge: true, sound: true);
    }
  }

  static Future<void> _configureLocalTimezone() async {
    if (_timezonesInitialized) return;

    tz_data.initializeTimeZones();
    try {
      final timezoneName = await _timezoneChannel.invokeMethod<String>('get');
      if (timezoneName != null && timezoneName.isNotEmpty) {
        tz.setLocalLocation(tz.getLocation(timezoneName));
      }
    } catch (error) {
      debugPrint('Falling back to UTC timezone for notifications: $error');
    }
    _timezonesInitialized = true;
  }

  static Future<tz.TZDateTime> zonedDateTimeFromLocal(DateTime dateTime) async {
    await _configureLocalTimezone();
    return tz.TZDateTime.from(dateTime, tz.local);
  }

  static Future<bool> canScheduleExactAlarms() async {
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return true;
    try {
      return await androidImplementation.canScheduleExactNotifications() ??
          true;
    } catch (error) {
      debugPrint('Exact alarm availability check failed: $error');
      return true;
    }
  }

  static Future<bool> requestExactAlarmPermissionIfNeeded() async {
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return true;

    final canSchedule = await canScheduleExactAlarms();
    if (canSchedule) return true;
    if (_requestedExactAlarmPermission) return false;

    try {
      _requestedExactAlarmPermission = true;
      final granted =
          await androidImplementation.requestExactAlarmsPermission() ?? false;
      if (granted) {
        return await canScheduleExactAlarms();
      }
      return false;
    } catch (error) {
      debugPrint('Exact alarm permission request failed: $error');
      return false;
    }
  }

  static Future<bool> requestFullScreenIntentPermissionIfNeeded() async {
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return false;
    if (_hasFullScreenIntentPermission) return true;
    if (_requestedFullScreenIntentPermission) return false;

    try {
      _requestedFullScreenIntentPermission = true;
      _hasFullScreenIntentPermission =
          await androidImplementation.requestFullScreenIntentPermission() ??
              false;
      return _hasFullScreenIntentPermission;
    } catch (error) {
      debugPrint('Full-screen intent permission request failed: $error');
      return false;
    }
  }

  static Future<bool> requestNotificationPolicyAccessIfNeeded() async {
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return false;

    try {
      final hasAccess =
          await androidImplementation.hasNotificationPolicyAccess() ?? false;
      _hasNotificationPolicyAccess = hasAccess;
      if (hasAccess) return true;
      if (_requestedNotificationPolicyAccess) return false;

      _requestedNotificationPolicyAccess = true;
      final granted =
          await androidImplementation.requestNotificationPolicyAccess() ??
              false;
      if (!granted) return false;
      _hasNotificationPolicyAccess =
          await androidImplementation.hasNotificationPolicyAccess() ?? false;
      return _hasNotificationPolicyAccess;
    } catch (error) {
      debugPrint('Notification policy access request failed: $error');
      return false;
    }
  }

  /// Recreates the wake_alarm_channel with [vibrationPattern] so that
  /// background notifications use the user's custom vibration.
  /// On Android 8.0+ channel settings are immutable after first creation,
  /// so we delete the old channel and create a fresh one each time the
  /// alarm is started.
  static Future<void> updateWakeAlarmChannel(
    List<int> vibrationPattern, {
    required String soundId,
    bool soundEnabled = true,
    bool vibrationEnabled = true,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return;
    final sound = WakeAlarmSettings.soundForId(soundId);
    final playSound = soundEnabled && sound.playSound;
    await androidImplementation.deleteNotificationChannel(
        channelId: wakeAlarmChannelId);
    await androidImplementation
        .createNotificationChannel(AndroidNotificationChannel(
      wakeAlarmChannelId,
      'Wake Alarm',
      description: 'Alarms for arriving at station',
      importance: Importance.max,
      playSound: playSound,
      sound: playSound ? sound.androidSound : null,
      enableVibration: vibrationEnabled,
      vibrationPattern:
          vibrationEnabled ? Int64List.fromList(vibrationPattern) : null,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    ));
  }

  /// Exactly one notification per wake trigger. In the background the OS
  /// owns the vibration. In the foreground use the motor if available.
  static Future<void> showStopCue({
    required StopCue cue,
    required bool foreground,
    required bool vibrationEnabled,
    required int intensity,
    required String soundId,
    required bool soundEnabled,
    required bool german,
  }) async {
    final played = vibrationEnabled &&
        foreground &&
        await StopCuePlayer.play(cue, intensity) != null;
    final vibrate = vibrationEnabled && !played;
    final details = NotificationDetails(
      android: buildWakeAlarmAndroidDetails(
        vibrationPattern: cue.timing,
        vibrationEnabled: vibrate,
        soundId: soundId,
        soundEnabled: soundEnabled,
        fullScreenIntent: true,
        cue: cue,
        german: german,
      ),
      iOS: buildWakeAlarmIosDetails(
          soundId: soundId, soundEnabled: soundEnabled),
    );
    try {
      await _notifications.show(
        id: 0,
        title: german ? 'Weckalarm' : 'Wake Alarm',
        body: cue.label(german),
        notificationDetails: details,
      );
    } on PlatformException {
      // A denied notification must not undo the existing in-app alert.
      debugPrint('Wake notification unavailable.');
    } on MissingPluginException {
      debugPrint('Wake notification host unavailable.');
    }
  }

  static AndroidNotificationDetails buildWakeAlarmAndroidDetails({
    required List<int> vibrationPattern,
    required String soundId,
    bool fullScreenIntent = false,
    bool soundEnabled = true,
    bool vibrationEnabled = true,
    StopCue? cue,
    bool german = false,
  }) {
    final sound = WakeAlarmSettings.soundForId(soundId);
    final playSound = soundEnabled && sound.playSound;
    // On Android 8+ the OS persists the channel's first sound and timing.
    // The plugin creates each needed combination lazily on first show.
    // Never delete a cue channel or put a stop name or file path in its ID.
    final patternId = vibrationEnabled ? cue?.name : 'off';
    final soundKey = playSound ? sound.id : 'silent';
    final channelId =
        cue == null ? wakeAlarmChannelId : 'wake_cue_v1_${patternId}_$soundKey';
    final name = german ? 'Weckalarm' : 'Wake Alarm';
    final channelName =
        cue != null && vibrationEnabled ? '$name · ${cue.label(german)}' : name;
    return AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Alarms for arriving at station',
      importance: Importance.max,
      priority: Priority.high,
      playSound: playSound,
      sound: playSound ? sound.androidSound : null,
      enableVibration: vibrationEnabled,
      vibrationPattern:
          vibrationEnabled ? Int64List.fromList(vibrationPattern) : null,
      fullScreenIntent: fullScreenIntent,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
  }

  static DarwinNotificationDetails buildWakeAlarmIosDetails({
    required String soundId,
    bool soundEnabled = true,
  }) {
    final sound = WakeAlarmSettings.soundForId(soundId);
    final playSound = soundEnabled && sound.playSound;
    return DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: playSound,
      presentBanner: true,
      presentList: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
      sound: _darwinSoundName(sound, soundEnabled: playSound),
    );
  }

  static Future<void> updateLeaveAlarmChannel(
    List<int> vibrationPattern, {
    required String soundId,
    bool soundEnabled = true,
    bool vibrationEnabled = true,
    bool? bypassDnd,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return;
    final sound = WakeAlarmSettings.soundForId(soundId);
    final playSound = soundEnabled && sound.playSound;
    final shouldBypassDnd = bypassDnd ?? _hasNotificationPolicyAccess;
    await androidImplementation.deleteNotificationChannel(
        channelId: leaveAlarmChannelId);
    await androidImplementation
        .createNotificationChannel(AndroidNotificationChannel(
      leaveAlarmChannelId,
      'Saved Route Reminders',
      description: 'Alarm-style reminders for saved-route departure times',
      importance: Importance.max,
      bypassDnd: shouldBypassDnd,
      playSound: playSound,
      sound: playSound ? sound.androidSound : null,
      enableVibration: vibrationEnabled,
      vibrationPattern:
          vibrationEnabled ? Int64List.fromList(vibrationPattern) : null,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    ));
  }

  static AndroidNotificationDetails buildLeaveAlarmAndroidDetails({
    required List<int> vibrationPattern,
    required String soundId,
    bool fullScreenIntent = false,
    bool soundEnabled = true,
    bool vibrationEnabled = true,
    bool channelBypassDnd = false,
  }) {
    final sound = WakeAlarmSettings.soundForId(soundId);
    final playSound = soundEnabled && sound.playSound;
    return AndroidNotificationDetails(
      leaveAlarmChannelId,
      'Saved Route Reminders',
      channelDescription:
          'Alarm-style reminders for saved-route departure times',
      importance: Importance.max,
      priority: Priority.high,
      channelBypassDnd: channelBypassDnd,
      playSound: playSound,
      sound: playSound ? sound.androidSound : null,
      enableVibration: vibrationEnabled,
      vibrationPattern:
          vibrationEnabled ? Int64List.fromList(vibrationPattern) : null,
      fullScreenIntent: fullScreenIntent,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
  }

  static Future<void> updateLeaveCountdownChannel() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final androidImplementation =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation == null) return;

    await androidImplementation.deleteNotificationChannel(
        channelId: leaveCountdownChannelId);
    await androidImplementation
        .createNotificationChannel(const AndroidNotificationChannel(
      leaveCountdownChannelId,
      'Saved Route Countdown',
      description: 'Live countdown reminders for saved routes',
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
      audioAttributesUsage: AudioAttributesUsage.notification,
    ));
  }

  static DarwinNotificationDetails buildLeaveAlarmIosDetails({
    required String soundId,
    bool soundEnabled = true,
  }) {
    final sound = WakeAlarmSettings.soundForId(soundId);
    final playSound = soundEnabled && sound.playSound;
    return DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: playSound,
      presentBanner: true,
      presentList: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
      sound: _darwinSoundName(sound, soundEnabled: playSound),
    );
  }

  static String? _darwinSoundName(
    WakeAlarmSoundOption sound, {
    required bool soundEnabled,
  }) {
    if (!soundEnabled || !sound.playSound) return null;

    // Imported/custom files are less reliable on iOS scheduling, so fall back
    // to the platform default notification sound instead of risking silence.
    if (defaultTargetPlatform == TargetPlatform.iOS && sound.isCustomSound) {
      return null;
    }

    return sound.fileName;
  }

  static Future<void> previewWakeAlarm({
    required String title,
    required String body,
    required String soundId,
    required List<int> vibrationPattern,
  }) async {
    final sound = WakeAlarmSettings.soundForId(soundId);
    if (await WakeAlarmPreviewPlayer.play(sound)) return;
    if (kIsWeb) return;

    await _ensureDarwinWakeAlarmSounds();
    await requestPermissions();
    await updateWakeAlarmChannel(vibrationPattern, soundId: soundId);

    final details = NotificationDetails(
      android: buildWakeAlarmAndroidDetails(
        vibrationPattern: vibrationPattern,
        soundId: soundId,
      ),
      iOS: buildWakeAlarmIosDetails(soundId: soundId),
    );

    await _notifications.show(
      id: wakeAlarmPreviewNotificationId,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }

  static Future<void> stopWakeAlarmPreview() async {
    await WakeAlarmPreviewPlayer.stop();
    await _notifications.cancel(id: wakeAlarmPreviewNotificationId);
  }

  static Future<void> _ensureDarwinWakeAlarmSounds() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    await ensureDarwinWakeAlarmSounds(WakeAlarmSettings.soundOptions);
  }

  static Future<void> prepareAlarmSounds() async {
    await _ensureDarwinWakeAlarmSounds();
  }

  static Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
    String channelId = 'private_messages',
    String channelName = 'Private Messages',
  }) async {
    // When the native Windows notification service is unavailable, the
    // live message/friend streams still run; never retry the broken toast
    // plugin for every received event.
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.windows &&
        !_windowsNotificationsReady) {
      return;
    }
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      importance: Importance.max,
      priority: Priority.high,
    );
    final details = NotificationDetails(
        android: androidDetails, iOS: const DarwinNotificationDetails());

    await _notifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload);
  }

  static Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    required NotificationDetails details,
    String? payload,
    AndroidScheduleMode androidScheduleMode =
        AndroidScheduleMode.exactAllowWhileIdle,
  }) async {
    await _configureLocalTimezone();
    final scheduledDate = await zonedDateTimeFromLocal(scheduledAt);
    await _notifications.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: details,
      payload: payload,
      androidScheduleMode: androidScheduleMode,
    );
  }

  static Future<void> cancelNotification({required int id}) async {
    await _notifications.cancel(id: id);
  }
}
