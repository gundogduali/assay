import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/element_keys.dart';
import 'package:assay_cli/src/cross_file/localization_facts.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';

/// The text of the first comment of a file that the generator of
/// easy_localization wrote, in part.
const _translationKeysMark =
    'code generated via package:easy_localization/generate.dart';

/// Whether the generator of easy_localization wrote [unit], as its first
/// comment says: `// DO NOT EDIT. This is code generated via
/// package:easy_localization/generate.dart`.
bool isTranslationKeysOutput(CompilationUnit unit) {
  final first = unit.beginToken.precedingComments;
  return first != null && first.lexeme.contains(_translationKeysMark);
}

/// Whether [type] is a localization class that Flutter's localization
/// generator wrote, as it writes every such class: an abstract class with
/// an instance field `localeName` of the type `String`, a static field
/// `delegate` whose type is `LocalizationsDelegate` of the class itself, a
/// static field `supportedLocales` and a static method `of`.
///
/// The class is known by what it declares and not by its name, which the
/// generator's `output-class` option chooses.
bool isGeneratedLocalizationClass(InterfaceElement type) {
  if (type is! ClassElement || !type.isAbstract) return false;
  final localeName = type.getField('localeName');
  return localeName != null &&
      !localeName.isStatic &&
      localeName.type.isDartCoreString &&
      _isDelegateOf(type.getField('delegate'), type) &&
      (type.getField('supportedLocales')?.isStatic ?? false) &&
      (type.getMethod('of')?.isStatic ?? false);
}

/// Whether [field] is a static field whose type is `LocalizationsDelegate`
/// of [type].
bool _isDelegateOf(FieldElement? field, ClassElement type) {
  final delegate = field?.type;
  return (field?.isStatic ?? false) &&
      delegate is InterfaceType &&
      delegate.element.name == 'LocalizationsDelegate' &&
      delegate.typeArguments.length == 1 &&
      delegate.typeArguments.single.element?.name == type.name;
}

/// What the one walk over a file notes for `unused_l10n` (see
/// [LocalizationFacts]), as the walk that collects the file's code facts
/// hands it each type the file declares and each node.
final class LocalizationNotes {
  /// Creates the notes of a file, whose lines [_lineInfo] knows;
  /// [isTranslationKeysOutput] says that the generator of
  /// easy_localization wrote it.
  LocalizationNotes(this._lineInfo, {required bool isTranslationKeysOutput})
    : _isTranslationKeysOutput = isTranslationKeysOutput;

  final LineInfo _lineInfo;
  final bool _isTranslationKeysOutput;
  final _classes = <LocalizationClassFact>[];
  final _subtypes = <String, String>{};
  final _strings = <String>{};
  final _patterns = <List<String>>[];
  final _setups = <TranslationSetupFact>[];
  final _keyConstants = <String, String>{};

  /// What the notes hold.
  LocalizationFacts get facts => LocalizationFacts(
    classes: List.unmodifiable(_classes),
    subtypes: _subtypes,
    strings: _strings,
    patterns: List.unmodifiable(_patterns),
    setups: List.unmodifiable(_setups),
    keyConstants: _keyConstants,
    isTranslationKeysOutput: _isTranslationKeysOutput,
  );

  /// Notes [type], a type the file declares known by [key]: as a
  /// localization class of Flutter's generator, and as a subtype of one.
  void declareType(InterfaceElement type, String key) {
    if (isGeneratedLocalizationClass(type)) {
      _classes.add(
        LocalizationClassFact(
          key: key,
          name: type.name ?? '',
          entries: _entriesOf(type),
        ),
      );
    }
    for (final supertype in type.allSupertypes) {
      final element = supertype.element;
      if (!isGeneratedLocalizationClass(element)) continue;
      if (keyOf(element)?.key case final base?) _subtypes[key] = base;
    }
  }

