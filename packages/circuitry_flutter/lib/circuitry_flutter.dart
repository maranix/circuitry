/// Flutter integration for Circuitry, a zero-codegen graph-based dependency injection engine.
///
/// This package bridges the pure Dart `circuitry` Directed Acyclic Graph (DAG) container
/// into the Flutter widget tree. It provides inherited widget scoping, reactive asynchronous
/// compilation lifecycle states, and automatic reverse topological disposal.
///
/// ## Key Concepts
///
/// * [CircuitProvider], the composition root widget that manages asynchronous DAG compilation,
///   runs optional [CircuitStateListener] callbacks via its `listener` parameter outside the build
///   phase, or synchronously injects pre-built containers via [CircuitProvider.value].
/// * [CircuitState], the sealed state hierarchy ([CircuitBuilding], [CircuitReady], [CircuitFailure])
///   used to reactively render splash screens, main applications, or error views.
/// * [CircuitErrorView], a pure-widgets error panel for [CircuitFailure] that shows full
///   structured diagnostics in debug builds and a generic fallback in profile/release builds.
/// * [CircuitBuilder] (and [CircuitBuilder.tagged]), a leaf widget for localized dependency reads
///   with per-tag rebuild isolation.
/// * [CircuitProvider.of] and [CircuitProvider.maybeOf], descendant accessors for querying the
///   ambient [Circuit] container from any [BuildContext] (with optional `tag`).
/// * [TriggerWire] and [CircuitAction], action blueprint singletons evaluated lazily and retained
///   for repeated zero-churn invocations.
/// * [CircuitGraphView], the read-only compiled DAG view exposed via [Circuit.graph].
///
/// ## Quickstart
///
/// ```dart
/// import 'package:circuitry_flutter/circuitry_flutter.dart';
/// import 'package:flutter/widgets.dart';
///
/// final class const DatabaseConfig(final String path);
///
/// final class DatabaseService(final DatabaseConfig config) {
///   static Future<DatabaseService> connect(DatabaseConfig config) async =>
///       DatabaseService(config);
///   Future<void> close() async {}
/// }
///
/// final class UserRepository(final DatabaseService db);
///
/// final class SignOutAction(final UserRepository users) implements CircuitAction {
///   Future<void> call() async {}
/// }
///
/// final class MyApp extends StatelessWidget {
///   const MyApp({super.key});
///
///   // Keep wire recipes cached rather than allocating them inline inside build().
///   static final List<CircuitWire> _wires = [
///     Wire(() => const DatabaseConfig('app.db')),
///     AsyncWire.takes<DatabaseConfig>().to(
///       DatabaseService.connect,
///       onDispose: (db) => db.close(),
///     ),
///     Wire.takes<DatabaseService>().to(UserRepository.new),
///     TriggerWire.takes<UserRepository>().to(SignOutAction.new),
///   ];
///
///   @override
///   Widget build(BuildContext context) {
///     return CircuitProvider(
///       wires: _wires,
///       listener: (context, state) {
///         if (state case CircuitReady(:final circuit)) {
///           final CircuitGraphView graph = circuit.graph;
///           assert(graph.isCompiled);
///         }
///       },
///       builder: (context, state) => switch (state) {
///         CircuitReady() => const MainApp(),
///         CircuitBuilding() => const SplashScreen(),
///         CircuitFailure() && final failure => CircuitErrorView(failure),
///       },
///     );
///   }
/// }
///
/// final class MainApp extends StatelessWidget {
///   const MainApp({super.key});
///
///   @override
///   Widget build(BuildContext context) => CircuitBuilder<SignOutAction>(
///     builder: (context, signOut) => GestureDetector(
///       onTap: signOut.call,
///       child: const Text('Sign out'),
///     ),
///   );
/// }
/// ```
///
/// This library also re-exports `package:circuitry/circuitry.dart`, providing direct access
/// to [Circuit], [Wire], [AsyncWire], [TriggerWire], [CircuitAction], [CircuitWire],
/// [CircuitGraphView], and related types without requiring an explicit import of the pure Dart core.
library;

export 'package:circuitry/circuitry.dart';

export 'src/circuit_builder.dart';
export 'src/circuit_error_view.dart';
export 'src/circuit_provider.dart';
export 'src/circuit_state.dart';
