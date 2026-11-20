/// The entry point of assay's analyzer plugin. The analysis server imports
/// this library and reads [plugin].
library;

import 'package:assay/src/plugin/assay_plugin.dart';
import 'package:assay/src/rule_registry.dart';

/// The plugin the analysis server loads: every rule of assay's rule registry,
/// each under the project's configuration.
final AssayPlugin plugin = AssayPlugin(rules: ruleRegistry);
