import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'stop_cue.dart';

/// The native calls start one finite waveform and never schedule an alarm.
class StopCuePlayer {
  static const _android = MethodChannel('de.khonager.trans/stop_cues');
  static const _ios = MethodChannel('de.khonager.trans/ios_haptics');
  static Object? _previewOwner;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Returns the playback mode accepted by the host. This cannot tell whether
  /// system settings allowed the vibration, or whether the rider felt it.
  static Future<String?> play(StopCue cue, int intensity,
      {Object? previewOwner}) async {
    _previewOwner = previewOwner;
    if (!supported) return null;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await _ios
            .invokeMethod<void>('vibratePattern', {'pattern': cue.timing});
        return 'timing';
      }
      return await _android.invokeMethod<String>('play', {
        'pattern': cue.timing,
        'levels': cue.amplitudes(intensity),
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// A later real alarm takes ownership. Closing practice must not silence it.
  static Future<void> stopPreview(Object owner) async {
    if (!identical(owner, _previewOwner)) return;
    _previewOwner = null;
    try {
      final channel =
          defaultTargetPlatform == TargetPlatform.iOS ? _ios : _android;
      await channel.invokeMethod<void>('cancel');
    } on PlatformException {
      // The one-shot waveform will end on its own.
    } on MissingPluginException {
      // A host without the bridge cannot have queued a preview.
    }
  }
}
