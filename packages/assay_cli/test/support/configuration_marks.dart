/// The configuration mark as `assay mark` takes it, for the tests that
/// take a mark without running a command.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

/// How the configuration mark of the project at [root] is taken: as
/// `assay mark` does, from the options files as they are at that moment. Which files the mark holds does not depend on
/// the rules the configuration is checked against, so assay's own are
/// taken.
ConfigurationMark Function() markOf(String root) => () {
  final project = Project(root);
  addTearDown(project.dispose);
  return ConfigurationMark.taken(project, ruleRegistry);
};
