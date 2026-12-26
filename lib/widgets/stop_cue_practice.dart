import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/stop_cue.dart';
import '../services/stop_cue_player.dart';

/// No journey, permissions or notifications are needed to practice. The score
/// lives only in this sheet, even when the wake setting is turned on.
class StopCuePractice extends StatefulWidget {
  const StopCuePractice({super.key, required this.intensity});

  final int intensity;

  @override
  State<StopCuePractice> createState() => _StopCuePracticeState();
}

class _StopCuePracticeState extends State<StopCuePractice>
    with WidgetsBindingObserver {
  final _random = Random();
  StopCue? _question;
  StopCue? _guess;
  int _correct = 0;
  int _attempts = 0;
  Object? _playing;
  Timer? _timer;
  String? _mode;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _stop() {
    _timer?.cancel();
    final owner = _playing;
    if (owner != null) unawaited(StopCuePlayer.stopPreview(owner));
    _playing = null;
    _question = null;
    _guess = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _playing != null) {
      setState(_stop);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  Future<void> _play(StopCue cue, {bool quiz = false}) async {
    if (_playing != null) return;
    final owner = Object();
    setState(() {
      _playing = owner;
      _question = quiz ? cue : null;
      _guess = null;
      _failed = false;
    });
    final mode =
        await StopCuePlayer.play(cue, widget.intensity, previewOwner: owner);
    if (!mounted || _playing != owner) return;
    if (mode == null) {
      setState(() {
        _stop();
        _failed = true;
      });
      return;
    }
    _mode = mode;
    // Use the same window for every question so the UI gives no duration hint.
    _timer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted && _playing == owner) setState(() => _playing = null);
    });
  }

  void _answer(StopCue cue) {
    if (_guess != null || _playing != null || _question == null) return;
    setState(() {
      _guess = cue;
      _attempts++;
      if (_guess == _question) _correct++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final question = _question;
    final busy = _playing != null;
    final answered = _guess != null;
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final score = '$_correct / $_attempts';
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            question == null
                ? (de ? 'Haltesignale üben' : 'Practice stop cues')
                : (de ? 'Welches Signal war das?' : 'Which cue did you feel?'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          if (question == null)
            Text(de
                ? 'Ein Signal pro Weckalarm. Tippe auf ein Signal zum Testen. Im Hintergrund entscheidet das System über die Vibration.'
                : 'One cue per wake alarm. Tap to try each one. The system controls vibration in the background.'),
          if (question == null && (isIOS || _mode == 'timing'))
            Text(de
                ? 'Dein Gerät bestimmt die Stärke. Die Impulse können abweichen.'
                : 'Your phone controls strength. Pulses may feel different.'),
          if (_failed)
            Text(
                de
                    ? 'Keine Vibration verfügbar. Prüfe die Geräteeinstellungen.'
                    : 'Vibration unavailable. Check your device settings.',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          for (final cue in StopCue.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(cue.label(de)),
              subtitle:
                  question == null || answered ? Text(cue.hint(de)) : null,
              trailing: question == null
                  ? const Icon(Icons.play_arrow_rounded)
                  : answered && question == cue
                      ? const Icon(Icons.check_circle_outline)
                      : null,
              enabled: !busy && !answered,
              onTap: question == null ? () => _play(cue) : () => _answer(cue),
            ),
          if (answered && question != null)
            Semantics(
              liveRegion: true,
              child: Text(_guess == question
                  ? (de ? 'Richtig!  $score' : 'Correct!  $score')
                  : (de
                      ? 'Es war „${question.label(de)}“.  $score'
                      : 'That was “${question.label(de)}”.  $score')),
            ),
          const SizedBox(height: 8),
          if (busy)
            OutlinedButton.icon(
              onPressed: () => setState(_stop),
              icon: const Icon(Icons.stop),
              label: Text(de ? 'Stopp' : 'Stop'),
            )
          else if (question != null && !answered)
            OutlinedButton.icon(
              onPressed: () => _play(question, quiz: true),
              icon: const Icon(Icons.replay),
              label: Text(de ? 'Nochmal' : 'Replay'),
            )
          else
            FilledButton(
              onPressed: () => _play(
                  StopCue.values[_random.nextInt(StopCue.values.length)],
                  quiz: true),
              child: Text(answered
                  ? (de ? 'Nächste Runde' : 'Next round')
                  : (de ? 'Blindtest starten' : 'Start blind quiz')),
            ),
          if (!busy && question != null)
            TextButton(
              onPressed: () => setState(_stop),
              child: Text(de ? 'Zurück zum Üben' : 'Back to practice'),
            ),
        ]),
      ),
    );
  }
}
