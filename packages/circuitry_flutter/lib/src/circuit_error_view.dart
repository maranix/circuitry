import 'package:circuitry/circuitry.dart';
import 'package:circuitry_flutter/src/circuit_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// A pure-widgets error panel for displaying a [CircuitFailure] from [CircuitProvider].
///
/// In debug builds ([kDebugMode]), renders a scrollable diagnostic view with structured
/// details for every [CircuitException] variant (including failing async wire keys,
/// wave levels, rollback disposal failures, missing/duplicate keys, and cycle chains).
///
/// In profile and release builds, the debug view is strictly gated behind `if (!kDebugMode)`
/// so the compiler tree-shakes all dependency names, wire keys, cycle paths, and stack
/// traces from production binaries, rendering a minimal generic fallback instead.
///
/// Uses only `package:flutter/widgets.dart` and `package:flutter/foundation.dart`, so it
/// can be mounted directly at the root of an app without a Material or Cupertino ancestor.
final class const CircuitErrorView(final CircuitFailure failure, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return const _ReleaseCircuitErrorFallback();
    }
    return _DebugCircuitErrorView(failure);
  }
}

Widget _ensureDirectionality(BuildContext context, Widget child) {
  if (Directionality.maybeOf(context) != null) {
    return child;
  }
  return Directionality(textDirection: .ltr, child: child);
}

const Color _kBackground = Color(0xFF0D1117);
const Color _kCardSurface = Color(0xFF161B22);
const Color _kEntrySurface = Color(0xFF1C2128);
const Color _kBorder = Color(0xFF30363D);
const Color _kTextPrimary = Color(0xFFE6EDF3);
const Color _kTextSecondary = Color(0xFF9BA7B4);
const Color _kAccentRed = Color(0xFFF87171);
const Color _kAccentAmber = Color(0xFFFBBF24);
const Color _kAccentTeal = Color(0xFF2DD4BF);

const List<String> _kMonoFallback = ['Menlo', 'Courier New', 'monospace'];

const TextStyle _kMonoStyle = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: _kMonoFallback,
  fontSize: 13,
  height: 1.45,
  color: _kTextPrimary,
  decoration: .none,
);

const TextStyle _kFallbackStyle = TextStyle(
  fontSize: 15,
  height: 1.4,
  color: _kTextPrimary,
  decoration: .none,
);

final class const _ReleaseCircuitErrorFallback() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final content = ColoredBox(
      color: _kBackground,
      child: Center(
        child: Padding(
          padding:
              (MediaQuery.maybePaddingOf(context) ?? .zero) + const .all(24),
          child: const Text(
            'Initialization failed.',
            textAlign: .center,
            style: _kFallbackStyle,
          ),
        ),
      ),
    );
    return _ensureDirectionality(context, content);
  }
}

