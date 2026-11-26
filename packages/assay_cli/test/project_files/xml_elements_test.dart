/// The reader of XML of the project-file checks: elements, attributes and
/// where each stands, what it skips, what it decodes, the namespaces it
/// resolves, and the errors it gives of a text that is no well-formed XML.
library;

import 'package:analyzer/source/line_info.dart';
import 'package:assay_cli/src/project_files/xml_elements.dart';
import 'package:assay_cli/src/project_files/xml_reader.dart';
import 'package:test/test.dart';

void main() {
  group('readXml', () {
    test('reads the elements, their attributes and their places, and '
        'resolves the prefix of a name against the namespaces declared '
        'around it', () {
      const text =
          '<manifest xmlns:android="$androidNamespace">\n'
          '  <application android:debuggable="true">\n'
          '    <service android:name=".Sync"/>\n'
          '  </application>\n'
          '</manifest>\n';

      final root = readXml(text);

      expect(root.name, 'manifest');
      expect(root.namespace, isNull);
      final application = root.childrenNamed('application').single;
      final debuggable = application.attribute(
        'debuggable',
        namespace: androidNamespace,
      );
      expect(debuggable?.name, 'android:debuggable');
      expect(debuggable?.value, 'true');
      expect(debuggable?.isTrue, isTrue);
      expect(
        text.substring(debuggable?.start ?? 0, debuggable?.end ?? 0),
        'android:debuggable="true"',
      );
      expect(application.attribute('debuggable'), isNull);
      final service = application.children.single;
      expect(
        text.substring(service.start, service.end),
        '<service '
        'android:name=".Sync"/>',
      );
      expect(
        text.substring(application.start, application.end),
        startsWith('<application'),
      );
      expect(
        text.substring(application.start, application.end),
        endsWith('</application>'),
      );
      expect(root.end, text.length - 1);
    });

    test('replaces the references to entities and characters in values and '
        'in text, and reads a value in single quotes', () {
      final root = readXml(
        '<a title=\'say "&lt;hi&gt;" &amp; &apos;go&apos;\' '
        'code="&#65;&#x42;&quot;">x &amp;&#x20;y</a>',
      );

      expect(root.attribute('title')?.value, 'say "<hi>" & \'go\'');
      expect(root.attribute('code')?.value, 'AB"');
      expect(root.text, 'x & y');
    });

    test('skips the declaration, a DOCTYPE with an internal subset, '
        'processing instructions and comments, a comment that holds > and '
        'an element among them, and reads a CDATA section as text', () {
      final root = readXml(
        '﻿<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" '
        '"http://www.apple.com/DTDs/PropertyList-1.0.dtd" '
        '[<!ENTITY note "a > b">]>\n'
        '<!-- a comment with > and <b>an element</b> -->\n'
        '<plist version="1.0"><?render now?>'
        '<string>one<!-- -> --> <![CDATA[<two> & three]]></string>'
        '</plist>\n'
        '<!-- after -->\n',
      );

      expect(root.name, 'plist');
      expect(root.children.single.text, 'one <two> & three');
    });

    test('reads the lines of a file that ends them with CRLF, at the '
        'columns the line information gives, and reads each ending of a '
        'text as a line feed and of a value as a space', () {
      const text =
          '<manifest\r\n'
          '    xmlns:android="$androidNamespace">\r\n'
          '  <application\r\n'
          '      android:allowBackup="true"\r\n'
          '      android:label="a\r\nb">line\r\nnext</application>\r\n'
          '</manifest>\r\n';

      final application = readXml(text).children.single;
      final backup = application.attribute(
        'allowBackup',
        namespace: androidNamespace,
      );
      final lines = LineInfo.fromContent(text);
      final start = lines.getLocation(backup?.start ?? 0);
      final end = lines.getLocation(backup?.end ?? 0);

      expect((start.lineNumber, start.columnNumber), (4, 7));
      expect((end.lineNumber, end.columnNumber), (4, 33));
      expect(
        application.attribute('label', namespace: androidNamespace)?.value,
        'a b',
      );
      expect(application.text, 'line\nnext');
    });

    test('puts an element without a prefix in the default namespace where '
        'one is declared, and an attribute without a prefix in none', () {
      final root = readXml(
        '<svg xmlns="http://www.w3.org/2000/svg" width="1">'
        '<g xmlns=""/><xml:space/></svg>',
      );

      expect(root.namespace, 'http://www.w3.org/2000/svg');
      expect(root.attribute('width')?.namespace, isNull);
      expect(root.children.first.namespace, isNull);
      expect(
        root.children.last.namespace,
        'http://www.w3.org/XML/1998/namespace',
      );
    });

    test('reads a boolean attribute in any case and with white space '
        'around it as true, and a reference to a resource as no true', () {
      final root = readXml(
        '<a one=" TRUE " two="True" three="@bool/debug" four="false"/>',
      );

      expect(
        [for (final attribute in root.attributes) attribute.isTrue],
        [true, true, false, false],
      );
    });

    group('ends with an error at its place for', () {
      for (final (what, text, message, offset) in [
        (
          'an element closed by the end tag of another',
          '<a>\n  <b>\n</a>',
          '</a> where </b> is expected',
          10,
        ),
        ('the end of the text', '<a><b></b>', '<a> is not closed', 0),
        ('an end tag of no element', '<a/></b>', '</b> closes no element', 4),
        ('a second root element', '<a/><a/>', 'A second root element', 4),
        ('text before the root', ' x<a/>', 'Text before the root', 1),
        ('text after the root', '<a/>\ny', 'Text after the root', 5),
        ('no element at all', '<!-- only -->', 'There is no element', 13),
        ('an unknown entity', '<a>&nbsp;</a>', 'Unknown entity &nbsp;', 3),
        ('an & that starts no reference', '<a b="&"/>', 'A lone &', 6),
        ('a < in a value', '<a b="<"/>', 'A < in the value of b', 6),
        ('a value without quotes', '<a b=c/>', 'A quote is expected', 5),
        ('a value that is not closed', '<a b="c/>', 'b is not closed', 5),
        (
          'an attribute written twice',
          '<a b="1" b="2"/>',
          'b is written twice',
          9,
        ),
        ('attributes not apart', '<a b="1"c="2"/>', 'White space', 8),
        ('a prefix that is bound to nothing', '<a x:b="1"/>', 'x', 3),
        ('a comment that is not closed', '<a><!-- x', 'comment', 3),
        ('a DOCTYPE inside the root', '<a><!DOCTYPE a></a>', 'DOCTYPE', 3),
        ('CDATA outside the root', '<![CDATA[x]]><a/>', 'CDATA', 0),
      ]) {
        test(what, () {
          expect(
            () => readXml(text),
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
