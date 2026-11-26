# The PowerShell launcher of the assay agent plugin, run by its hooks on
# Windows as `run.ps1 <agent> <event>` with the hook's input on standard
# input, where the agent is `claude-code`, without Git Bash, or `codex`. It
# does what the POSIX launcher `run.sh` does.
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
# POSIX launcher does. A launcher that finds another building waits for it,
# but never as long as a hook may take: past that it ends with 0 and says
# nothing, and the hook after it finds the build done. A lock whose owner
# has ended, or that is older than any build takes, was left by a launcher
# that was killed, and is taken over.
#
# The launcher never ends with exit code 2, the one that blocks the agent: a
# launcher that cannot run the program tells the person in a systemMessage,
# once in a session, and ends with 0; the hook after an edit tells nothing,
# as the turn end tells it. The program's own exit code passes through.
#
# Written for Windows PowerShell 5.1, which every Windows has. It holds
# ASCII only, as 5.1 reads a script without a byte order mark in the code
# page of the system; its line endings are line feeds, which 5.1 reads as
# well as any.

$ErrorActionPreference = 'Stop'
$launcherArgs = @($args)
$agent = if ($launcherArgs.Count -ge 1) { $launcherArgs[0] } else { '' }
$hookEvent = if ($launcherArgs.Count -ge 2) { $launcherArgs[1] } else { '' }
$rootVariable = 'CLAUDE_PLUGIN_ROOT'
$dataVariable = 'CLAUDE_PLUGIN_DATA'
if ($agent -ceq 'codex') {
  $rootVariable = 'PLUGIN_ROOT'
  $dataVariable = 'PLUGIN_DATA'
}
$utf8 = New-Object System.Text.UTF8Encoding $false

# How long a launcher waits for another that builds, in seconds: well
# below the time either agent gives a hook.
$lockWaitSeconds = 30
# How old a lock is, in minutes, that no build holds any more.
$lockStaleMinutes = 5
# How long, in minutes, a build that failed is not tried again.
$buildRetryMinutes = 10
# How long, in days, a marker of what a session was told is kept.
$toldDays = 14

# Prints one systemMessage for the agent, which shows it to the person, and
# ends the launcher with 0.
function Write-MessageAndEnd([string] $Text) {
  $quoted = ConvertTo-Json -InputObject ('assay-agent: ' + $Text) -Compress
  [Console]::Out.WriteLine('{"systemMessage": ' + $quoted + '}')
  [Console]::Out.Flush()
  exit 0
}

# The hook's input, read whole as bytes so that it reaches the program as
# the agent wrote it.
function Read-HookInput {
  $stream = [Console]::OpenStandardInput()
  $buffer = New-Object System.IO.MemoryStream
  $stream.CopyTo($buffer)
  return , $buffer.ToArray()
}

# Prints the systemMessage $Text at most once per session, and ends the
# launcher with 0: the marker, named $Name and by the session id read from
# the hook's input, is kept under told\ of the data directory, or of the
# temporary directory where there is none, and removed after $toldDays
# days. The hook after an edit prints nothing.
function Write-MessageOnceAndEnd([string] $Text, [string] $Name) {
  if ($hookEvent -eq 'after-edit') { exit 0 }
  $session = $null
  try {
    $session = ($utf8.GetString($hookInput) | ConvertFrom-Json).session_id
  } catch {
    $session = $null
  }
  if ($session -is [string] -and $session -match '^[A-Za-z0-9_-]+$') {
    $base = $dataDir
    if (-not $base) { $base = Join-Path ([System.IO.Path]::GetTempPath()) 'assay-agent' }
    $told = Join-Path $base 'told'
    $marker = Join-Path $told "$Name-$session"
    if (Test-Path -LiteralPath $marker) { exit 0 }
    try {
      [void] (New-Item -ItemType Directory -Force -Path $told)
      [System.IO.File]::WriteAllText($marker, '', $utf8)
      $before = (Get-Date).AddDays(-$toldDays)
      Get-ChildItem -LiteralPath $told -File |
        Where-Object { $_.LastWriteTime -lt $before } |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }
    } catch {
      # The message is told again next time; nothing else depends on it.
      $null = $_
    }
  }
  Write-MessageAndEnd $Text
}

# Whether the file at $Path was last modified more than $Minutes minutes
# ago.
function Test-OlderThan([string] $Path, [int] $Minutes) {
  $item = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
  return ($null -ne $item) -and ($item.LastWriteTime -lt (Get-Date).AddMinutes(-$Minutes))
}

