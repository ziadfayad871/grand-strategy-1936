// Frame timing for the phone: how long a frame took, kept in a small rolling
// window so the player can read a number instead of describing a feeling.
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

class FrameStats extends ChangeNotifier {
  FrameStats._();
  static final FrameStats instance = FrameStats._();

  static const int window = 120;

  bool enabled = false;
  final List<double> _ms = <double>[];

  /// Called by the app once per batch of frame timings.
  void record(Duration span) {
    final double ms = span.inMicroseconds / 1000.0;
    if (ms <= 0) return;
    _ms.add(ms);
    if (_ms.length > window) _ms.removeAt(0);
    if (enabled) notifyListeners();
  }

  int get samples => _ms.length;
  double get averageMs =>
      _ms.isEmpty ? 0 : _ms.reduce((double a, double b) => a + b) / _ms.length;
  double get worstMs => _ms.isEmpty ? 0 : _ms.reduce((double a, double b) => a > b ? a : b);

  void setEnabled(bool value) {
    if (enabled == value) return;
    enabled = value;
    if (!value) _ms.clear();
    notifyListeners();
  }

  void toggle() => setEnabled(!enabled);

  /// One line for the corner of the map, in the player's words.
  String line(bool arabic) {
    if (_ms.isEmpty) return arabic ? 'بنقيس…' : 'measuring…';
    final String avg = averageMs.toStringAsFixed(1);
    final String worst = worstMs.toStringAsFixed(0);
    return arabic ? 'الإطار $avg مللي · أسوأ $worst' : 'frame $avg ms · worst $worst';
  }
}

/// Starts collecting frame timings for the life of the app.
void watchFrameStats() {
  SchedulerBinding.instance.addTimingsCallback((List<FrameTiming> timings) {
    for (final FrameTiming timing in timings) {
      FrameStats.instance.record(timing.totalSpan);
    }
  });
}