  /// Notes what [node] holds: a string, a setup of easy_localization, a
  /// constant of the keys class that its generator wrote.
  void note(AstNode node) {
    switch (node) {
      case SimpleStringLiteral(:final value) when _holdsKeys(node):
        _strings.add(value);
      case AdjacentStrings(:final stringValue?) when _holdsKeys(node):
        _strings.add(stringValue);
      case StringInterpolation() when _holdsKeys(node):
        if (_keyPatternOf(node) case final pattern?) _patterns.add(pattern);
      case BinaryExpression() when _holdsKeys(node):
        if (_sumPatternOf(node) case final pattern?) _patterns.add(pattern);
      case InstanceCreationExpression():
        if (_setupOf(node) case final setup?) _setups.add(setup);
      case VariableDeclaration() when _isTranslationKeysOutput:
        _noteKeyConstant(node);
      default:
        break;
    }
  }

  /// Whether a string at [node] may name a translation key: in a file that
  /// the generator of easy_localization did not write, outside a
  /// directive.
  bool _holdsKeys(AstNode node) =>
      !_isTranslationKeysOutput &&
      node.thisOrAncestorOfType<Directive>() == null;

  List<LocalizationEntryFact> _entriesOf(InterfaceElement type) {
    final entries = [
      for (final ExecutableElement member in [...type.getters, ...type.methods])
        if (!member.isStatic &&
            member.isAbstract &&
            member.returnType.isDartCoreString)
          ?_entryOf(member),
    ];
    return entries..sort((a, b) => compareRanges(a.range, b.range));
  }

  LocalizationEntryFact? _entryOf(ExecutableElement member) {
    final name = member.name;
    final offset = member.firstFragment.nameOffset;
    final key = keyOf(member)?.key;
    if (name == null || offset == null || key == null) return null;
    final start = _lineInfo.getLocation(offset);
    final end = _lineInfo.getLocation(offset + name.length);
    return LocalizationEntryFact(
      key: key,
      name: name,
      range: ViolationRange(
        startLine: start.lineNumber,
        startColumn: start.columnNumber,
        endLine: end.lineNumber,
        endColumn: end.columnNumber,
      ),
    );
  }

  void _noteKeyConstant(VariableDeclaration node) {
    final element = node.declaredFragment?.element;
    final value = node.initializer;
    if (element is! FieldElement || !element.isStatic || !element.isConst) {
      return;
    }
    if (value case StringLiteral(:final stringValue?)) {
      if (keyOf(element)?.key case final key?) _keyConstants[key] = stringValue;
    }
  }
}

/// The constant parts of [node], a string with interpolations, when it
/// reads like a translation key built of parts: it is handed to
/// easy_localization itself, or its constant text holds a letter or a
/// digit and a dot or an underscore stands next to one of its
/// interpolations, as in `'errors.$code'` and `'${screen}_title'`.
/// `null` for any other, such as `'$count items'`, which names no key.
List<String>? _keyPatternOf(StringInterpolation node) {
  final parts = <String>[''];
  for (final element in node.elements) {
    switch (element) {
      case InterpolationString(:final value):
        parts.last += value;
      case InterpolationExpression():
        parts.add('');
    }
  }
  return _keyPatternOfParts(parts, node);
}

/// The constant parts of [node], a sum of strings with `+`, when it reads
/// like a translation key built of parts, by the same rule as a string
/// with interpolations: each operand that is not a constant string stands
/// for a part that is not constant, as an interpolation does, so
/// `'errors.' + code` reads as `'errors.$code'`. `null` for a sum that is
/// part of a larger one, which is read as a whole, for one that is not of
/// strings, and for one that names no key.
List<String>? _sumPatternOf(BinaryExpression node) {
  if (!_isSumOfStrings(node) || _isSumOfStrings(node.parent)) return null;
  final parts = <String>[''];
  for (final operand in _operandsOf(node)) {
    if (constantStringOf(operand) case final text?) {
      parts.last += text;
    } else {
      parts.add('');
    }
  }
  return parts.length > 1 ? _keyPatternOfParts(parts, node) : null;
}

bool _isSumOfStrings(AstNode? node) =>
    node is BinaryExpression &&
    node.operator.type == TokenType.PLUS &&
    (node.staticType?.isDartCoreString ?? false);

/// The operands of the sum [node], in their order, with the sums among
/// them, written in parentheses or not, taken apart.
Iterable<Expression> _operandsOf(Expression node) {
  final inner = node is ParenthesizedExpression ? node.expression : node;
  return _isSumOfStrings(inner) && inner is BinaryExpression
      ? [..._operandsOf(inner.leftOperand), ..._operandsOf(inner.rightOperand)]
      : [node];
}

