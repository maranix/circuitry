import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

/// Represents the supported kinds of Circuitry wires.
///
/// Serves as the single source of truth for wire type recognition and validation.
enum const WireKind(
  final String typeName, {
  required final bool isSync,
  required final bool isTrigger,
}) {
  synchronous('Wire', isSync: true, isTrigger: false),
  asynchronous('AsyncWire', isSync: false, isTrigger: false),
  trigger('TriggerWire', isSync: false, isTrigger: true);

  /// Registry mapping wire type names to their corresponding [WireKind].
  static final Map<String, WireKind> byName = {
    for (final kind in values) kind.typeName: kind,
  };

  /// Resolves a [WireKind] from a type name string.
  static WireKind? fromName(String? name) => byName[name];
}

/// Resolved semantic identity of a wire tag (`Enum?`).
final class const WireTag(
  /// Canonical identifier (`<libraryUri>::<enumName>::<constantName>`), or
  /// `null` when untagged or [isOpaque].
  final String? canonicalId,

  /// Human-readable display label (e.g. `Environment.dev`), or `null` when
  /// untagged.
  final String? displayString, {

  /// Whether the tag expression cannot be statically resolved to a single enum
  /// constant or `null`.
  final bool isOpaque = false,
}) {
  static const WireTag untagged = WireTag(null, null);
  static const WireTag opaque = WireTag(null, null, isOpaque: true);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WireTag &&
          !isOpaque &&
          !other.isOpaque &&
          canonicalId == other.canonicalId);

  @override
  int get hashCode => Object.hash(canonicalId, isOpaque);
}

