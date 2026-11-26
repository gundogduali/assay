#!/bin/sh
# The POSIX launcher of the assay agent plugin, run by its hooks as
# `run.sh <agent> <event>` with the hook's input on standard input, where
# the agent is `claude-code` or `codex`.
#
# The agent names the plugin's root and its data directory in variables of
# its own: Claude Code in CLAUDE_PLUGIN_ROOT and CLAUDE_PLUGIN_DATA, Codex in
# PLUGIN_ROOT and PLUGIN_DATA. The launcher reads those of the agent it is
# run for and never the other's, which a session of one agent started from
# a session of the other inherits; it reads Claude Code's for any first
# argument but `codex`, as for `--version`.
#
# It runs the plugin's program, an executable built once per state of the
# program's sources into the plugin's data directory: its name holds the
# plugin version and a digest of every file the build reads, so a changed
# source builds a new executable once, even where the version stayed the
# same. Where that executable is missing, it builds it first with
# `dart compile exe`, offline: the program needs no
# package but itself, so the package configuration is written into the data
# directory and nothing touches pub, the network or the plugin's directory.
#
# One build runs at a time: the builder holds the lock file `build.lock`,
# which it creates only where there is none and which names it, as the
# PowerShell launcher does. A launcher that finds another building waits
# for it, but never as long as a hook may take: past that it ends with 0
# and says nothing, and the hook after it finds the build done. A lock whose
# owner has ended, or that is older than any build takes, was left by a
# launcher that was killed, and is taken over.
#
# The launcher never ends with exit code 2, the one that blocks the agent: a
# launcher that cannot run the program tells the person in a systemMessage,
# once in a session, and ends with 0; the hook after an edit tells nothing,
# as the turn end tells it. The program's own exit code passes through.
# POSIX shells such as dash end with 2 where the redirection of a special
# built-in or of a compound command fails, so no such command here carries
# a redirection: every write is that of a plain command, which fails alone.

set -u

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
case ${1:-} in
  codex)
    plugin_root=${PLUGIN_ROOT:-}
    data_dir=${PLUGIN_DATA:-}
    data_variable=PLUGIN_DATA
    ;;
  *)
    plugin_root=${CLAUDE_PLUGIN_ROOT:-}
    data_dir=${CLAUDE_PLUGIN_DATA:-}
    data_variable=CLAUDE_PLUGIN_DATA
    ;;
esac
plugin_root=${plugin_root:-$(dirname -- "$script_dir")}
dart_dir=$plugin_root/dart
event=${2:-}

# How long a launcher waits for another that builds, in seconds: well
# below the time either agent gives a hook.
lock_wait=30
# How old a lock is, in minutes, that no build holds any more.
lock_stale_minutes=5
# How long, in minutes, a build that failed is not tried again.
build_retry_minutes=10
# How long, in days, a marker of what a session was told is kept.
told_days=14

# Prints one systemMessage for the agent, which shows it to the person, and
# ends the launcher with 0. A path in the text may hold a backslash or a
# quote, which JSON escapes.
tell_and_end() {
  text=$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
  printf '{"systemMessage": "assay-agent: %s"}\n' "$text"
  exit 0
}

# Prints the systemMessage $1 at most once per session, and ends the
# launcher with 0: the marker, named $2 and by the session id read from the
# hook's input, is kept under told/ of the data directory, or of the
# temporary directory where there is none, and removed after $told_days
# days. The hook after an edit prints nothing.
tell_once_and_end() {
  if [ "$event" = after-edit ]; then
    exit 0
  fi
  input=$(cat 2>/dev/null)
  session=$(printf '%s' "$input" |
    sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_-]*\)".*/\1/p' |
    head -n 1)
  if [ -n "$session" ]; then
    told=${data_dir:-${TMPDIR:-/tmp}/assay-agent}/told
    marker=$told/$2-$session
    if [ -e "$marker" ]; then
      exit 0
    fi
    mkdir -p "$told" 2>/dev/null && touch "$marker" 2>/dev/null
    find "$told" -type f -mtime +"$told_days" -exec rm -f {} + 2>/dev/null
  fi
  tell_and_end "$1"
}