/// [parts], the constant parts of [node] between which stand parts that
/// are not constant, when they read like a translation key built of parts
/// (see [_keyPatternOf]); `null` when they do not.
List<String>? _keyPatternOfParts(List<String> parts, Expression node) {
  var joined = false;
  for (final (index, part) in parts.indexed) {
    joined =
        joined ||
        (index < parts.length - 1 && _endsWithJoint(part)) ||
        (index > 0 && _startsWithJoint(part));
  }
  if (!parts.any((part) => part.contains(_letterOrDigit))) return null;
  return joined || _isHandedToTranslation(node) ? parts : null;
}

final _letterOrDigit = RegExp('[A-Za-z0-9]');

bool _endsWithJoint(String part) => part.endsWith('.') || part.endsWith('_');

bool _startsWithJoint(String part) =>
    part.startsWith('.') || part.startsWith('_');

/// Whether [node] is handed to easy_localization itself: the receiver of
/// one of its methods, as of `tr()` and `plural()` on a string, or the
/// first argument of one of its functions, as of `tr()` and `context.tr()`.
/// Parentheses around [node] are no part of it.
bool _isHandedToTranslation(Expression node) {
  final handed = _outsideParenthesesOf(node);
  final element = switch (handed.parent) {
    MethodInvocation(:final target, :final methodName) when target == handed =>
      methodName.element,
    ArgumentList(:final arguments, parent: MethodInvocation(:final methodName))
        when arguments.firstOrNull == handed =>
      methodName.element,
    _ => null,
  };
  return _isOfEasyLocalization(element);
}

/// [node] with every pair of parentheses around it.
Expression _outsideParenthesesOf(Expression node) {
  var outer = node;
  for (
    var parent = outer.parent;
    parent is ParenthesizedExpression;
    parent = outer.parent
  ) {
    outer = parent;
  }
  return outer;
}

bool _isOfEasyLocalization(Element? element) =>
    element?.library?.uri.toString().startsWith('package:easy_localization/') ??
    false;

/// The directory of the translation files that [node] gives
/// easy_localization, relative to the root of the package, where it
/// creates a widget `EasyLocalization` whose `path` is a constant; `null`
/// for any other. The asset checks take the files in it as named.
String? easyLocalizationPathOf(InstanceCreationExpression node) =>
    _setupOf(node)?.path;

/// The setup of easy_localization that [node] creates, or `null` where it
/// creates no widget `EasyLocalization`.
TranslationSetupFact? _setupOf(InstanceCreationExpression node) {
  final type = node.constructorName.type.element;
  if (type?.name != 'EasyLocalization' || !_isOfEasyLocalization(type)) {
    return null;
  }
  final named = {
    for (final argument in node.argumentList.arguments)
      if (argument case NamedArgument(:final name, :final argumentExpression))
        name.lexeme: argumentExpression,
  };
  return TranslationSetupFact(
    path: switch (named['path']) {
      final path? => constantStringOf(path),
      null => null,
    },
    fallbackLocale: _localeNameOf(named['fallbackLocale']),
    startLocale: _localeNameOf(named['startLocale']),
  );
}

/// The value of [expression] where it is a constant string: a string
/// literal without interpolations, or a reference to a constant variable
/// whose value is a string. `null` for any other.
String? constantStringOf(Expression expression) {
  if (expression case StringLiteral(:final stringValue?)) return stringValue;
  final element = switch (expression) {
    Identifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  final variable = declarationOf(element);
  return variable is VariableElement && variable.isConst
      ? variable.computeConstantValue()?.toStringValue()
      : null;
}

/// The name of the translation file of the locale that [expression]
/// creates, such as `en` for `Locale('en')` and `en-US` for
/// `Locale('en', 'US')`, or `null` where it is not written so.
String? _localeNameOf(Expression? expression) {
  if (expression is! InstanceCreationExpression ||
      expression.constructorName.type.element?.name != 'Locale' ||
      expression.constructorName.name != null) {
    return null;
  }
  final codes = [
    for (final argument in expression.argumentList.arguments)
      if (argument is StringLiteral) argument.stringValue,
  ];
  if (codes.isEmpty ||
      codes.length != expression.argumentList.arguments.length ||
      codes.contains(null)) {
    return null;
  }
  return codes.join('-');
}
