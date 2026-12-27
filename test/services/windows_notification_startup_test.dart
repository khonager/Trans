import 'package:flutter_test/flutter_test.dart';
import 'package:trans/services/notification_manager.dart';
import 'package:trans/services/supabase_service.dart';

void main() {
  test('Windows startup defines permanent distinct stable/development identity',
      () {
    final dev = NotificationManager.startupSettings(development: true);
    final stable = NotificationManager.startupSettings(development: false);
    expect(dev.android, isNotNull);
    expect(dev.iOS, isNotNull);
    expect(dev.linux, isNotNull);
    expect(dev.windows, isNotNull);
    expect(stable.windows, isNotNull);
    expect(dev.windows!.appName, 'Trans Development');
    expect(stable.windows!.appName, 'Trans');
    expect(dev.windows!.appUserModelId, isNot(stable.windows!.appUserModelId));
    expect(dev.windows!.guid, isNot(stable.windows!.guid));
    final guidPattern =
        RegExp(r'^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$');
    expect(dev.windows!.guid, matches(guidPattern));
    expect(stable.windows!.guid, matches(guidPattern));
    expect(NotificationManager.startupSettings(development: true).windows!.guid,
        dev.windows!.guid);
  });

  test('Windows listeners begin after successful native notification setup',
      () async {
    final events = <String>[];
    await SupabaseService.initializeWindowsBackgroundServices(
      initializeNotifications: () async => events.add('native'),
      startMessages: () => events.add('messages'),
      startFriendRequests: () => events.add('friends'),
      onNotificationFailure: (_error, _stack) => events.add('error'),
    );
    expect(events, ['native', 'messages', 'friends']);
  });

  test('Windows native notification failure does not disable either listener',
      () async {
    final events = <String>[];
    final failure = StateError('native unavailable');
    await SupabaseService.initializeWindowsBackgroundServices(
      initializeNotifications: () async {
        events.add('native');
        throw failure;
      },
      startMessages: () => events.add('messages'),
      startFriendRequests: () => events.add('friends'),
      onNotificationFailure: (error, stack) {
        expect(error, same(failure));
        expect(stack, isNotNull);
        events.add('error');
      },
    );
    expect(events, ['native', 'error', 'messages', 'friends']);
  });
}
