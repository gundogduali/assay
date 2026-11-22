import 'dart:io';

import 'package:assay_cli/src/init/claude_code_hooks.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:path/path.dart' as p;

/// What `init`, the command named [command], tells the person in [style]
/// when the directory of activated programs is not on the PATH it runs
/// with, or `null` when it is, and when the directory is not known.
/// [variables] are the environment variables of the program.
///
/// The hooks name the bare command `assay`, which a hook finds through
/// the PATH. The other form of the commands is printed and never
/// written: the settings can be shared by everyone who works on the
/// project, and the PATH is one machine's.
String? pathNotice(
  Map<String, String> variables,
  ConsoleStyle style, {
  required String command,
}) {
  final cache =
      variables['PUB_CACHE'] ??
      (Platform.isWindows
          ? _below(variables['LOCALAPPDATA'], ['Pub', 'Cache'])
          : _below(variables['HOME'], ['.pub-cache']));
  if (cache == null) return null;
  final bin = p.normalize(p.join(cache, 'bin'));
  final path = variables['PATH'] ?? variables['Path'] ?? '';
  final onPath = path
      .split(Platform.isWindows ? ';' : ':')
      .where((entry) => entry.isNotEmpty)
      .any((entry) => p.equals(p.normalize(entry), bin));
  if (onPath) return null;
  return [
    ...style.wrapped(
      'The directory of activated programs, `$bin`, is not on the PATH '
      'this command runs with, so a hook may not find `assay`. Put the '
      'directory on the PATH that Claude Code is started with, in the '
      'profile of your shell:',
      first: '${style.yellow(style.noticeMark)} ',
      rest: '  ',
    ),
    '    export PATH="\$PATH:$bin"',
    ...style.wrapped(
      'Or write the commands of the hooks on this machine with `dart pub '
      'global run assay_cli:assay` in the place of `assay`, which makes '
      'them:',
      first: '  ',
    ),
    for (final hook in ClaudeCodeHook.values) '    ${hook.fallbackCommand}',
    ...style.wrapped(
      '`$command` writes the bare command only: the shared settings are '
      'those of everyone who works on the project, and the PATH is that '
      'of one machine.',
      first: '  ',
    ),
  ].join('\n');
}

String? _below(String? directory, List<String> parts) =>
    directory == null || directory.isEmpty
    ? null
    : p.joinAll([directory, ...parts]);