# Whether the file $1 was last modified more than $2 minutes ago. Where
# find cannot tell, it is taken as old.
older_than() {
  found=$(find "$1" -prune -mmin +"$2" 2>/dev/null) || return 0
  [ -n "$found" ]
}

if [ -z "$data_dir" ]; then
  tell_once_and_end "$data_variable is not set, so the plugin has nowhere to build its program: the agent did not set it. Run the plugin from the agent that installed it." no-data
fi

# The digest of the program's sources: of each file under bin/ and lib/ and
# of pubspec.yaml, by its path relative to the program's directory, in an
# order that does not depend on the file system. It takes a few
# milliseconds, which every hook pays.
source_digest() {
  if command -v sha256sum >/dev/null 2>&1; then
    set -- sha256sum
  elif command -v shasum >/dev/null 2>&1; then
    set -- shasum -a 256
  else
    set -- cksum
  fi
  (cd "$dart_dir" && find bin lib pubspec.yaml -type f -exec "$@" {} + |
    LC_ALL=C sort | "$@") | cut -c 1-16 | tr -d ' '
}

version=$(sed -n 's/^version:[[:space:]]*//p' "$dart_dir/pubspec.yaml" | head -n 1)
digest=$(source_digest)
case $(uname -s) in
  MINGW* | MSYS* | CYGWIN*) suffix=.exe ;;
  *) suffix= ;;
esac
executable=$data_dir/bin/assay-agent-$version-$digest$suffix
build_failed=$data_dir/build.failed
lock=$data_dir/build.lock
lock_owner="sh $$"

# Removes the executables of older builds from the data directory, once
# the one at $executable is built. Two versions of the plugin run side by
# side while a session that started before an update goes on, so of the
# builds of other versions the newest is kept: removing it would have the
# two rebuild in turn. The builds of this version from other sources are
# removed; only a change of the plugin's files in place makes them. A build
# is removed only where it is neither of those two, so no launcher that
# found its executable is left to start one that is gone. A partial file is
# another launcher's build that is not done, and is left to it.
remove_older_builds() {
  kept_other=
  for name in $(ls -t "$data_dir/bin" 2>/dev/null); do
    case $name in
      *.partial.*) continue ;;
      assay-agent-*) ;;
      *) continue ;;
    esac
    built=$data_dir/bin/$name
    if [ "$built" = "$executable" ]; then
      continue
    fi
    # What follows the version in the name: nothing, as in a build named
    # before builds had a digest, or a dash and the digest, which holds no
    # dash. Anything else is of another version.
    rest=${name%.exe}
    rest=${rest#"assay-agent-$version"}
    case $rest in
      '' | -*) same_version=yes ;;
      *) same_version=no ;;
    esac
    case ${rest#-} in
      *-*) same_version=no ;;
    esac
    if [ "$same_version" = yes ]; then
      rm -f "$built" 2>/dev/null
    elif [ -z "$kept_other" ]; then
      kept_other=$name
    else
      rm -f "$built" 2>/dev/null
    fi
  done
}

# Whether the lock was left by a launcher that ended without removing it:
# one of the POSIX launcher whose process has ended, or one older than any
# build takes, as one of the PowerShell launcher, whose process this shell
# cannot see.
lock_is_stale() {
  owner=$(cat "$lock" 2>/dev/null) || owner=
  case $owner in
    "sh "*) kill -0 "${owner#sh }" 2>/dev/null || return 0 ;;
  esac
  older_than "$lock" "$lock_stale_minutes"
}

