/// The entry point of the fixture plugin: assay's plugin, loaded with
/// `suppression_requires_justification` alone.
library;

import 'package:assay/assay.dart';
import 'package:assay/src/plugin/assay_plugin.dart';

/// The plugin the analysis server loads.
final AssayPlugin plugin = AssayPlugin(
  rules: RuleRegistry(const [SuppressionRequiresJustification()]),
);
