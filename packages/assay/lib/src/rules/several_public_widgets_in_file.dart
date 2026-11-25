import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports each public widget class of a file after the first:
/// `class ProfileHeader extends StatelessWidget` declared in
/// `profile_page.dart` below `class ProfilePage`.
///
/// A file named for one widget is where a reader looks for it, and a
/// widget that other files use is easier to find, to review and to move
/// in a file of its own. The first public widget of a file is the one the
/// file is for, and is never reported.
///
/// Counted are the classes of the file, not abstract, with a public name,
/// that are Flutter widgets: a subtype of its `Widget`. Not counted: a
/// private widget, which helps the public one build and is used only in
/// its library; a `State`, which belongs to its widget and is no widget;
/// an abstract widget, a base for others; and every class that is no
/// widget, such as a model or a controller beside one.
///
/// A violation covers the name of the class. There is no fix: moving a
/// class to a file of its own also changes the imports of every file that
/// uses it.
final class SeveralPublicWidgetsInFile extends Rule {
  /// Creates the rule.
  const SeveralPublicWidgetsInFile();

  @override
  String get name => 'several_public_widgets_in_file';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This file declares a public widget already, so this one is hard to '
      'find under the name of the file.';

  @override
  String get howToFix =>
      'Move the widget to a file named after it, or make it private if '
      'only this library uses it.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final widgets = [
      for (final declaration in unit.unit.declarations)
        if (declaration is ClassDeclaration && _isPublicWidget(declaration))
          declaration,
    ];
    return [
      for (final widget in widgets.skip(1))
        violationAt(unit, widget.namePart.typeName),
    ];
  }
}

/// Whether [declaration] declares a public class, not abstract, that is a
/// Flutter widget.
bool _isPublicWidget(ClassDeclaration declaration) {
  final element = declaration.declaredFragment?.element;
  return element != null &&
      !element.isPrivate &&
      !element.isAbstract &&
      isFlutterWidget(element.thisType);
}
