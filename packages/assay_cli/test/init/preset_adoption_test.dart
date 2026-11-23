import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

const _recommended = 'package:assay_lints/recommended.yaml';

/// The new text of [text] once it adopts [preset]; fails when the text was
/// not changed.
String _adopted(String? text, [Preset preset = Preset.recommended]) {
  final adoption = adoptPreset(text, preset);
  expect(adoption, isA<PresetAdopted>(), reason: _reasonOf(adoption));
  return (adoption as PresetAdopted).text;
}

/// Why [text] was refused; fails when it was not.
String _refused(String text, [Preset preset = Preset.recommended]) {
  final adoption = adoptPreset(text, preset);
  expect(adoption, isA<PresetAdoptionRefused>());
  return (adoption as PresetAdoptionRefused).reason;
}

String? _reasonOf(PresetAdoption adoption) =>
    adoption is PresetAdoptionRefused ? adoption.reason : null;

void main() {
  group('adopting a preset in a project with no options file', () {
    test('gives a file of the one line that includes the preset', () {
      expect(_adopted(null), 'include: $_recommended\n');
      expect(
        _adopted(null, Preset.core),
        'include: package:assay_lints/core.yaml\n',
      );
      expect(
        _adopted(null, Preset.strict),
        'include: package:assay_lints/strict.yaml\n',
      );
    });
  });

  group('adopting a preset in an options file that includes nothing', () {
    test('writes the line into an empty file', () {
      expect(_adopted(''), 'include: $_recommended\n');
    });

    test('writes the line below the comments of a file that holds nothing '
        'else, and ends a last line that was not ended', () {
      expect(
        _adopted('# The options of this project.\n'),
        '# The options of this project.\n'
        'include: $_recommended\n',
      );
      expect(
        _adopted('# The options of this project.'),
        '# The options of this project.\n'
        'include: $_recommended\n',
      );
    });

    test('writes the line before the first key, below the comments that '
        'head the file, and keeps every comment, every key and their '
        'order', () {
      expect(
        _adopted('''
# The options of this project.

analyzer:
  exclude:
    - lib/generated/**   # written by a tool

# What the team agreed on.
linter:
  rules:
    - prefer_single_quotes
assay:
  rules:
    avoid_dynamic: false
'''),
        '''
# The options of this project.

include: $_recommended

analyzer:
  exclude:
    - lib/generated/**   # written by a tool

# What the team agreed on.
linter:
  rules:
    - prefer_single_quotes
assay:
  rules:
    avoid_dynamic: false
''',
      );
    });

    test('keeps the line breaks of a file that is written with carriage '
        'returns', () {
      expect(
        _adopted('analyzer:\r\n  exclude: [build/**]\r\n'),
        'include: $_recommended\r\n'
        '\r\n'
        'analyzer:\r\n  exclude: [build/**]\r\n',
      );
    });
  });

  group('adopting a preset in an options file whose include is one '
      'address', () {
    test('changes nothing when it is the address of the preset', () {
      expect(
        adoptPreset('include: $_recommended\n', Preset.recommended),
        isA<PresetAlreadyAdopted>(),
      );
      expect(
        adoptPreset('include: "$_recommended"  # ours\n', Preset.recommended),
        isA<PresetAlreadyAdopted>(),
      );
    });

    test('puts the address in the place of another preset of assay, and '
        'says which one it replaced', () {
      final adoption = adoptPreset('''
# Adopted in March.
include: package:assay_lints/core.yaml # the first rung

assay:
  exclude: [lib/legacy/**]
''', Preset.strict);

      expect(adoption, isA<PresetAdopted>());
      adoption as PresetAdopted;
      expect(adoption.replaced, Preset.core);
      expect(adoption.text, '''
# Adopted in March.
include: package:assay_lints/strict.yaml # the first rung

assay:
  exclude: [lib/legacy/**]
''');
    });

    test('says of a file that included no preset of assay that none was '
        'replaced', () {
      final adoption = adoptPreset('analyzer:\n  exclude: []\n', Preset.core);

      expect((adoption as PresetAdopted).replaced, isNull);
    });

    test('makes a list of the file that is included already and the '
        'preset, the preset last, and keeps a comment on the line', () {
      expect(
        _adopted('''
include: package:team_options/options.yaml  # shared by every app

linter:
  rules:
    prefer_single_quotes: true
'''),
        '''
include:
  - package:team_options/options.yaml  # shared by every app
  - $_recommended

linter:
  rules:
    prefer_single_quotes: true
''',
      );
    });

    test('makes the list of a quoted address, of a path, and of a last '
        'line that is not ended', () {
      expect(
        _adopted("include: '../shared/options.yaml'"),
        'include:\n'
        "  - '../shared/options.yaml'\n"
        '  - $_recommended',
      );
    });
  });

  group('adopting a preset in an options file whose include is a list', () {
    test('changes nothing when the list names the preset', () {
      expect(
        adoptPreset('''
include:
  - package:team_options/options.yaml
  - $_recommended
''', Preset.recommended),
        isA<PresetAlreadyAdopted>(),
      );
    });

    test('adds the address as the last entry of a list written in lines, '
        'with the indentation the entries have, and removes none', () {
      expect(
        _adopted('''
include:
    - package:team_options/options.yaml
    - ../shared/options.yaml # ours
analyzer:
  exclude: []
'''),
        '''
include:
    - package:team_options/options.yaml
    - ../shared/options.yaml # ours
    - $_recommended
analyzer:
  exclude: []
''',
      );
      expect(
        _adopted('include:\n- a.yaml\n- b.yaml'),
        'include:\n- a.yaml\n- b.yaml\n- $_recommended',
      );
    });

    test('adds the address as the last entry of a list written in '
        'brackets', () {
      expect(
        _adopted('include: [package:team_options/options.yaml, b.yaml]\n'),
        'include: [package:team_options/options.yaml, b.yaml, '
        '$_recommended]\n',
      );
      expect(_adopted('include: []\n'), 'include: [$_recommended]\n');
    });

    test('puts the address in the place of another preset of assay in the '
        'list, where that one stands', () {
      final adoption = adoptPreset('''
include:
  - package:assay_lints/strict.yaml
  - package:team_options/options.yaml
''', Preset.core);

      expect((adoption as PresetAdopted).replaced, Preset.strict);
      expect(adoption.text, '''
include:
  - package:assay_lints/core.yaml
  - package:team_options/options.yaml
''');
    });

    test('refuses a list that names more than one preset of assay', () {
      expect(
        _refused('''
include:
  - package:assay_lints/core.yaml
  - package:assay_lints/strict.yaml
'''),
        'its `include:` names more than one preset of assay (`core`, '
        '`strict`). Leave the one the project adopts',
      );
    });
  });

  group('adopting a preset refuses, and gives no text,', () {
    test('a file with a plugins.assay entry of its own, and explains that '
        'the entry would replace the rule list of the preset', () {
      const entry = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
''';

      for (final text in [entry, 'include: $_recommended\n$entry']) {
        expect(
          _refused(text),
          'it has a `plugins.assay` entry of its own, which would replace '
          "the preset's entry whole and with it the list of the rules that "
          'are on. Remove the entry; a rule is switched off or tuned under '
          'the `assay:` key',
        );
      }
    });

    test('does not take the entry of another plugin for one of assay', () {
      expect(
        _adopted('plugins:\n  other_plugin: ^1.0.0\n'),
        'include: $_recommended\n\nplugins:\n  other_plugin: ^1.0.0\n',
      );
    });

    test('a file that cannot be read as YAML, and names the line', () {
      expect(
        _refused('analyzer:\n  exclude: [lib/**\nlinter: {\n'),
        allOf(startsWith('it cannot be read as YAML ('), contains('line ')),
      );
    });

    test('a file whose content is not a block of top-level keys', () {
      const reason =
          'it is not written as a block of top-level keys, the one form a '
          'line can be added to without rewriting the file';

      expect(_refused('- a\n- b\n'), reason);
      expect(_refused('{analyzer: {exclude: []}}\n'), reason);
      expect(_refused('just a text\n'), reason);
    });

    test('an include that is neither one address nor a list of '
        'addresses', () {
      const reason =
          'its `include:` is neither one address nor a list of addresses';

      expect(_refused('include:\n  file: a.yaml\n'), reason);
      expect(_refused('include: 3\n'), reason);
      expect(_refused('include:\nanalyzer:\n  exclude: []\n'), reason);
      expect(_refused('include: [a.yaml, 3]\n'), reason);
    });

    test('an include written in a form that cannot be edited in place', () {
      const reason =
          'its `include:` is written in a form that cannot be changed '
          'without the risk of losing content';

      expect(_refused('include: >\n  a.yaml\n'), reason);
      expect(_refused('include:\n  - >-\n    a.yaml\n'), reason);
    });

    test('an include that is an alias of an address written elsewhere in '
        'the file, before the key or after an anchor of its own', () {
      const reason =
          'its `include:` is written in a form that cannot be changed '
          'without the risk of losing content';

      expect(_refused('base: &x other.yaml\ninclude: *x\n'), reason);
      expect(_refused('base: &x [a.yaml]\ninclude: *x\n'), reason);
      expect(
        _refused('base: &x package:assay_lints/core.yaml\ninclude: *x\n'),
        reason,
      );
    });
  });
}