# The digest of the program's sources, as the POSIX launcher makes it: the
# SHA-256 of the lines `<digest>  <path>` of each file under bin\ and lib\
# and of pubspec.yaml, by its path relative to the program's directory with
# forward slashes, sorted by their characters, each line ending in a line
# feed. The first 16 hexadecimal digits name the build.
function Get-SourceDigest {
  $files = @(Get-ChildItem -LiteralPath (Join-Path $dartDir 'bin'), (Join-Path $dartDir 'lib') -Recurse -File)
  $files += Get-Item -LiteralPath (Join-Path $dartDir 'pubspec.yaml')
  $prefix = (Get-Item -LiteralPath $dartDir).FullName.TrimEnd('\', '/').Length + 1
  $lines = [System.Collections.Generic.List[string]]::new()
  foreach ($file in $files) {
    $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $relative = $file.FullName.Substring($prefix).Replace('\', '/')
    $lines.Add("$hash  $relative")
  }
  $lines.Sort([System.StringComparer]::Ordinal)
  $text = ($lines | ForEach-Object { "$_`n" }) -join ''
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try {
    $bytes = $sha.ComputeHash($utf8.GetBytes($text))
  } finally {
    $sha.Dispose()
  }
  return (-join ($bytes | ForEach-Object { $_.ToString('x2') })).Substring(0, 16)
}

# Removes the executables of older builds from the data directory, once
# the one at $Executable is built, as the POSIX launcher does: of the
# builds of other versions the newest is kept, for a session that started
# before an update and goes on; the builds of this version from other
# sources are removed. A partial file is another launcher's build that is
# not done, and is left to it. One that a session still runs cannot be
# removed and stays until a later build removes it.
function Remove-OlderBuilds([string] $Executable, [string] $Version) {
  $keptOther = $false
  $prefix = "assay-agent-$Version"
  $builds = Get-ChildItem -LiteralPath (Split-Path -Parent $Executable) -Filter 'assay-agent-*' -File |
    Sort-Object LastWriteTime -Descending
  foreach ($build in $builds) {
    if ($build.FullName -eq $Executable -or $build.Name -like '*.partial.*') { continue }
    # What follows the version in the name: nothing, as in a build named
    # before builds had a digest, or a dash and the digest, which holds no
    # dash. Anything else is of another version.
    $rest = $build.Name -replace '\.exe$', ''
    $sameVersion = $rest.StartsWith($prefix, [System.StringComparison]::Ordinal) -and
      ($rest.Substring($prefix.Length) -match '^(-[^-]*)?$')
    if ($sameVersion -or $keptOther) {
      Remove-Item -LiteralPath $build.FullName -Force -ErrorAction SilentlyContinue
    } else {
      $keptOther = $true
    }
  }
}

# Whether the lock at $Path was left by a launcher that ended without
# removing it: one of the PowerShell launcher whose process has ended, or
# one older than any build takes, as one of the POSIX launcher, whose
# process this launcher cannot see.
function Test-StaleLock([string] $Path) {
  $owner = ''
  try { $owner = [System.IO.File]::ReadAllText($Path).Trim() } catch { $owner = '' }
  if ($owner -match '^ps (\d+)$') {
    if (-not (Get-Process -Id ([int] $Matches[1]) -ErrorAction SilentlyContinue)) { return $true }
  }
  return Test-OlderThan $Path $lockStaleMinutes
}

# Takes the lock at $Path, waiting for another launcher that holds it;
# ends the launcher with 0, and silently, where it waited
# $lockWaitSeconds seconds.
function Enter-BuildLock([string] $Path) {
  $deadline = (Get-Date).AddSeconds($lockWaitSeconds)
  $misses = 0
  while ($true) {
    try {
      $stream = [System.IO.File]::Open($Path, 'CreateNew', 'Write', 'Read')
      try {
        $bytes = $utf8.GetBytes("ps $PID`n")
        $stream.Write($bytes, 0, $bytes.Length)
      } finally {
        $stream.Dispose()
      }
      return
    } catch {
      $null = $_
    }
    if (Test-Path -LiteralPath $Path -PathType Container) {
      # The lock of an earlier launcher, a directory.
      Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
      if (-not (Test-Path -LiteralPath $Path)) { continue }
    } elseif (-not (Test-Path -LiteralPath $Path)) {
      $misses += 1
      if ($misses -ge 3) { Write-MessageOnceAndEnd "could not create $Path." 'no-lock' }
      continue
    }
    if (Test-StaleLock $Path) {
      Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
      if (-not (Test-Path -LiteralPath $Path)) { continue }
    }
    if ((Get-Date) -gt $deadline) { exit 0 }
    Start-Sleep -Milliseconds 500
  }
}

# Removes the lock at $Path where it is still this launcher's.
function Exit-BuildLock([string] $Path) {
  try {
    if ([System.IO.File]::ReadAllText($Path).Trim() -eq "ps $PID") {
      Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    }
  } catch {
    $null = $_
  }
}

# Builds the program into $Executable, through a partial file that is
# renamed only once the build has succeeded. A build that fails is not
# tried again for $buildRetryMinutes minutes.
function Build-Program([string] $Executable, [string] $DartCommand, [string] $Version) {
  $buildDir = Join-Path $dataDir 'build'
  [void] (New-Item -ItemType Directory -Force -Path $buildDir)
  $config = Join-Path $buildDir 'package_config.json'
  $rootUri = (New-Object System.Uri ($dartDir.TrimEnd('\', '/') + '\')).AbsoluteUri
  $configText = @{
    configVersion = 2
    packages = @(@{
        name = 'assay_agent'
        rootUri = $rootUri
        packageUri = 'lib/'
        languageVersion = '3.11'
      })
  } | ConvertTo-Json -Depth 4
  [System.IO.File]::WriteAllText($config, $configText, $utf8)

  $partial = "$Executable.partial.$PID"
  $entry = Join-Path $dartDir 'bin\assay_agent.dart'
  $ErrorActionPreference = 'Continue'
  Push-Location -LiteralPath $buildDir
  try {
    & $DartCommand compile exe --verbosity=warning "--packages=$config" -o $partial $entry > $buildLog 2>&1
    $built = ($LASTEXITCODE -eq 0) -and (Test-Path -LiteralPath $partial)
  } finally {
    Pop-Location
    $ErrorActionPreference = 'Stop'
  }
  if (-not $built) {
    Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
    try { [System.IO.File]::WriteAllText($buildFailed, $Executable, $utf8) } catch { $null = $_ }
    Write-MessageOnceAndEnd "could not build its program with dart compile exe; see $buildLog." 'build-failed'
  }
  Move-Item -LiteralPath $partial -Destination $Executable -Force
  Remove-Item -LiteralPath $buildFailed -Force -ErrorAction SilentlyContinue
  Remove-OlderBuilds $Executable $Version
}

# Whether the build of $Executable failed less than $buildRetryMinutes
# minutes ago.
function Test-FailedLately([string] $Executable) {
  $failed = ''
  try { $failed = [System.IO.File]::ReadAllText($buildFailed).Trim() } catch { return $false }
  return ($failed -eq $Executable) -and -not (Test-OlderThan $buildFailed $buildRetryMinutes)
}

# Runs the program with the hook's input on its standard input. Its standard
# output and error are this launcher's, so its answer reaches the agent.
# A program that ends without reading its input, as `--version`, closes the
# pipe, and what is left of the input is of no use to it.
function Invoke-Program([string] $Executable, [byte[]] $Bytes) {
  $start = New-Object System.Diagnostics.ProcessStartInfo
  $start.FileName = $Executable
  $start.Arguments = ($launcherArgs | ForEach-Object { '"' + $_ + '"' }) -join ' '
  $start.UseShellExecute = $false
  $start.RedirectStandardInput = $true
  $process = [System.Diagnostics.Process]::Start($start)
  try {
    $process.StandardInput.BaseStream.Write($Bytes, 0, $Bytes.Length)
    $process.StandardInput.Close()
  } catch [System.IO.IOException] {
    $null = $_
  }
  $process.WaitForExit()
  return $process.ExitCode
}

try {
  $pluginRoot = [Environment]::GetEnvironmentVariable($rootVariable)
  if (-not $pluginRoot) { $pluginRoot = Split-Path -Parent $PSScriptRoot }
  $dartDir = Join-Path $pluginRoot 'dart'
  $dataDir = [Environment]::GetEnvironmentVariable($dataVariable)
  $hookInput = Read-HookInput
  if (-not $dataDir) {
    Write-MessageOnceAndEnd "$dataVariable is not set, so the plugin has nowhere to build its program: the agent did not set it. Run the plugin from the agent that installed it." 'no-data'
  }

  $pubspec = Get-Content -LiteralPath (Join-Path $dartDir 'pubspec.yaml')
  $version = ($pubspec | Where-Object { $_ -match '^version:\s*(\S+)' } |
      Select-Object -First 1) -replace '^version:\s*', ''
  $binDir = Join-Path $dataDir 'bin'
  $executable = Join-Path $binDir "assay-agent-$version-$(Get-SourceDigest).exe"
  $buildLog = Join-Path $dataDir 'build.log'
  $buildFailed = Join-Path $dataDir 'build.failed'

  if (-not (Test-Path -LiteralPath $executable)) {
    $dart = Get-Command dart -ErrorAction SilentlyContinue
    if (-not $dart) {
      Write-MessageOnceAndEnd 'dart is not on PATH, so the plugin cannot build its program and assay does not judge this session. Put the bin directory of the Dart or Flutter SDK on PATH and start a new session.' 'no-dart'
    }
    if (Test-FailedLately $executable) {
      Write-MessageOnceAndEnd "could not build its program with dart compile exe; see $buildLog." 'build-failed'
    }
    [void] (New-Item -ItemType Directory -Force -Path $binDir)
    $lock = Join-Path $dataDir 'build.lock'
    Enter-BuildLock $lock
    try {
      if (-not (Test-Path -LiteralPath $executable)) {
        Build-Program $executable $dart.Source $version
      }
    } finally {
      Exit-BuildLock $lock
    }
  }

  $code = Invoke-Program $executable $hookInput
} catch {
  Write-MessageOnceAndEnd "the launcher failed: $($_.Exception.Message)" 'launcher-failed'
}
exit $code
