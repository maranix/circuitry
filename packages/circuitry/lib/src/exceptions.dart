import 'package:circuitry/src/utils.dart';
import 'package:circuitry/src/wire.dart';

/// Base exception for all circuit-related errors.
sealed class const CircuitException(final String message) implements Exception {
  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when multiple wires are registered with the same [WireKey].
final class const DuplicateWireException(
  super.message, {
  required final WireKey key,
}) extends CircuitException;

/// Thrown when a wire requires a dependency that was not provided to the circuit.
final class const MissingWireException(
  super.message, {
  required final WireKey missingKey,
  final WireKey? requiredBy,
}) extends CircuitException;

/// Thrown when a dependency cycle is detected in the circuit graph.
final class const CircularDependencyException(
  super.message, {
  required final List<WireKey> cycle,
}) extends CircuitException;

/// Thrown when looking up a wire that does not exist in the circuit.
final class const WireNotFoundException(
  super.message, {
  required final WireKey key,
}) extends CircuitException;

/// Thrown when attempting to resolve dependencies on a disposed [Circuit].
final class const DisposedCircuitException([
  super.message = 'The Circuit has been disposed and cannot be used.',
]) extends CircuitException;

/// Captures a single wire disposal failure with its [key] and topological [waveLevel].
final class const WireDisposalError({
  required final WireKey key,
  required final int waveLevel,
  required final Object error,
  required final StackTrace stackTrace,
}) {
  @override
  String toString() =>
      'WireDisposalError(${formatWireKey(key)} at wave $waveLevel: $error)';
}

/// Thrown when one or more asynchronous wires fail to initialize in a wave.
final class const AsyncInitializationException(
  super.message, {
  required final int waveLevel,
  required final List<WireKey> keys,
  required final List<Object> errors,
  required final List<StackTrace> stackTraces,
  final List<WireDisposalError> rollbackErrors = const [],
}) extends CircuitException {
  @override
  String toString() {
    final buffer = StringBuffer(
      _formatMultiFailure(
        runtimeType,
        message,
        errors,
        stackTraces,
        keys: keys,
      ),
    );
    if (rollbackErrors.isNotEmpty) {
      buffer.write('\nRollback disposal failures (${rollbackErrors.length}):');
      for (var i = 0; i < rollbackErrors.length; i++) {
        final entry = rollbackErrors[i];
        buffer.write(
          '\n[$i] ${formatWireKey(entry.key)} (wave ${entry.waveLevel}): ${entry.error}',
        );
        final trace = entry.stackTrace.toString();
        if (trace.isNotEmpty) {
          buffer.write('\n$trace');
        }
      }
    }
    return buffer.toString();
  }
}

/// Thrown when one or more disposal callbacks throw during circuit shutdown.
final class const DisposalException(
  super.message, {
  final List<WireKey> keys = const [],
  required final List<Object> errors,
  required final List<StackTrace> stackTraces,
  final List<WireDisposalError> entries = const [],
}) extends CircuitException {
  @override
  String toString() => _formatMultiFailure(
    runtimeType,
    message,
    errors,
    stackTraces,
    keys: keys,
    entries: entries,
  );
}

String _formatMultiFailure(
  Type type,
  String message,
  List<Object> errors,
  List<StackTrace> stackTraces, {
  List<WireKey> keys = const [],
  List<WireDisposalError> entries = const [],
}) {
  if (entries.isNotEmpty) {
    final buffer = StringBuffer(
      '$type: $message (${entries.length} failure(s))',
    );
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      buffer.write(
        '\n[$i] ${formatWireKey(entry.key)} (wave ${entry.waveLevel}): ${entry.error}',
      );
      final trace = entry.stackTrace.toString();
      if (trace.isNotEmpty) {
        buffer.write('\n$trace');
      }
    }
    return buffer.toString();
  }
  final buffer = StringBuffer('$type: $message (${errors.length} failure(s))');
  for (var i = 0; i < errors.length; i++) {
    final keyLabel = i < keys.length ? '${formatWireKey(keys[i])}: ' : '';
    buffer.write('\n[$i] $keyLabel${errors[i]}');
    if (i < stackTraces.length) {
      final trace = stackTraces[i].toString();
      if (trace.isNotEmpty) {
        buffer.write('\n$trace');
      }
    }
  }
  return buffer.toString();
}
