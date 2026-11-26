import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group('a security class', () {
    test('holds the weaknesses, the mobile risk and the severity it is '
        'given', () {
      const security = SecurityClass([798, 321], MobileRisk.m1, 7.8);

      expect(security.weaknesses, [798, 321]);
      expect(security.risk, MobileRisk.m1);
      expect(security.severity, 7.8);
    });

    test('is tagged as security, with each weakness as a weakness of the '
        'common list, of three digits at least, and the risk of the mobile '
        'list of 2024', () {
      expect(const SecurityClass([295], MobileRisk.m5, 8.1).tags, [
        'security',
        'external/cwe/cwe-295',
        'external/owasp-mobile-2024/m5',
      ]);
      expect(const SecurityClass([79, 1204], MobileRisk.m10, 7).tags, [
        'security',
        'external/cwe/cwe-079',
        'external/cwe/cwe-1204',
        'external/owasp-mobile-2024/m10',
      ]);
    });

    test('equals a class of the same weaknesses in the same order, risk and '
        'severity, and no other', () {
      const security = SecurityClass([327, 1204], MobileRisk.m10, 7);
      final same = SecurityClass(List.of(const [327, 1204]), MobileRisk.m10, 7);

      expect(identical(security, same), isFalse);
      expect(security, same);
      expect(security.hashCode, same.hashCode);
      expect(
        security,
        isNot(const SecurityClass([1204, 327], MobileRisk.m10, 7)),
      );
      expect(security, isNot(const SecurityClass([327], MobileRisk.m10, 7)));
      expect(
        security,
        isNot(const SecurityClass([327, 1204], MobileRisk.m9, 7)),
      );
      expect(
        security,
        isNot(const SecurityClass([327, 1204], MobileRisk.m10, 7.1)),
      );
    });

    test('takes a severity from 0.1 to 10.0, in tenths', () {
      expect(const SecurityClass([20], MobileRisk.m4, 0.1).severity, 0.1);
      expect(const SecurityClass([20], MobileRisk.m4, 10).severity, 10);
      expect(const SecurityClass([20], MobileRisk.m4, 6.1).severity, 6.1);
    });

    test('is refused where assertions are on with a severity of 0, above '
        '10.0 or between two tenths, and with no weakness', () {
      for (final severity in [0.0, 0.05, 10.05, 10.5, -1.0, 8.15]) {
        expect(
          () => SecurityClass(const [295], MobileRisk.m5, severity),
          throwsA(isA<AssertionError>()),
          reason: '$severity',
        );
      }
      expect(
        () => SecurityClass(const [], MobileRisk.m5, 8.1),
        throwsA(isA<AssertionError>()),
      );
    });

    test('says what it is', () {
      expect(
        '${const SecurityClass([798, 321], MobileRisk.m1, 7.8)}',
        'CWE-798, CWE-321, M1 (improper credential usage), severity 7.8',
      );
    });
  });

  group('the risks of the mobile list of 2024', () {
    test('are the ten of the list, in its order, by their titles', () {
      expect(MobileRisk.values.map((risk) => (risk.number, risk.title)), [
        (1, 'improper credential usage'),
        (2, 'inadequate supply-chain security'),
        (3, 'insecure authentication/authorization'),
        (4, 'insufficient input/output validation'),
        (5, 'insecure communication'),
        (6, 'inadequate privacy controls'),
        (7, 'insufficient binary protections'),
        (8, 'security misconfiguration'),
        (9, 'insecure data storage'),
        (10, 'insufficient cryptography'),
      ]);
    });
  });
}
