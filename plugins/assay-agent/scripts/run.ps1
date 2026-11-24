# The PowerShell launcher of the assay agent plugin, run by its hooks on
# Windows without Git Bash as `run.ps1 claude-code <event>` with the hook's
# input on standard input. It does what the POSIX launcher `run.sh` does.
#
# It runs the plugin's program, an executable built once per plugin version
# into the plugin's data directory. Where that executable is missing, it
# builds it first with `dart compile exe`, offline: the program needs no
# package but itself, so the package configuration is written into the data
# directory and nothing touches pub, the network or the plugin's directory.
# One build runs at a time: the builder holds the lock file open with no
# sharing, and the system lets it go when the builder ends, however it ends.
#
# The launcher never ends with exit code 2, the one that blocks the agent: a
# launcher that cannot run the program tells the person in a systemMessage
# and ends with 0. The program's own exit code passes through.
#
# Written for Windows PowerShell 5.1, which every Windows has.

$ErrorActionPreference = 'Stop'
$launcherArgs = @($args)
$utf8 = New-Object System.Text.UTF8Encoding $false

# Prints one systemMessage for Claude Code and ends the launcher with 0.
function Write-MessageAndEnd([string] $Text) {
  $quoted = ConvertTo-Json -InputObject ('assay-agent: ' + $Text) -Compress
  [Console]::Out.WriteLine('{"systemMessage": ' + $quoted + '}')
  [Console]::Out.Flush()
  exit 0
}

# The hook's input, read whole as bytes so that it reaches the program as
# Claude Code wrote it.
function Read-HookInput {
  $stream = [Console]::OpenStandardInput()
  $buffer = New-Object System.IO.MemoryStream
  $stream.CopyTo($buffer)
  return , $buffer.ToArray()
}

# Prints the systemMessage at most once per session: the marker is named by
# the session id read from the hook's input.
function Write-MessageOnceAndEnd([string] $Text, [string] $Name, [byte[]] $Bytes) {
  $session = $null
  try {
    $session = ($utf8.GetString($Bytes) | ConvertFrom-Json).session_id
  } catch {
    $session = $null
  }
  if ($session -is [string] -and $session -match '^[A-Za-z0-9_-]+$') {
    $told = Join-Path $dataDir 'told'
    $marker = Join-Path $told "$Name-$session"
    if (Test-Path -LiteralPath $marker) { exit 0 }
    try {
      [void] (New-Item -ItemType Directory -Force -Path $told)
      [System.IO.File]::WriteAllText($marker, '', $utf8)
    } catch {
      # The message is told again next time; nothing else depends on it.
      $null = $_
    }
  }
  Write-MessageAndEnd $Text
}

# Opens the lock file with no sharing, waiting up to five minutes for a
# builder that holds it.
function Open-BuildLock([string] $Path) {
  $deadline = (Get-Date).AddMinutes(5)
  while ($true) {
    try {
      return [System.IO.File]::Open($Path, 'OpenOrCreate', 'ReadWrite', 'None')
    } catch {
      if ((Get-Date) -gt $deadline) {
        Write-MessageAndEnd "another launcher has held $Path for five minutes."
      }
      Start-Sleep -Milliseconds 500
    }
  }
}

# Builds the program into $Executable, through a partial file that is
# renamed only once the build has succeeded.
function Build-Program([string] $Executable, [string] $DartCommand) {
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
  $log = Join-Path $dataDir 'build.log'
  $entry = Join-Path $dartDir 'bin\assay_agent.dart'
  $ErrorActionPreference = 'Continue'
  Push-Location -LiteralPath $buildDir
  try {
    & $DartCommand compile exe --verbosity=warning "--packages=$config" -o $partial $entry > $log 2>&1
    $built = ($LASTEXITCODE -eq 0) -and (Test-Path -LiteralPath $partial)
  } finally {
    Pop-Location
    $ErrorActionPreference = 'Stop'
  }
  if (-not $built) {
    Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
    Write-MessageAndEnd "could not build its program with dart compile exe; see $log."
  }
  Move-Item -LiteralPath $partial -Destination $Executable -Force
}

# Runs the program with the hook's input on its standard input. Its standard
# output and error are this launcher's, so its answer reaches Claude Code.
function Invoke-Program([string] $Executable, [byte[]] $Bytes) {
  $start = New-Object System.Diagnostics.ProcessStartInfo
  $start.FileName = $Executable
  $start.Arguments = ($launcherArgs | ForEach-Object { '"' + $_ + '"' }) -join ' '
  $start.UseShellExecute = $false
  $start.RedirectStandardInput = $true
  $process = [System.Diagnostics.Process]::Start($start)
  $process.StandardInput.BaseStream.Write($Bytes, 0, $Bytes.Length)
  $process.StandardInput.Close()
  $process.WaitForExit()
  return $process.ExitCode
}

try {
  $pluginRoot = $env:CLAUDE_PLUGIN_ROOT
  if (-not $pluginRoot) { $pluginRoot = Split-Path -Parent $PSScriptRoot }
  $dartDir = Join-Path $pluginRoot 'dart'
  $dataDir = $env:CLAUDE_PLUGIN_DATA
  $hookInput = Read-HookInput
  if (-not $dataDir) {
    Write-MessageAndEnd 'CLAUDE_PLUGIN_DATA is not set, so the plugin has nowhere to build its program. Run it from Claude Code.'
  }

  $pubspec = Get-Content -LiteralPath (Join-Path $dartDir 'pubspec.yaml')
  $version = ($pubspec | Where-Object { $_ -match '^version:\s*(\S+)' } |
      Select-Object -First 1) -replace '^version:\s*', ''
  $binDir = Join-Path $dataDir 'bin'
  $executable = Join-Path $binDir "assay-agent-$version.exe"

  if (-not (Test-Path -LiteralPath $executable)) {
    $dart = Get-Command dart -ErrorAction SilentlyContinue
    if (-not $dart) {
      Write-MessageOnceAndEnd 'dart is not on PATH, so the plugin cannot build its program and assay does not judge this session. Put the bin directory of the Dart or Flutter SDK on PATH and start a new session.' 'no-dart' $hookInput
    }
    [void] (New-Item -ItemType Directory -Force -Path $binDir)
    $lock = Open-BuildLock (Join-Path $dataDir 'build.lock')
    try {
      if (-not (Test-Path -LiteralPath $executable)) {
        Build-Program $executable $dart.Source
      }
    } finally {
      $lock.Dispose()
    }
  }

  $code = Invoke-Program $executable $hookInput
} catch {
  Write-MessageAndEnd "the launcher failed: $($_.Exception.Message)"
}
exit $code