# Takes the lock, waiting for another launcher that holds it; ends the
# launcher with 0, and silently, where it waited $lock_wait seconds.
take_lock() {
  waited=0
  misses=0
  while :; do
    if (set -C && printf '%s\n' "$lock_owner" >"$lock") 2>/dev/null; then
      trap 'release_lock' EXIT
      trap 'exit 130' INT
      trap 'exit 143' TERM
      return 0
    fi
    if [ -d "$lock" ]; then
      # The lock of an earlier launcher, a directory.
      rm -rf "$lock" 2>/dev/null && continue
    elif [ ! -e "$lock" ]; then
      misses=$((misses + 1))
      if [ "$misses" -ge 3 ]; then
        tell_once_and_end "could not create $lock." no-lock
      fi
      continue
    elif lock_is_stale; then
      rm -f "$lock" 2>/dev/null && continue
    fi
    if [ "$waited" -ge "$lock_wait" ]; then
      exit 0
    fi
    sleep 1
    waited=$((waited + 1))
  done
}

# Removes the lock where it is still this launcher's.
release_lock() {
  if [ "$(cat "$lock" 2>/dev/null)" = "$lock_owner" ]; then
    rm -f "$lock" 2>/dev/null
  fi
}

# Builds the program into $executable, through a partial file that is
# renamed only once the build has succeeded. A build that fails is not
# tried again for $build_retry_minutes minutes.
build_program() {
  build_dir=$data_dir/build
  mkdir -p "$build_dir" 2>/dev/null ||
    tell_once_and_end "could not create $build_dir." no-build-dir
  case $dart_dir in
    /*) root_uri=file://$dart_dir ;;
    *) root_uri=file:///$dart_dir ;;
  esac
  root_uri=$(printf '%s' "$root_uri" | sed -e 's/%/%25/g' -e 's/ /%20/g' \
    -e 's/#/%23/g' -e 's/?/%3F/g' -e 's/"/%22/g' -e 's/\\/\//g')
  partial=$executable.partial.$$
  if printf '%s\n' '{' '  "configVersion": 2,' '  "packages": [' '    {' \
    '      "name": "assay_agent",' "      \"rootUri\": \"$root_uri/\"," \
    '      "packageUri": "lib/",' '      "languageVersion": "3.11"' '    }' \
    '  ]' '}' 2>/dev/null >"$build_dir/package_config.json" &&
    (cd "$build_dir" && dart compile exe --verbosity=warning \
      --packages="$build_dir/package_config.json" -o "$partial" \
      "$dart_dir/bin/assay_agent.dart" >"$data_dir/build.log" 2>&1) &&
    mv -f "$partial" "$executable" 2>/dev/null; then
    rm -f "$build_failed" 2>/dev/null
    remove_older_builds
    return 0
  fi
  rm -f "$partial" 2>/dev/null
  printf '%s\n' "$executable" 2>/dev/null >"$build_failed"
  tell_once_and_end "could not build its program with dart compile exe; see $data_dir/build.log." build-failed
}

# Whether the build of $executable failed less than $build_retry_minutes
# minutes ago.
failed_lately() {
  [ "$(cat "$build_failed" 2>/dev/null)" = "$executable" ] &&
    ! older_than "$build_failed" "$build_retry_minutes"
}

if [ ! -x "$executable" ]; then
  if ! command -v dart >/dev/null 2>&1; then
    tell_once_and_end 'dart is not on PATH, so the plugin cannot build its program and assay does not judge this session. Put the bin directory of the Dart or Flutter SDK on PATH and start a new session.' no-dart
  fi
  if failed_lately; then
    tell_once_and_end "could not build its program with dart compile exe; see $data_dir/build.log." build-failed
  fi
  mkdir -p "$data_dir/bin" 2>/dev/null ||
    tell_once_and_end "could not create $data_dir/bin." no-bin
  take_lock
  if [ ! -x "$executable" ]; then
    build_program
  fi
  release_lock
  trap - EXIT INT TERM
fi

exec "$executable" "$@"
