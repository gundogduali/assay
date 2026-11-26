import 'package:meta/meta.dart';

/// A risk of the list of the ten most critical risks of mobile apps, in its
/// edition of 2024, which the standard lists of security name as `M1` to
/// `M10`.
enum MobileRisk {
  /// M1, improper credential usage: credentials written into the app or
  /// handled carelessly.
  m1('improper credential usage'),

  /// M2, inadequate supply-chain security.
  m2('inadequate supply-chain security'),

  /// M3, insecure authentication or authorization.
  m3('insecure authentication/authorization'),

  /// M4, insufficient validation of what comes in and what goes out.
  m4('insufficient input/output validation'),

  /// M5, insecure communication: traffic that others can read or change.
  m5('insecure communication'),

  /// M6, inadequate privacy controls.
  m6('inadequate privacy controls'),

  /// M7, insufficient protection of the shipped binary.
  m7('insufficient binary protections'),

  /// M8, security misconfiguration: settings of the app or its platform
  /// that open it to others.
  m8('security misconfiguration'),

  /// M9, insecure data storage: secrets kept where others can read them.
  m9('insecure data storage'),

  /// M10, insufficient cryptography: weak algorithms, modes or randomness.
  m10('insufficient cryptography');

  const MobileRisk(this.title);

  /// The title of the risk on the list, in lower case.
  final String title;

  /// The number of the risk on the list, from 1 to 10.
  int get number => index + 1;
}

/// The class of a security weakness that a rule or a check of assay
/// reports, in the terms of the standard lists of security: the weaknesses
/// of the common weakness list it is, by their numbers, the risk of the
/// mobile list of 2024 it belongs to, and how severe it is, from 0.1 to
/// 10.0.
///
/// It is fixed in the rule or the check that reports the weakness, as its
/// tier is. The SARIF reporter writes it into the descriptor of the rule,
/// as its [tags] and its severity, which code scanning reads to list the
/// findings of the rule as security alerts and to rank them; no other
/// report writes it.
@immutable
final class SecurityClass {
  /// Creates the class of the weaknesses [weaknesses] of the common
  /// weakness list, of the mobile risk [risk] and of the severity
  /// [severity].
  ///
  /// A class names one weakness at least and has a severity that is a
  /// tenth from 0.1 to 10.0. A rule creates its class as a constant, and a
  /// constant that is not such a class does not compile; one created
  /// otherwise fails its assertion where assertions are on.
  const SecurityClass(this.weaknesses, this.risk, this.severity)
    : assert(
        weaknesses != const <int>[],
        'A security class names one weakness at least.',
      ),
      assert(
        severity > leastSeverity - _tolerance &&
            severity < greatestSeverity + _tolerance &&
            (severity * _tenths % 1 < _tolerance ||
                severity * _tenths % 1 > 1 - _tolerance),
        'The severity of a security class is a tenth from 0.1 to 10.0.',
      );

  /// The least severity a class has.
  static const leastSeverity = 0.1;

  /// The greatest severity a class has.
  static const greatestSeverity = 10.0;

  /// The tenths in one: a severity is a whole number of tenths.
  static const _tenths = 10;

  /// How far the severity may be from a tenth: the error of a decimal
  /// fraction of one decimal written as a double.
  static const _tolerance = 1e-9;

  /// The fewest digits of the number of a weakness in its tag, which the
  /// tag pads with zeros: `cwe-079`.
  static const _weaknessDigits = 3;

  /// The numbers of the weaknesses on the common weakness list, the first
  /// the one the rule reports most directly. There is one at least.
  final List<int> weaknesses;

  /// The risk of the mobile list of 2024 the weaknesses belong to.
  final MobileRisk risk;

  /// How severe the weaknesses are, from 0.1 to 10.0 in tenths, on the
  /// scale the standard lists of security rank their findings on: 7.0 and
  /// above is high, 4.0 and above is medium.
  final double severity;

  /// The tags of the class, in the forms code scanning reads: `security`,
  /// then each weakness as `external/cwe/cwe-<number>` with three digits at
  /// least, then the risk as `external/owasp-mobile-2024/m<number>`.
  List<String> get tags => [
    'security',
    for (final weakness in weaknesses)
      'external/cwe/cwe-${'$weakness'.padLeft(_weaknessDigits, '0')}',
    'external/owasp-mobile-2024/${risk.name}',
  ];

  @override
  bool operator ==(Object other) =>
      other is SecurityClass &&
      _sameWeaknesses(other.weaknesses) &&
      other.risk == risk &&
      other.severity == severity;

  /// Whether [others] are the weaknesses of this class, in the same order.
  bool _sameWeaknesses(List<int> others) {
    if (others.length != weaknesses.length) return false;
    for (final (index, weakness) in weaknesses.indexed) {
      if (others[index] != weakness) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(Object.hashAll(weaknesses), risk, severity);

  @override
  String toString() => [
    for (final weakness in weaknesses) 'CWE-$weakness',
    'M${risk.number} (${risk.title})',
    'severity ${severity.toStringAsFixed(1)}',
  ].join(', ');
}
