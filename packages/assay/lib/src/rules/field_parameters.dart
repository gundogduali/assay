/// Which field a parameter of a constructor stores its value in.
library;

import 'package:analyzer/dart/element/element.dart';

/// How many super parameters a chain is followed through at most: more
/// than any program writes, so that a cycle in code that does not compile
/// ends.
const _longestChain = 64;

/// The field that [parameter], a parameter of a constructor, stores its
/// value in: the field of a field formal parameter, or the field that a
/// chain of super parameters from it ends at. `null` for any other
/// parameter.
FieldElement? fieldStoredBy(FormalParameterElement parameter) {
  FormalParameterElement? current = parameter.baseElement;
  for (var steps = 0; steps < _longestChain && current != null; steps++) {
    switch (current) {
      case FieldFormalParameterElement(:final field):
        return field?.baseElement;
      case SuperFormalParameterElement(:final superConstructorParameter):
        current = superConstructorParameter?.baseElement;
      default:
        return null;
    }
  }
  return null;
}
