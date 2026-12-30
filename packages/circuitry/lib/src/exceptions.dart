import 'package:circuitry/src/utils.dart';
import 'package:circuitry/src/wire.dart';

/// Base exception for all circuit-related errors.
sealed class const CircuitException(final String message) implements Exception {
  @override
  String toString() => '$runtimeType: $message';
}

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

/// Thrown when an error occurs while resolving a wire during `Circuit.build`.
final class const CircuitBuildException(
  super.message, {
  required final WireKey failingKey,
  required final int waveLevel,
  final List<WireKey> dependencyPath = const [],
  required final Object cause,
  required final StackTrace causeStackTrace,
  final List<WireDisposalError> rollbackErrors = const [],
}) extends CircuitException;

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

/// Thrown when one or more disposal callbacks throw during circuit shutdown.
final class const DisposalException(
  super.message, {
  required final List<WireDisposalError> entries,
}) extends CircuitException {
  /// The individual thrown errors in reverse topological wave order.
  List<Object> get errors =>
      entries.map((entry) => entry.error).toList(growable: false);

  /// The stack traces corresponding to [errors].
  List<StackTrace> get stackTraces =>
      entries.map((entry) => entry.stackTrace).toList(growable: false);
}
