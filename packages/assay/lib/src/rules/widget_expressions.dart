/// What the rules of Flutter scope ask about a widget expression: which
/// constructor calls create a widget, and which functions written inside one
/// belong to it.
///
/// A widget expression is a widget constructor call with everything that is
/// written in its arguments. It goes on through whatever stands there: a
/// collection literal with its elements, a conditional expression, a call of
/// any kind, and a function that returns a widget or a collection of
/// widgets, such as a builder callback. It ends at a function that returns
/// anything else, such as the callback of an event: a widget that is created
/// in there is no part of the widget around the callback, and starts a
/// widget expression of its own.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// The name of the class of the Flutter framework that every widget extends.
const _widgetClass = 'Widget';

/// The class of the widget that [node] creates, or `null` when [node] is no
/// widget constructor call: what it creates is no widget of the Flutter
/// framework.
InterfaceElement? widgetClassCreatedBy(InstanceCreationExpression node) {
  final type = node.staticType;
  return type is InterfaceType && _isWidget(type) ? type.element : null;
}

/// Whether [node], a function written inside a widget expression, belongs to
/// it: it returns a widget or a collection of widgets, as a builder callback
/// does. A function that returns anything else ends the widget expression.
bool continuesWidgetExpression(FunctionExpression node) {
  final returned = node.declaredFragment?.element.returnType;
  if (returned is! InterfaceType) return false;
  return _isWidget(returned) ||
      [
        returned,
        ...returned.allSupertypes,
      ].any((type) => type.isDartCoreIterable && _holdsWidgets(type));
}

bool _holdsWidgets(InterfaceType iterable) {
  final element = iterable.typeArguments.firstOrNull;
  return element is InterfaceType && _isWidget(element);
}

bool _isWidget(InterfaceType type) =>
    isOrExtendsFlutterClass(type.element, _widgetClass);