/// Represents the normalized record tuple key for a wire: `(Type, Enum?)`.
final class WireKeyRecord({
  required final DartType type,
  final WireTag tag = .untagged,
}) {
  final String displayString = switch (tag.displayString) {
    final label? => '(${type.getDisplayString()}, $label)',
    null => type.getDisplayString(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WireKeyRecord && type == other.type && tag == other.tag);

  @override
  int get hashCode => Object.hash(type, tag);

  @override
  String toString() => displayString;
}

/// Represents a declared dependency of a wire.
final class WireDependencyInfo({
  required final DartType type,
  required final WireTag tag,
  required final SyntacticEntity sourceNode,
  final Expression? tagNode,
}) {
  WireKeyRecord get key => WireKeyRecord(type: type, tag: tag);
}

/// Represents static information extracted from a wire declaration expression.
final class WireDeclarationInfo({
  required final Expression node,
  required final DartType outputType,
  required final WireTag tag,
  required final List<WireDependencyInfo> dependencies,
  required final WireKind kind,
  required final Expression? factoryExpression,
}) {
  bool get isSyncWire => kind.isSync;
  bool get isTriggerWire => kind.isTrigger;

  WireKeyRecord get key => WireKeyRecord(type: outputType, tag: tag);
}

bool _isFromCircuitryPackage(Element? element) {
  final uri = element?.library?.uri;
  if (uri == null || uri.scheme != 'package') return false;
  final firstSegment = uri.pathSegments.firstOrNull;
  return firstSegment == 'circuitry' || firstSegment == 'circuitry_flutter';
}

Element? _resolveExpressionElement(Expression? expr) => switch (expr) {
  SimpleIdentifier(:final element) => element,
  PrefixedIdentifier(:final identifier) => identifier.element,
  PropertyAccess(:final propertyName) => propertyName.element,
  DotShorthandPropertyAccess(:final propertyName) => propertyName.element,
  ParenthesizedExpression(:final expression) => _resolveExpressionElement(
    expression,
  ),
  _ => null,
};

WireKind? _wireKindFromElement(Element? element) {
  final normalized = element is ConstructorElement
      ? element.enclosingElement
      : element;
  if (normalized == null || !_isFromCircuitryPackage(normalized)) return null;
  return WireKind.fromName(normalized.name);
}

/// Extracts a named argument by [name] from an [ArgumentList].
Expression? extractNamedArgument(ArgumentList argumentList, String name) {
  for (final arg in argumentList.arguments) {
    if (arg is NamedArgument && arg.name.lexeme == name) {
      return arg.argumentExpression;
    }
  }
  return null;
}

/// Extracts the first positional argument from an [ArgumentList].
Expression? extractPositionalArgument(ArgumentList argumentList) {
  for (final arg in argumentList.arguments) {
    if (arg is! NamedArgument) {
      return arg.argumentExpression;
    }
  }
  return null;
}

/// Extracts the output [DartType] from an AST [Expression] or fallback [TypeArgumentList].
DartType? extractOutputType(Expression expr, [TypeArgumentList? fallbackArgs]) {
  final staticType = expr.staticType;
  if (staticType is InterfaceType && staticType.typeArguments.isNotEmpty) {
    return staticType.typeArguments.firstOrNull;
  }
  return fallbackArgs?.arguments.firstOrNull?.type;
}

WireTag? _wireTagFromConstant(DartObject? constant) {
  if (constant == null || !constant.hasKnownValue) return null;
  if (constant.isNull) return .untagged;

  final type = constant.type;
  final fieldName = constant.getField('_name')?.toStringValue();
  if (type is InterfaceType && fieldName != null) {
    final element = type.element;
    final enumName = element.name;
    if (element is EnumElement && enumName != null) {
      return WireTag(
        '${element.library.uri}::$enumName::$fieldName',
        '$enumName.$fieldName',
      );
    }
  }
  return null;
}

/// Resolves a tag [Expression] to its semantic [WireTag] identity.
///
/// Returns [WireTag.untagged] when [expression] is `null` or evaluates to `null`,
/// a canonical enum identity for enum constants and `const` references to them,
/// and [WireTag.opaque] for dynamic or unresolvable expressions.
WireTag extractTag(Expression? expression) {
  if (expression == null) return .untagged;

  var current = expression;
  while (current is ParenthesizedExpression) {
    current = current.expression;
  }

  if (current is NullLiteral) return .untagged;

  final element = _resolveExpressionElement(current);
  final variable = switch (element) {
    GetterElement(:final variable) => variable,
    VariableElement() => element,
    _ => null,
  };

  if (variable == null) return .opaque;

  if (variable is FieldElement && variable.isEnumConstant) {
    final enclosing = variable.enclosingElement;
    final enumName = enclosing.name;
    final fieldName = variable.name;
    if (enclosing is EnumElement && enumName != null && fieldName != null) {
      return WireTag(
        '${enclosing.library.uri}::$enumName::$fieldName',
        '$enumName.$fieldName',
      );
    }
    return .opaque;
  }

  if (variable.isConst) {
    return _wireTagFromConstant(variable.computeConstantValue()) ?? .opaque;
  }

  return .opaque;
}

/// Extracts [WireDeclarationInfo] from an AST [Expression].
WireDeclarationInfo? extractWireDeclaration(Expression expr) {
  // Case 1: Direct instance creation (e.g., Wire(() => ...), c.Wire(() => ...))
  if (expr is InstanceCreationExpression) {
    final constructor = expr.constructorName;
    final ctorType = constructor.type.type;
    if (ctorType is! InterfaceType) return null;

    final kind = _wireKindFromElement(ctorType.element);
    if (kind == null) return null;

    final outputType = extractOutputType(expr, constructor.type.typeArguments);
    if (outputType == null) return null;

    return WireDeclarationInfo(
      node: expr,
      outputType: outputType,
      tag: .untagged,
      dependencies: const [],
      kind: kind,
      factoryExpression: extractPositionalArgument(expr.argumentList),
    );
  }

  // Case 2: MethodInvocation
  if (expr is MethodInvocation) {
    final methodName = expr.methodName.name;
    final target = expr.target;

    // Sub-case 2a: Constructor-like invocation (e.g., unresolved or prefixed edge form)
    if (target == null || _resolveExpressionElement(target) is PrefixElement) {
      final kind = _wireKindFromElement(expr.methodName.element);
      if (kind != null) {
        final outputType = extractOutputType(expr, expr.typeArguments);
        if (outputType == null) return null;

        return WireDeclarationInfo(
          node: expr,
          outputType: outputType,
          tag: .untagged,
          dependencies: const [],
          kind: kind,
          factoryExpression: extractPositionalArgument(expr.argumentList),
        );
      }
    }

    // Sub-case 2b: Wire.tag(...) / AsyncWire.tag(...) / TriggerWire.tag(...)
    if (target != null && methodName == 'tag') {
      final kind = _wireKindFromElement(_resolveExpressionElement(target));
      if (kind != null) {
        final outputType = extractOutputType(expr, expr.typeArguments);
        if (outputType == null) return null;

        return WireDeclarationInfo(
          node: expr,
          outputType: outputType,
          tag: extractTag(extractNamedArgument(expr.argumentList, 'tag')),
          dependencies: const [],
          kind: kind,
          factoryExpression: extractPositionalArgument(expr.argumentList),
        );
      }
    }

    // Sub-case 2c: Fluent builder chain ending in `.to(...)`
    if (methodName == 'to') {
      var currentTarget = target;
      final dependencies = <WireDependencyInfo>[];

      while (currentTarget is MethodInvocation) {
        final targetMethodName = currentTarget.methodName.name;
        if (targetMethodName == 'takes') {
          final typeArg =
              currentTarget.typeArgumentTypes?.firstOrNull ??
              currentTarget.typeArguments?.arguments.firstOrNull?.type;
          if (typeArg != null) {
            dependencies.add(
              WireDependencyInfo(
                type: typeArg,
                tag: .untagged,
                sourceNode: currentTarget.typeArguments ?? currentTarget,
              ),
            );
          }
          currentTarget = currentTarget.target;
        } else if (targetMethodName == 'takesTagged') {
          final typeArg =
              currentTarget.typeArgumentTypes?.firstOrNull ??
              currentTarget.typeArguments?.arguments.firstOrNull?.type;
          final tagExpr = extractPositionalArgument(currentTarget.argumentList);
          if (typeArg != null) {
            dependencies.add(
              WireDependencyInfo(
                type: typeArg,
                tag: extractTag(tagExpr),
                sourceNode: currentTarget.typeArguments ?? currentTarget,
                tagNode: tagExpr,
              ),
            );
          }
          currentTarget = currentTarget.target;
        } else {
          break;
        }
      }

      // Resolve WireKind strictly from staticType or root target element.
      final staticType = expr.staticType;
      final kind =
          (staticType is InterfaceType
              ? _wireKindFromElement(staticType.element)
              : null) ??
          _wireKindFromElement(_resolveExpressionElement(currentTarget));

      if (kind != null) {
        final outputType = extractOutputType(expr, expr.typeArguments);
        if (outputType == null) return null;

        return WireDeclarationInfo(
          node: expr,
          outputType: outputType,
          tag: extractTag(extractNamedArgument(expr.argumentList, 'tag')),
          dependencies: dependencies.reversed.toList(),
          kind: kind,
          factoryExpression: extractPositionalArgument(expr.argumentList),
        );
      }
    }
  }

  return null;
}

bool _isCircuitActionElement(InterfaceElement element) =>
    element.name == 'CircuitAction' && _isFromCircuitryPackage(element);

/// Checks whether [type] implements or is `CircuitAction` from `package:circuitry`.
bool isCircuitAction(DartType? type) {
  if (type is! InterfaceType) return false;
  if (_isCircuitActionElement(type.element)) return true;
  for (final supertype in type.allSupertypes) {
    if (_isCircuitActionElement(supertype.element)) return true;
  }
  return false;
}

/// Checks whether [type] is a `Future` or `FutureOr`.
bool isFutureType(DartType? type) =>
    type is InterfaceType &&
    (type.isDartAsyncFuture || type.isDartAsyncFutureOr);

/// Returns a display description of the asynchronous return type of a
/// synchronous `Wire` factory, or `null` if the factory is synchronous.
///
/// Excludes `async*` generators, which return `Stream<T>` rather than a `Future`.
String? describeAsyncFactoryReturn(
  Expression? factoryExpr,
  DartType? outputType,
) {
  if (outputType != null && isFutureType(outputType)) {
    return outputType.getDisplayString();
  }
  if (factoryExpr == null) return null;

  final isAsyncBody =
      factoryExpr is FunctionExpression &&
      factoryExpr.body.isAsynchronous &&
      !factoryExpr.body.isGenerator;

  final staticType = factoryExpr.staticType;
  if (staticType is FunctionType && isFutureType(staticType.returnType)) {
    return staticType.returnType.getDisplayString();
  }

  if (isAsyncBody) {
    return 'Future';
  }

  return null;
}

/// Extracts the literal wires [ListLiteral] passed to `Circuit.build` or
/// `CircuitProvider` from `package:circuitry` / `package:circuitry_flutter`.
ListLiteral? extractCircuitWiresList(AstNode node) {
  if (node is MethodInvocation && node.methodName.name == 'build') {
    final targetElement = _resolveExpressionElement(node.target);
    if (targetElement?.name == 'Circuit' &&
        _isFromCircuitryPackage(targetElement)) {
      final namedWires = extractNamedArgument(node.argumentList, 'wires');
      if (namedWires is ListLiteral) return namedWires;

      final positionalWires = extractPositionalArgument(node.argumentList);
      if (positionalWires is ListLiteral) return positionalWires;
    }
  } else if (node is InstanceCreationExpression) {
    final targetElement = node.constructorName.type.type?.element;
    if (targetElement?.name == 'CircuitProvider' &&
        _isFromCircuitryPackage(targetElement)) {
      final namedWires = extractNamedArgument(node.argumentList, 'wires');
      if (namedWires is ListLiteral) return namedWires;
    }
  }
  return null;
}
