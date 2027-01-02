// ignore_for_file: avoid_print

import 'dart:math' as math;

/// Global volatile blackhole sink to prevent Dead-Code Elimination (DCE).
///
/// Writing to this top-level variable prevents the Dart compiler (JIT and AOT)
/// from optimizing away benchmark loops or treating returned objects as dead.
@pragma('vm:entry-point')
Object? blackhole;

/// Non-null object assigned during loop calibration so the GC write barrier
/// matches benchmark loops that store retrieved singleton references.
final Object _calibrationSentinel = Object();

final RegExp _thousandsSeparator = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');

/// Runs [warmup], then measures [rounds] iterations of [run] and prints a
/// trimmed-median summary.
///
/// When [loopOverheadMicros] is supplied, prints both gross and net latency
/// (clamping net duration to at least 1 µs to avoid division by zero).
void runBenchmark({
  required String name,
  required void Function() warmup,
  required void Function() run,
  required int iterations,
  required int rounds,
  int? loopOverheadMicros,
  String unit = 'op',
  String rateUnit = 'ops',
}) {
  warmup();

  final times = <int>[]; // microseconds
  for (var r = 0; r < rounds; r++) {
    final sw = Stopwatch()..start();
    run();
    sw.stop();
    times.add(sw.elapsedMicroseconds);
  }

  final medianMicros = _trimmedMedianMicros(times);
  final grossMicrosPerOp = medianMicros / iterations;
  final grossOpsPerSec = (iterations / (math.max(1, medianMicros) / 1000000))
      .round();

  if (loopOverheadMicros == null) {
    print(
      '  $name:\n'
      '    Median: ${(medianMicros / 1000).toStringAsFixed(2)} ms '
      '(${grossMicrosPerOp.toStringAsFixed(2)} µs/$unit) '
      '| ${formatNumber(grossOpsPerSec)} $rateUnit/sec',
    );
    return;
  }

  // Net timing (subtracting calibrated loop overhead).
  final netMicros = math.max(1, medianMicros - loopOverheadMicros);
  final netNsPerOp = (netMicros / iterations) * 1000;
  final netOpsPerSec = (iterations / (netMicros / 1000000)).round();

  print(
    '  $name:\n'
    '    Gross: ${(medianMicros / 1000).toStringAsFixed(2)} ms '
    '(${(grossMicrosPerOp * 1000).toStringAsFixed(2)} ns/$unit) '
    '| ${formatNumber(grossOpsPerSec)} $rateUnit/sec\n'
    '    Net:   ${(netMicros / 1000).toStringAsFixed(2)} ms '
    '(${netNsPerOp.toStringAsFixed(2)} ns/$unit) '
    '| ${formatNumber(netOpsPerSec)} net-$rateUnit/sec',
  );
}

/// Calibrates empty-loop overhead with warmup rounds and outlier trimming
/// matching [runBenchmark], assigning a non-null [Object] sentinel to
/// [blackhole] so the GC write barrier matches object retrieval.
int calibrateLoopOverhead({
  required int iterations,
  required int rounds,
  int warmupRounds = 2,
}) {
  for (var r = 0; r < warmupRounds; r++) {
    for (var i = 0; i < iterations; i++) {
      blackhole = _calibrationSentinel;
    }
  }

  final times = <int>[];
  for (var r = 0; r < rounds; r++) {
    final sw = Stopwatch()..start();
    for (var i = 0; i < iterations; i++) {
      blackhole = _calibrationSentinel;
    }
    sw.stop();
    times.add(sw.elapsedMicroseconds);
  }

  return _trimmedMedianMicros(times);
}

/// Formats [number] with comma thousands separators.
String formatNumber(int number) =>
    number.toString().replaceAllMapped(_thousandsSeparator, (m) => '${m[1]},');

/// Drops the single minimum and maximum samples when more than two rounds are
/// recorded, then returns the median sample in microseconds.
int _trimmedMedianMicros(List<int> times) {
  times.sort();
  final trimmed = times.length > 2 ? times.sublist(1, times.length - 1) : times;
  return trimmed[trimmed.length ~/ 2];
}
