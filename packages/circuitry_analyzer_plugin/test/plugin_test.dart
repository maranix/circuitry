import 'dart:io';

// PluginRegistry's abstract interface references analyzer/analysis_server_plugin
// src/ types, so PluginRegistryImpl is the smallest way to exercise register().
import 'package:analysis_server_plugin/src/registry.dart';
import 'package:analyzer/dart/analysis/features.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart';
import 'package:circuitry_analyzer_plugin/circuitry_analyzer_plugin.dart';
import 'package:test/test.dart';

void main() {
  group('CircuitryPlugin registration', () {
    test('registers all 4 warning rules with warning severity', () {
      final plugin = CircuitryPlugin();
      expect(plugin.name, equals('Circuitry Analyzer Plugin'));

      final registry = PluginRegistryImpl('circuitry_analyzer_plugin');
      plugin.register(registry);

      // Verify all 4 rules are registered as warning rules (enabled by default)
      expect(registry.warningRules, hasLength(4));
      expect(registry.lintRules, isEmpty);

      final registeredNames = registry.warningRules.keys.toSet();
      expect(
        registeredNames,
        containsAll([
          'circuitry_duplicate_wire',
          'circuitry_missing_wire',
          'circuitry_prefer_trigger_wire',
          'circuitry_avoid_async_in_wire',
        ]),
      );

      // Verify every diagnostic code on every rule has WARNING severity
      for (final rule in registry.warningRules.values) {
        expect(rule.diagnosticCodes, isNotEmpty);
        for (final code in rule.diagnosticCodes) {
          expect(
            code.severity,
            equals(DiagnosticSeverity.WARNING),
            reason:
                'Rule ${rule.name} (${code.lowerCaseUniqueName}) must have WARNING severity',
          );
        }
      }
    });

    test('does not export internal wire_analysis_utils from barrel', () {
      final result = parseFile(
        path: File('lib/circuitry_analyzer_plugin.dart').absolute.path,
        featureSet: FeatureSet.latestLanguageVersion(),
      );
      final exports = result.unit.directives
          .whereType<ExportDirective>()
          .map((directive) => directive.uri.stringValue)
          .nonNulls
          .toList();

      expect(
        exports,
        unorderedEquals([
          'src/plugin.dart',
          'src/rules/circuitry_avoid_async_in_wire_rule.dart',
          'src/rules/circuitry_duplicate_wire_rule.dart',
          'src/rules/circuitry_missing_wire_rule.dart',
          'src/rules/circuitry_prefer_trigger_wire_rule.dart',
        ]),
      );
      expect(
        exports.any((uri) => uri.contains('wire_analysis_utils')),
        isFalse,
      );
    });
  });
}
