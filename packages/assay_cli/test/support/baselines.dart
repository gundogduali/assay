/// Fingerprints and baseline entries built by hand, for the tests of the
/// baseline.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:crypto/crypto.dart';

/// The fingerprint of a violation of [rule] in [file], on a line whose
/// digest is [digest].
Fingerprint fingerprintOf({
  required String file,
  String rule = 'avoid_dynamic',
  String digest = 'd0',
  int ordinal = 0,
}) => Fingerprint(rule: rule, file: file, lineDigest: digest, ordinal: ordinal);

/// The entry of a baseline for a violation of [rule] in [file], on a line
/// whose digest is [digest], stamped with the growth record [addedIn].
BaselineEntry entryOf({
  required String file,
  String rule = 'avoid_dynamic',
  String digest = 'd0',
  int ordinal = 0,
  int? addedIn,
}) => BaselineEntry(
  fingerprint: fingerprintOf(
    file: file,
    rule: rule,
    digest: digest,
    ordinal: ordinal,
  ),
  addedIn: addedIn,
);

/// The published form of a fingerprint as the spec defines it, worked out
/// here and not by the code under test: the SHA-256 digest of the four
/// parts with a NUL character between each two.
String publishedOf(String rule, String file, String digest, int ordinal) =>
    '${sha256.convert(utf8.encode('$rule\x00$file\x00$digest\x00$ordinal'))}';
