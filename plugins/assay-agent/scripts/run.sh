#!/bin/sh
# The POSIX launcher of the assay agent plugin, run by its hooks as
# `run.sh claude-code <event>` with the hook's input on standard input.
#
# It runs the plugin's program, an executable built once per plugin version
# into the plugin's data directory. Where that executable is missing, it
# builds it first with `dart compile exe`, offline: the program needs no
# package but itself, so the package configuration is written into the data
# directory and nothing touches pub, the network or the plugin's directory.
# One build runs at a time; a launcher that finds another building waits.
#
# The launcher never ends with exit code 2, the one that blocks the agent: a
# launcher that cannot run the program tells the person in a systemMessage
# and ends with 0. The program's own exit code passes through.

set -u

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
plugin_root=${CLAUDE_PLUGIN_ROOT:-$(dirname -- "$script_dir")}
dart_dir=$plugin_root/dart
data_dir=${CLAUDE_PLUGIN_DATA:-}

# Prints one systemMessage for Claude Code and ends the launcher with 0. A
# path in the text may hold a backslash or a quote, which JSON escapes.
tell_and_end() {
  text=$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
  printf '{"systemMessage": "assay-agent: %s"}\n' "$text"
  exit 0
}

# Prints the systemMessage at most once per session: the marker is named by
# the session id read from the hook's input.
tell_once_and_end() {
  input=$(cat)
  session=$(printf '%s' "$input" |
    sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_-]*\)".*/\1/p' |
    head -n 1)
  if [ -n "$session" ]; then
    marker=$data_dir/told/$2-$session
    if [ -e "$marker" ]; then
      exit 0
    fi
    mkdir -p "$data_dir/told" 2>/dev/null && : >"$marker" 2>/dev/null
  fi
  tell_and_end "$1"
}

if [ -z "$data_dir" ]; then
  tell_and_end 'CLAUDE_PLUGIN_DATA is not set, so the plugin has nowhere to build its program. Run it from Claude Code.'
fi

version=$(sed -n 's/^version:[[:space:]]*//p' "$dart_dir/pubspec.yaml" | head -n 1)
case $(uname -s) in
  MINGW* | MSYS* | CYGWIN*) suffix=.exe ;;
  *) suffix= ;;
esac
executable=$data_dir/bin/assay-agent-$version$suffix

if [ ! -x "$executable" ]; then
  if ! command -v dart >/dev/null 2>&1; then
    tell_once_and_end 'dart is not on PATH, so the plugin cannot build its program and assay does not judge this session. Put the bin directory of the Dart or Flutter SDK on PATH and start a new session.' no-dart
  fi

  mkdir -p "$data_dir/bin" || tell_and_end "could not create $data_dir/bin."
  lock=$data_dir/build.lock
  waited=0
  until mkdir "$lock" 2>/dev/null; do
    # A lock whose builder has ended is left by a launcher that was killed.
    holder=$(cat "$lock/pid" 2>/dev/null || true)
    if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then
      rm -rf "$lock"
      continue
    fi
    if [ "$waited" -ge 300 ]; then
      tell_and_end "another launcher has held $lock for five minutes. Remove it if no build is running."
    fi
    sleep 1
    waited=$((waited + 1))
  done
  trap 'rm -rf "$lock"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  echo $$ >"$lock/pid"

  if [ ! -x "$executable" ]; then
    build_dir=$data_dir/build
    mkdir -p "$build_dir"
    case $dart_dir in
      /*) root_uri=file://$dart_dir ;;
      *) root_uri=file:///$dart_dir ;;
    esac
    root_uri=$(printf '%s' "$root_uri" | sed -e 's/%/%25/g' -e 's/ /%20/g' \
      -e 's/#/%23/g' -e 's/?/%3F/g' -e 's/"/%22/g' -e 's/\\/\//g')
    cat >"$build_dir/package_config.json" <<EOF
{
  "configVersion": 2,
  "packages": [
    {
      "name": "assay_agent",
      "rootUri": "$root_uri/",
      "packageUri": "lib/",
      "languageVersion": "3.11"
    }
  ]
}
EOF
    partial=$executable.partial.$$
    if (cd "$build_dir" && dart compile exe --verbosity=warning \
      --packages="$build_dir/package_config.json" -o "$partial" \
      "$dart_dir/bin/assay_agent.dart") >"$data_dir/build.log" 2>&1 &&
      mv -f "$partial" "$executable"; then
      :
    else
      rm -f "$partial"
      tell_and_end "could not build its program with dart compile exe; see $data_dir/build.log."
    fi
  fi

  rm -rf "$lock"
  trap - EXIT INT TERM
fi

exec "$executable" "$@"