final class const _DebugCircuitErrorView(final CircuitFailure failure)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final padding =
        (MediaQuery.maybePaddingOf(context) ?? .zero) + const .all(16);
    final view = ColoredBox(
      color: _kBackground,
      child: SizedBox.expand(
        child: SingleChildScrollView(
          padding: padding,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _kCardSurface,
                  borderRadius: const .all(.circular(10)),
                  border: Border.all(color: _kBorder),
                ),
                child: Padding(
                  padding: const .all(16),
                  child: _buildFailureBody(failure),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return _ensureDirectionality(context, view);
  }

  Widget _buildFailureBody(CircuitFailure failure) => switch (failure.error) {
    final CircuitException exception => _buildCircuitException(exception),
    final error => _buildGenericFailure(
      error: error,
      stackTrace: failure.stackTrace,
    ),
  };

  Widget _buildCircuitException(CircuitException error) => switch (error) {
    AsyncInitializationException(
      :final waveLevel,
      :final keys,
      :final errors,
      :final stackTraces,
      :final rollbackErrors,
    ) =>
      _buildAsyncInitialization(
        waveLevel: waveLevel,
        keys: keys,
        errors: errors,
        stackTraces: stackTraces,
        rollbackErrors: rollbackErrors,
      ),
    MissingWireException(:final missingKey, :final requiredBy) =>
      _buildMissingWire(missingKey: missingKey, requiredBy: requiredBy),
    DuplicateWireException(:final key) => _buildDuplicateWire(key: key),
    CircularDependencyException(:final cycle) => _buildCircularDependency(
      cycle: cycle,
    ),
    WireNotFoundException(:final key) => _buildWireNotFound(key: key),
    DisposedCircuitException(:final message) => _buildDisposedCircuit(
      message: message,
    ),
    DisposalException(
      :final message,
      :final entries,
      :final keys,
      :final errors,
      :final stackTraces,
    ) =>
      _buildDisposal(
        message: message,
        entries: entries,
        keys: keys,
        errors: errors,
        stackTraces: stackTraces,
      ),
  };

  Widget _buildAsyncInitialization({
    required int waveLevel,
    required List<WireKey> keys,
    required List<Object> errors,
    required List<StackTrace> stackTraces,
    required List<WireDisposalError> rollbackErrors,
  }) {
    final count = errors.length;
    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        const _SectionHeader(
          label: 'ASYNC INITIALIZATION FAILED',
          accent: _kAccentRed,
        ),
        const SizedBox(height: 8),
        _MetaLine(
          label: 'Wave level',
          value: '$waveLevel',
          accent: _kAccentTeal,
        ),
        const SizedBox(height: 4),
        _MetaLine(label: 'Failure count', value: '$count', accent: _kAccentRed),
        const SizedBox(height: 12),
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _ErrorEntryCard(
            index: i,
            title: i < keys.length ? keys[i].format() : null,
            error: errors[i],
            stackTrace: i < stackTraces.length ? stackTraces[i] : null,
            accent: _kAccentRed,
          ),
        ],
        if (rollbackErrors.isNotEmpty) ...[
          const SizedBox(height: 16),
          _SectionHeader(
            label: 'ROLLBACK FAILURES (${rollbackErrors.length})',
            accent: _kAccentAmber,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < rollbackErrors.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _ErrorEntryCard(
              index: i,
              title: rollbackErrors[i].key.format(),
              subtitle: 'Wave level: ${rollbackErrors[i].waveLevel}',
              error: rollbackErrors[i].error,
              stackTrace: rollbackErrors[i].stackTrace,
              accent: _kAccentAmber,
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildMissingWire({
    required WireKey missingKey,
    required WireKey? requiredBy,
  }) => Column(
    crossAxisAlignment: .start,
    mainAxisSize: .min,
    children: [
      const _SectionHeader(label: 'MISSING WIRE', accent: _kAccentRed),
      const SizedBox(height: 10),
      _CodeBlock(
        label: 'Missing key',
        text: missingKey.format(),
        accent: _kAccentRed,
      ),
      if (requiredBy != null) ...[
        const SizedBox(height: 10),
        _CodeBlock(
          label: 'Required by',
          text: requiredBy.format(),
          accent: _kAccentTeal,
        ),
      ],
    ],
  );

  Widget _buildDuplicateWire({required WireKey key}) => Column(
    crossAxisAlignment: .start,
    mainAxisSize: .min,
    children: [
      const _SectionHeader(label: 'DUPLICATE WIRE', accent: _kAccentAmber),
      const SizedBox(height: 10),
      _CodeBlock(
        label: 'Duplicate key',
        text: key.format(),
        accent: _kAccentAmber,
      ),
    ],
  );

  Widget _buildCircularDependency({required List<WireKey> cycle}) => Column(
    crossAxisAlignment: .start,
    mainAxisSize: .min,
    children: [
      const _SectionHeader(label: 'CIRCULAR DEPENDENCY', accent: _kAccentRed),
      const SizedBox(height: 10),
      _CodeBlock(
        label: 'Cycle path',
        text: cycle.map((k) => k.format()).join(' -> '),
        accent: _kAccentRed,
      ),
    ],
  );

  Widget _buildWireNotFound({required WireKey key}) => Column(
    crossAxisAlignment: .start,
    mainAxisSize: .min,
    children: [
      const _SectionHeader(label: 'WIRE NOT FOUND', accent: _kAccentRed),
      const SizedBox(height: 10),
      _CodeBlock(label: 'Missing key', text: key.format(), accent: _kAccentRed),
    ],
  );

  Widget _buildDisposedCircuit({required String message}) => Column(
    crossAxisAlignment: .start,
    mainAxisSize: .min,
    children: [
      const _SectionHeader(label: 'DISPOSED CIRCUIT', accent: _kAccentAmber),
      const SizedBox(height: 10),
      _CodeBlock(label: 'Message', text: message, accent: _kAccentAmber),
    ],
  );

  Widget _buildDisposal({
    required String message,
    required List<WireDisposalError> entries,
    required List<WireKey> keys,
    required List<Object> errors,
    required List<StackTrace> stackTraces,
  }) => Column(
    crossAxisAlignment: .start,
    mainAxisSize: .min,
    children: [
      const _SectionHeader(label: 'DISPOSAL FAILED', accent: _kAccentAmber),
      const SizedBox(height: 10),
      _CodeBlock(label: 'Message', text: message, accent: _kAccentAmber),
      if (entries.isNotEmpty) ...[
        const SizedBox(height: 12),
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _ErrorEntryCard(
            index: i,
            title: entries[i].key.format(),
            subtitle: 'Wave level: ${entries[i].waveLevel}',
            error: entries[i].error,
            stackTrace: entries[i].stackTrace,
            accent: _kAccentAmber,
          ),
        ],
      ] else if (errors.isNotEmpty) ...[
        const SizedBox(height: 12),
        for (var i = 0; i < errors.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _ErrorEntryCard(
            index: i,
            title: i < keys.length ? keys[i].format() : null,
            error: errors[i],
            stackTrace: i < stackTraces.length ? stackTraces[i] : null,
            accent: _kAccentAmber,
          ),
        ],
      ],
    ],
  );

  Widget _buildGenericFailure({
    required Object error,
    required StackTrace? stackTrace,
  }) {
    final trace = stackTrace?.toString();
    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        const _SectionHeader(
          label: 'CIRCUIT INITIALIZATION FAILED',
          accent: _kAccentRed,
        ),
        const SizedBox(height: 10),
        _MetaLine(
          label: 'Error type',
          value: '${error.runtimeType}',
          accent: _kAccentTeal,
        ),
        const SizedBox(height: 10),
        _CodeBlock(label: 'Error', text: '$error', accent: _kAccentRed),
        if (trace != null && trace.isNotEmpty) ...[
          const SizedBox(height: 10),
          _CodeBlock(
            label: 'Stack trace',
            text: trace,
            accent: _kTextSecondary,
          ),
        ],
      ],
    );
  }
}

final class const _SectionHeader({
  required final String label,
  required final Color accent,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: .center,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: accent,
          borderRadius: const .all(.circular(2)),
        ),
        child: const SizedBox(width: 4, height: 16),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          label,
          style: _kMonoStyle.copyWith(
            fontSize: 12,
            fontWeight: .w700,
            letterSpacing: 0.6,
            color: accent,
          ),
        ),
      ),
    ],
  );
}

