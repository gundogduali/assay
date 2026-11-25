/// The names of pragmas that the tools of the SDK and of Flutter know, and
/// which of them a name that is none of them nearly is.
library;

/// The names of the pragmas that the compilers and tools of the SDK and
/// Flutter read, as their own libraries use them.
const knownPragmaNames = {
  'vm:entry-point',
  'vm:prefer-inline',
  'vm:never-inline',
  'vm:always-consider-inlining',
  'vm:external-name',
  'vm:recognized',
  'vm:exact-result-type',
  'vm:non-nullable-result-type',
  'vm:idempotent',
  'vm:cachable-idempotent',
  'vm:invisible',
  'vm:awaiter-link',
  'vm:shared',
  'vm:deeply-immutable',
  'vm:isolate-unsendable',
  'vm:keep-name',
  'vm:notify-debugger-on-exception',
  'vm:platform-const',
  'vm:platform-const-if',
  'vm:disable-unboxed-parameters',
  'vm:no-sanitize-thread',
  'vm:unsafe:no-interrupts',
  'vm:unsafe:no-bounds-checks',
  'vm:align-loops',
  'vm:ffi:native',
  'vm:ffi:native-assets',
  'vm:testing:print-flow-graph',
  'vm:testing:match-flow-graph',
  'dart2js:prefer-inline',
  'dart2js:never-inline',
  'dart2js:tryInline',
  'dart2js:noInline',
  'dart2js:noElision',
  'dart2js:noSideEffects',
  'dart2js:noThrows',
  'dart2js:assumeDynamic',
  'dart2js:allow-cse',
  'dart2js:stack-starts-at-throw',
  'dart2js:resource-identifier',
  'dart2js:as:trust',
  'dart2js:as:check',
  'dart2js:types:trust',
  'dart2js:types:check',
  'dart2js:downcast:trust',
  'dart2js:downcast:check',
  'dart2js:parameter:trust',
  'dart2js:parameter:check',
  'dart2js:index-bounds:trust',
  'dart2js:index-bounds:check',
  'dart2js:late:trust',
  'dart2js:late:check',
  'dart2js:load-priority:normal',
  'dart2js:load-priority:high',
  'dart2wasm:prefer-inline',
  'wasm:prefer-inline',
  'wasm:never-inline',
  'wasm:entry-point',
  'wasm:export',
  'wasm:import',
  'wasm:weak-export',
  'wasm:intrinsic',
  'wasm:class-id',
  'wasm:initialize-at-startup',
  'wasm:static-dispatch',
  'ddc:trust-inline',
  'dyn-module:callable',
  'dyn-module:extendable',
  'dyn-module:implicitly-callable',
  'dyn-module:can-be-overridden',
  'dyn-module:entry-point',
  'dyn-module:language-impl:callable',
  'dyn-module:language-impl:extendable',
  'dyn-module:language-impl:can-be-overridden',
  'flutter:keep-to-string',
  'flutter:keep-to-string-in-subtypes',
};

/// The length from which a name may be two letters off a known one.
const _longName = 12;

/// The known name that [name] nearly is, or `null` where [name] is one of
/// them or is not near any.
///
/// Near means: the same but for the case of its letters and a `_` for a
/// `-`; or the same but for one letter added, dropped or changed, two in
/// a name of twelve characters or more.
String? nearestPragmaName(String name) {
  if (knownPragmaNames.contains(name)) return null;
  final loose = _loosened(name);
  final allowed = name.length >= _longName ? 2 : 1;
  String? nearest;
  var nearestDistance = allowed + 1;
  for (final known in knownPragmaNames) {
    if (_loosened(known) == loose) return known;
    final distance = _editDistance(name, known, limit: allowed);
    if (distance < nearestDistance) {
      nearest = known;
      nearestDistance = distance;
    }
  }
  return nearest;
}

/// [name] in lower case, with each `_` written as `-`.
String _loosened(String name) => name.toLowerCase().replaceAll('_', '-');

/// How many letters must be added, dropped or changed to make [a] into
/// [b], or `limit + 1` where that is more than [limit].
int _editDistance(String a, String b, {required int limit}) {
  if ((a.length - b.length).abs() > limit) return limit + 1;
  var previous = List<int>.generate(b.length + 1, (index) => index);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    var rowLeast = i;
    for (var j = 1; j <= b.length; j++) {
      final change = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      final best = [
        previous[j] + 1,
        current[j - 1] + 1,
        previous[j - 1] + change,
      ].reduce((x, y) => x < y ? x : y);
      current[j] = best;
      if (best < rowLeast) rowLeast = best;
    }
    if (rowLeast > limit) return limit + 1;
    previous = current;
  }
  return previous[b.length];
}
