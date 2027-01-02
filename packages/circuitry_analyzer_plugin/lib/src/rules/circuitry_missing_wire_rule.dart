import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/error/error.dart';
import 'package:circuitry_analyzer_plugin/src/utils/wire_analysis_utils.dart';

/// Warns when a declared dependency is missing from a statically declared circuit wire list.
final class CircuitryMissingWireRule() extends AnalysisRule {
  static const LintCode code = LintCode(
    'circuitry_missing_wire',
    "Missing dependency wire for key '{0}' required by '{1}'.",
    correctionMessage: "Add a wire providing '{0}' to the circuit.",
    severity: .WARNING,
  );

  this
    : super(
        name: 'circuitry_missing_wire',
        description: 'Warns when declared dependencies are missing from a static wire list.',
      );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    final visitor = _CircuitryMissingWireVisitor(this);
    registry.addMethodInvocation(this, visitor);
    registry.addInstanceCreationExpression(this, visitor);
  }
}

class _CircuitryMissingWireVisitor(final AnalysisRule rule)
    extends SimpleAstVisitor<void> {
  @override
  void visitMethodInvocation(MethodInvocation node) {
    final wiresList = extractCircuitWiresList(node);
    if (wiresList != null) {
      _checkMissingWires(wiresList);
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final wiresList = extractCircuitWiresList(node);
    if (wiresList != null) {
      _checkMissingWires(wiresList);
    }
  }

  void _checkMissingWires(ListLiteral wiresList) {
    final declaredWires = <WireDeclarationInfo>[];
    final providedKeys = <WireKeyRecord>{};
    final providedTypes = <DartType>{};

    for (final element in wiresList.elements) {
      // Bail out on SpreadElement, IfElement, ForElement, NullAwareElement,
      // non-wire expressions, unresolved output types, or dynamic output tags
      // so conditional/dynamic providers cannot trigger false positives.
      if (element is! Expression) return;
      final wire = extractWireDeclaration(element);
      if (wire == null || wire.outputType is InvalidType || wire.tag.isOpaque) {
        return;
      }

      declaredWires.add(wire);
      providedKeys.add(wire.key);
      providedTypes.add(wire.outputType);
    }

    for (final wire in declaredWires) {
      final reportedMissing = <WireKeyRecord>{};
      for (final dep in wire.dependencies) {
        if (dep.type is InvalidType ||
            dep.type is DynamicType ||
            dep.tag.isOpaque) {
          continue;
        }
        final key = dep.key;
        if (providedKeys.contains(key) || !reportedMissing.add(key)) {
          continue;
        }
        final tagNode = dep.tagNode;
        final targetNode = (tagNode != null && providedTypes.contains(dep.type))
            ? tagNode
            : (dep.sourceNode is AstNode
                  ? dep.sourceNode as AstNode
                  : wire.node);
        rule.reportAtNode(
          targetNode,
          arguments: [key.displayString, wire.outputType.getDisplayString()],
        );
      }
    }
  }
}