final class const _MetaLine({
  required final String label,
  required final String value,
  required final Color accent,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$label: ',
          style: _kMonoStyle.copyWith(color: _kTextSecondary),
        ),
        TextSpan(
          text: value,
          style: _kMonoStyle.copyWith(fontWeight: .w600, color: accent),
        ),
      ],
    ),
  );
}

final class const _CodeBlock({
  required final String label,
  required final String text,
  required final Color accent,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .start,
    mainAxisSize: .min,
    children: [
      Text(
        label,
        style: _kMonoStyle.copyWith(fontSize: 11, color: _kTextSecondary),
      ),
      const SizedBox(height: 4),
      DecoratedBox(
        decoration: BoxDecoration(
          color: _kEntrySurface,
          borderRadius: const .all(.circular(6)),
          border: Border(left: BorderSide(color: accent, width: 3)),
        ),
        child: Padding(
          padding: const .symmetric(horizontal: 10, vertical: 8),
          child: SizedBox(
            width: .infinity,
            child: Text(text, style: _kMonoStyle),
          ),
        ),
      ),
    ],
  );
}

final class const _ErrorEntryCard({
  required final int index,
  final String? title,
  final String? subtitle,
  required final Object error,
  final StackTrace? stackTrace,
  required final Color accent,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final trace = stackTrace?.toString();
    final heading = title != null ? '[${index + 1}] $title' : '[${index + 1}]';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _kEntrySurface,
        borderRadius: const .all(.circular(6)),
        border: Border.all(color: _kBorder),
      ),
      child: Padding(
        padding: const .all(10),
        child: Column(
          crossAxisAlignment: .start,
          mainAxisSize: .min,
          children: [
            Text(
              heading,
              style: _kMonoStyle.copyWith(fontWeight: .w700, color: accent),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: _kMonoStyle.copyWith(fontSize: 12, color: _kAccentTeal),
              ),
            ],
            const SizedBox(height: 6),
            Text('$error', style: _kMonoStyle),
            if (trace != null && trace.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Stack trace',
                style: _kMonoStyle.copyWith(
                  fontSize: 11,
                  color: _kTextSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                trace,
                style: _kMonoStyle.copyWith(
                  fontSize: 11.5,
                  color: _kTextSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
