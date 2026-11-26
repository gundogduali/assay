/// The reader of property lists in the XML format, as an `Info.plist` is
/// written: the values it reads, each at its element, and the errors it
/// gives of a document that is no property list.
library;

import 'package:assay_cli/src/project_files/property_list.dart';
import 'package:assay_cli/src/project_files/xml_elements.dart';
import 'package:assay_cli/src/project_files/xml_reader.dart';
import 'package:test/test.dart';

void main() {
  group('readPropertyList', () {
    test('reads a dictionary of booleans, texts, numbers, arrays and '
        'dictionaries, each entry at its key', () {
      const text =
          '<?xml version="1.0" encoding="UTF-8"?>\n'
          '<plist version="1.0">\n'
          '<dict>\n'
          '\t<key>CFBundleName</key>\n'
          '\t<string>shop</string>\n'
          '\t<key>LSRequiresIPhoneOS</key>\n'
          '\t<true/>\n'
          '\t<key>NSAppTransportSecurity</key>\n'
          '\t<dict>\n'
          '\t\t<key>NSAllowsArbitraryLoads</key>\n'
          '\t\t<false/>\n'
          '\t</dict>\n'
          '\t<key>UISupportedInterfaceOrientations</key>\n'
          '\t<array><string>UIInterfaceOrientationPortrait</string></array>\n'
          '\t<key>Version</key>\n'
          '\t<integer>3</integer>\n'
          '</dict>\n'
          '</plist>\n';

      final root = readPropertyList(readXml(text));

      final dictionary = root as PlistDictionary;
      expect(
        [for (final entry in dictionary.entries) entry.name],
        [
          'CFBundleName',
          'LSRequiresIPhoneOS',
          'NSAppTransportSecurity',
          'UISupportedInterfaceOrientations',
          'Version',
        ],
      );
      expect(dictionary.entryOf('CFBundleName')?.value, isA<PlistString>());
      expect(dictionary.isTrue('LSRequiresIPhoneOS'), isTrue);
      expect(dictionary.isTrue('CFBundleName'), isFalse);
      expect(dictionary.isTrue('Missing'), isFalse);
      final security = dictionary.dictionaryOf('NSAppTransportSecurity');
      expect(security?.holds('NSAllowsArbitraryLoads'), isTrue);
      expect(security?.isTrue('NSAllowsArbitraryLoads'), isFalse);
      expect(dictionary.dictionaryOf('CFBundleName'), isNull);
      final key = security?.entryOf('NSAllowsArbitraryLoads')?.key;
      expect(
        text.substring(key?.start ?? 0, key?.end ?? 0),
        '<key>NSAllowsArbitraryLoads</key>',
      );
      final orientations = dictionary
          .entryOf('UISupportedInterfaceOrientations')
          ?.value;
      expect(orientations, isA<PlistArray>());
      expect((orientations as PlistArray?)?.items.single, isA<PlistString>());
      expect(dictionary.entryOf('Version')?.value, isA<PlistScalar>());
    });

    test('takes the last value of a key written twice, as a dictionary '
        'built in order keeps it', () {
      final dictionary =
          readPropertyList(
                readXml(
                  '<plist><dict><key>A</key><true/><key>A</key><false/>'
                  '</dict></plist>',
                ),
              )
              as PlistDictionary;

      expect(dictionary.isTrue('A'), isFalse);
      expect(dictionary.entries, hasLength(2));
    });

    group('ends with an error at its place for', () {
      for (final (what, text, message, offset) in [
        (
          'a root element that is no plist',
          '<dict/>',
          'The root element is <dict>, not <plist>',
          0,
        ),
        ('a plist of no value', '<plist/>', 'holds one value', 0),
        (
          'a value without a key',
          '<plist><dict><true/></dict></plist>',
          'A <key> is expected in <dict>',
          13,
        ),
        (
          'a key without a value',
          '<plist><dict><key>A</key></dict></plist>',
          'The key A has no value',
          13,
        ),
        (
          'an element that is no value',
          '<plist><dict><key>A</key><bool/></dict></plist>',
          '<bool> is no value of a property list',
          25,
        ),
      ]) {
        test(what, () {
          expect(
            () => readPropertyList(readXml(text)),
            throwsA(
              isA<XmlFormatException>()
                  .having(
                    (error) => error.message,
                    'message',
                    contains(message),
                  )
                  .having((error) => error.offset, 'offset', offset),
            ),
          );
        });
      }
    });
  });
}
