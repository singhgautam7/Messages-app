import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/channel/compose.g.dart';
import '../../../core/errors/error_table.dart';
import '../../../core/format/format.dart';

/// What is attached to the message being written, the voice note and dictation. It tells the
/// composer when to redraw.
class ComposeController extends ChangeNotifier {
  ComposeController(this.api, {required this.subId});
  final ComposeApi api;

  /// The SIM the message would leave from, -1 when unknown.
  final int Function() subId;

  final files = <ComposeFile>[];

  /// The carrier's limit, once something was attached.
  int maxBytes = 0;
  AppError? error;

  /// Since when the microphone is held, or null.
  DateTime? recordingSince;

  /// Held past the cancel line.
  bool sliding = false;
  ComposeFile? voice;
  ComposePlayer? playing;

  /// What [playing] is about.
  String? current;
  bool dictating = false;

  bool _disposed = false;
  Future<bool>? _starting;
  Timer? _poll, _tick;

  int get bytes => files.fold(0, (sum, f) => sum + f.bytes);
  bool get tooBig => maxBytes > 0 && bytes > maxBytes;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _limits() async => maxBytes = (await api.limits(subId())).maxBytes;

  Future<void> take(Future<ComposePick> Function() from) async {
    final pick = await from();
    if (_disposed) return;
    error = pick.errorId == null ? null : errorFor(pick.errorId, pick.args);
    if (pick.files.isNotEmpty) {
      files.addAll(pick.files);
      await _limits();
    }
    _changed();
  }

  Future<void> addFiles(List<ComposeFile> more) async {
    if (more.isEmpty) return;
    files.addAll(more);
    await _limits();
    _changed();
  }

  void remove(ComposeFile f) {
    files.remove(f);
    _changed();
  }

  void dismissError() {
    error = null;
    _changed();
  }

  /// Takes the files for sending. Put them back with [addFiles] when it fails.
  List<ComposeFile> takeAll() {
    final all = [...files];
    files.clear();
    error = null;
    _changed();
    return all;
  }

  // ── Voice ──

  Future<void> startRecording() async {
    if (recordingSince != null || voice != null) return;
    recordingSince = DateTime.now();
    sliding = false;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _changed());
    _changed();
    _starting = api.startRecording(subId());
    if (!await _starting!) _endRecording();
  }

  void slide(bool cancel) {
    if (sliding == cancel || recordingSince == null) return;
    sliding = cancel;
    _changed();
  }

  void _endRecording() {
    _tick?.cancel();
    recordingSince = null;
    _changed();
  }

  /// The finger left the microphone: kept for review, or thrown away after a slide.
  Future<void> releaseRecording() async {
    if (recordingSince == null) return;
    final keep = !sliding;
    final started = await _starting;
    _endRecording();
    if (started != true) return;
    final file = await api.stopRecording(keep);
    if (_disposed || file == null) return;
    voice = file;
    await _limits();
    _changed();
  }

  void discardVoice() {
    voice = null;
    stopPlaying();
    _changed();
  }

  Future<void> play(String path) async {
    current = path;
    playing = await api.play(path);
    _changed();
    _poll?.cancel();
    if (playing!.playing) {
      _poll = Timer.periodic(const Duration(milliseconds: 250), (t) async {
        playing = await api.player();
        if (!playing!.playing) t.cancel();
        _changed();
      });
    }
  }

  void stopPlaying() {
    _poll?.cancel();
    playing = null;
    api.stopPlaying();
  }

  // ── Dictation ──

  /// The words heard, or null. The caller shows the notice for the online service first.
  Future<String?> dictate() async {
    dictating = true;
    _changed();
    try {
      return await api.dictate();
    } finally {
      dictating = false;
      _changed();
    }
  }

  String get sizeLine => '${formatBytes(bytes)} of ${formatBytes(maxBytes)}';

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _tick?.cancel();
    if (playing != null) api.stopPlaying();
    if (recordingSince != null) api.stopRecording(false);
    if (dictating) api.stopDictation();
    super.dispose();
  }
}
