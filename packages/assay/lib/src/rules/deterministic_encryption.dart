import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/variable_values.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports encryption of package:encrypt that gives equal ciphertexts for
/// equal texts: the mode ECB, and an initialization vector that is the
/// same for every message.
///
/// It reports `AESMode.ecb` given as the `mode:` of `AES`, which encrypts
/// equal blocks to equal blocks; and a fixed initialization vector given as
/// the `iv:` of `Encrypter.encrypt` or `encryptBytes`:
/// `IV.allZerosOfLength(n)`, `IV(Uint8List(n))`, `IV.fromUtf8`,
/// `IV.fromBase64` or `IV.fromBase16` of a literal, or `IV` of
/// `Uint8List.fromList` of a list of literal numbers.
/// Such a vector is reported where it is given, or at the initializer of
/// the final local, the final or constant field or the variable at the top
/// level of the same file that holds it, once for each declaration.
/// `IV.fromLength(n)` makes a random vector, as `IV.fromSecureRandom(n)`
/// does, and is reported only where one is kept for the whole run of the
/// program, so that every message takes it: at the initializer of a final
/// variable at the top level or a final static field of the same file.
///
/// Silent for `IV.fromSecureRandom(n)`, and for `IV.fromLength(n)` made
/// where it is given or kept by a local or a field of an instance; for a
/// vector read from data, such as a parameter or a part of the ciphertext;
/// for the vector of an encrypter that the file shows to be of ECB, which
/// is reported at its mode, or of `Fernet`, which makes its own; for
/// decryption, whose encryption is elsewhere; in debug-only code; and on
/// the test side.
///
/// A violation covers the mode or the vector.
final class DeterministicEncryption extends Rule {
  /// Creates the rule.
  const DeterministicEncryption();

  @override
  String get name => 'deterministic_encryption';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([327, 1204], MobileRisk.m10, 7);

  @override
  String get message =>
      'This IV is the same for every message: equal texts give equal '
      'ciphertexts, and in CTR or GCM the key stream repeats.';

  @override
  String get howToFix =>
      'Use GCM with a new IV from IV.fromSecureRandom for each message, sent '
      'beside the ciphertext.';

  /// The message of a violation at the mode ECB.
  static const ecbMessage =
      'ECB encrypts equal blocks to equal blocks, so the ciphertext shows '
      'the patterns of the text.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final modes = <Expression>[];
    final vectors = <Expression>{};
    unit.unit.accept(_Encryptions(unit.unit, modes, vectors));
    final places = [...modes, ...vectors]
      ..sort((a, b) => a.offset.compareTo(b.offset));
    return [
      for (final place in places)
        if (modes.contains(place))
          saying(
            violationAt(unit, place),
            message: ecbMessage,
            howToFix: howToFix,
          )
        else
          violationAt(unit, place),
    ];
  }
}

const _aes = KnownClass('encrypt', 'AES');
const _aesMode = KnownClass('encrypt', 'AESMode');
const _encrypter = KnownClass('encrypt', 'Encrypter');
const _fernet = KnownClass('encrypt', 'Fernet');
const _vector = KnownClass('encrypt', 'IV');
const _bytes = KnownClass('dart:typed_data', 'Uint8List');
const _new = {'new'};
const _fixedVectors = {'allZerosOfLength'};
const _randomVectors = {'fromLength'};
const _vectorsOfText = {'fromUtf8', 'fromBase64', 'fromBase16'};

/// Collects the modes ECB and the fixed initialization vectors.
final class _Encryptions extends RecursiveAstVisitor<void> {
  _Encryptions(this._unit, this._modes, this._vectors);

  final CompilationUnit _unit;
  final List<Expression> _modes;
  final Set<Expression> _vectors;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_aes.isMadeBy(node, _new)) {
      final mode = namedArgument(node.argumentList, 'mode');
      if (mode != null && _isEcb(mode) && !isInDebugOnlyCode(node)) {
        _modes.add(mode);
      }
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_encrypter.hasMember(node.methodName.element, const {
          'encrypt',
          'encryptBytes',
        }) &&
        !isInDebugOnlyCode(node) &&
        !_makesItsOwnVector(node.realTarget)) {
      final vector = namedArgument(node.argumentList, 'iv');
      final fixed = vector == null ? null : _fixedVectorOf(vector);
      if (fixed != null) _vectors.add(fixed);
    }
    super.visitMethodInvocation(node);
  }

  /// Where [vector] is a fixed initialization vector: itself, or the
  /// initializer of the variable it reads; `null` where it is not fixed.
  Expression? _fixedVectorOf(Expression vector) {
    final plain = vector.unParenthesized;
    if (plain is InstanceCreationExpression) {
      return _isFixed(plain) ? plain : null;
    }
    final value = initialValueOf(plain, _unit, finalOfFile: true);
    return value is InstanceCreationExpression &&
            (_isFixed(value) ||
                (_vector.isMadeBy(value, _randomVectors) &&
                    _isKeptForTheRun(value)))
        ? value
        : null;
  }

  /// Whether the encrypter [encrypter] is seen to be of ECB, whose vector
  /// is ignored, or of `Fernet`, which makes its own.
  bool _makesItsOwnVector(Expression? encrypter) {
    final creation = _creationOf(encrypter);
    if (creation == null || !_encrypter.isMadeBy(creation, _new)) {
      return false;
    }
    final algorithm = _creationOf(positionalArgument(creation.argumentList, 0));
    if (algorithm == null) return false;
    if (_fernet.isMadeBy(algorithm, _new)) return true;
    final mode = namedArgument(algorithm.argumentList, 'mode');
    return _aes.isMadeBy(algorithm, _new) && mode != null && _isEcb(mode);
  }

  /// The creation that [expression] is, or the initializer of the variable
  /// it reads where that is one.
  InstanceCreationExpression? _creationOf(Expression? expression) {
    if (expression == null) return null;
    final plain = expression.unParenthesized;
    if (plain is InstanceCreationExpression) return plain;
    final value = initialValueOf(plain, _unit, finalOfFile: true);
    return value is InstanceCreationExpression ? value : null;
  }
}

/// Whether [mode] is `AESMode.ecb`.
bool _isEcb(Expression mode) {
  final element = switch (mode.unParenthesized) {
    Identifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    DotShorthandPropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  return element is GetterElement &&
      element.name == 'ecb' &&
      _aesMode.isIt(element.enclosingElement);
}

/// Whether [value] initializes a variable at the top level or a static
/// field, which keeps one value for the whole run of the program.
bool _isKeptForTheRun(Expression value) =>
    switch (value.parent?.parent?.parent) {
      TopLevelVariableDeclaration() => true,
      FieldDeclaration(:final isStatic) => isStatic,
      _ => false,
    };

/// Whether [creation] makes an initialization vector that is the same each
/// time: of zeros, or of a literal text or literal bytes.
bool _isFixed(InstanceCreationExpression creation) {
  final first = positionalArgument(creation.argumentList, 0);
  if (_vector.isMadeBy(creation, _fixedVectors)) return true;
  if (_vector.isMadeBy(creation, _vectorsOfText)) {
    return first is SimpleStringLiteral ||
        (first is AdjacentStrings && first.stringValue != null);
  }
  if (!_vector.isMadeBy(creation, _new) ||
      first is! InstanceCreationExpression) {
    return false;
  }
  if (_bytes.isMadeBy(first, _new)) return true;
  final elements = positionalArgument(first.argumentList, 0);
  return _bytes.isMadeBy(first, const {'fromList'}) &&
      elements is ListLiteral &&
      elements.elements.every((element) => element is IntegerLiteral);
}
