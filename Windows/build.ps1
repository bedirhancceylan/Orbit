# Requires PowerShell 5.1+ on Windows and an installed full JDK (21 or 25 recommended).
# Example: .\Windows\build.ps1 -Jdk 'C:\Program Files\Java\jdk-21'
[CmdletBinding()]
param([string] $Jdk = $env:JAVA_HOME)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'The Windows app image must be built on Windows.'
}
$root = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Jdk)) {
    $compiler = Get-Command javac.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $compiler) { throw 'Point -Jdk or JAVA_HOME at an installed JDK.' }
    $Jdk = Split-Path -Parent (Split-Path -Parent $compiler.Source)
}
$Jdk = (Get-Item -LiteralPath $Jdk).FullName
$bin = Join-Path $Jdk 'bin'
foreach ($tool in 'java', 'javac', 'jar', 'jlink', 'jpackage') {
    if (-not [IO.File]::Exists((Join-Path $bin "$tool.exe"))) { throw "Missing $tool.exe. Check -Jdk or JAVA_HOME." }
}
function Invoke-OrbitTool([string] $ToolName, [string[]] $ToolArgs) {
    $executable = Join-Path $bin "$ToolName.exe"
    & $executable @ToolArgs
    if ($LASTEXITCODE -ne 0) { throw "$ToolName failed with exit code $LASTEXITCODE." }
}

# Ignore the plist DOCTYPE entirely. The build has no network dependencies.
$settings = [Xml.XmlReaderSettings]::new()
$settings.DtdProcessing = [Xml.DtdProcessing]::Ignore
$settings.XmlResolver = $null
$reader = [Xml.XmlReader]::Create((Join-Path $root 'Resources\Info.plist'), $settings)
try {
    $plist = [Xml.XmlDocument]::new()
    $plist.XmlResolver = $null
    $plist.Load($reader)
} finally { $reader.Dispose() }
$node = $plist.SelectSingleNode('/plist/dict/key[.="CFBundleShortVersionString"]/following-sibling::*[1][self::string]')
if (-not $node -or $node.InnerText -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid CFBundleShortVersionString.' }
$version = $node.InnerText
# Every release has a name of its own, the same one as on the Mac.
if ($env:ORBIT_BUILD_NUMBER) {
    if ($env:ORBIT_BUILD_NUMBER -notmatch '^[1-9][0-9]{0,4}$') { throw 'Invalid ORBIT_BUILD_NUMBER.' }
    $version = ($version -replace '\.\d+$', '') + '.' + $env:ORBIT_BUILD_NUMBER
}

function Test-OrbitImage([string] $App, [string] $Sandbox) {
    foreach ($file in 'Orbit.exe', 'app\Orbit.jar', 'app\Orbit.cfg', 'runtime\bin\server\jvm.dll', 'runtime\bin\javaw.exe') {
        if (-not [IO.File]::Exists((Join-Path $App $file))) { throw "Missing image file: $file" }
    }
    $cfg = [IO.File]::ReadAllText((Join-Path $App 'app\Orbit.cfg'))
    if ($cfg -match '(?i)[a-z]:[\\/]') { throw 'Absolute path in launcher configuration.' }

    [void][IO.Directory]::CreateDirectory($Sandbox)
    $marker = Join-Path $Sandbox 'native launch.ok'
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = Join-Path $App 'Orbit.exe'
    $start.WorkingDirectory = $Sandbox
    $start.UseShellExecute = $false
    $start.Arguments = '--self-test "' + $marker + '"'
    foreach ($key in 'USERPROFILE', 'APPDATA', 'LOCALAPPDATA', 'TEMP', 'TMP') {
        $start.EnvironmentVariables[$key] = $Sandbox
    }
    foreach ($key in 'JAVA_HOME', 'JDK_JAVA_OPTIONS', 'JAVA_TOOL_OPTIONS', '_JAVA_OPTIONS', 'CLASSPATH') {
        $start.EnvironmentVariables.Remove($key)
    }
    $child = [Diagnostics.Process]::Start($start)
    try {
        if (-not $child.WaitForExit(45000)) {
            $child.Kill()
            [void]$child.WaitForExit(5000)
            throw 'Packaged Orbit.exe self-test timed out.'
        }
        if ($child.ExitCode -ne 0 -or -not [IO.File]::Exists($marker) -or [IO.File]::ReadAllText($marker).Trim() -cne 'OK') {
            throw 'Packaged Orbit.exe did not complete the self-test.'
        }
    } finally { $child.Dispose() }
}

# jpackage and the extracted launcher can leave read-only files or short-lived
# Windows handles. Only remove this run's private staging folders. Cleanup
# must not mask an earlier compiler, test, or archive verification error.
function Remove-OrbitBuildDirectory([string] $Directory) {
    foreach ($delay in @(0, 250, 500, 1000, 2000, 4000)) {
        if (-not [IO.Directory]::Exists($Directory)) { return }
        if ($delay -gt 0) { Start-Sleep -Milliseconds $delay }
        try {
            Remove-Item -LiteralPath $Directory -Recurse -Force -ErrorAction Stop
            return
        } catch {
            if ($delay -eq 4000 -and [IO.Directory]::Exists($Directory)) {
                Write-Warning "Windows still holds a temporary Orbit build file after cleanup retries."
            }
        }
    }
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('Orbit-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $work)
try {
    $classes = Join-Path $work 'main'
    $tests = Join-Path $work 'tests'
    $inputDir = Join-Path $work 'input'
    $testHome = Join-Path $work 'test data'
    $runtime = Join-Path $work 'runtime'
    $images = Join-Path $work 'images'
    $icon = Join-Path $work 'Orbit.ico'
    foreach ($dir in $classes, $tests, $inputDir, $testHome, $images) { [void][IO.Directory]::CreateDirectory($dir) }
    $sources = @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'src\orbit') -Recurse -Filter '*.java' -File | Sort-Object FullName)
    $testRoot = Join-Path $PSScriptRoot 'tests'
    $testFiles = @(Get-ChildItem -LiteralPath (Join-Path $testRoot 'orbit') -Recurse -Filter '*.java' -File | Sort-Object FullName)
    if ($sources.Count -eq 0 -or $testFiles.Count -eq 0) { throw 'Missing Java sources or tests.' }
    $common = @('-encoding', 'UTF-8', '--release', '17', '-proc:none')
    Invoke-OrbitTool 'javac' ($common + @('-d', $classes) + $sources.FullName)
    Invoke-OrbitTool 'javac' ($common + @('-cp', $classes, '-d', $tests) + $testFiles.FullName)

    $headless = @('-Djava.awt.headless=true', '-Dfile.encoding=UTF-8', "-Duser.home=$testHome", "-Djava.io.tmpdir=$testHome")
    # Public metadata only. The signing key never enters the build or the image.
    Invoke-OrbitTool 'java' ($headless + @('-cp', "$classes;$tests", 'orbit.UpdateStamp', $classes, $version))
    $count = 0
    foreach ($file in $testFiles) {
        if ($file.Name -notlike '*Test.java' -or [IO.File]::ReadAllText($file.FullName) -notmatch '\bpublic\s+static\s+void\s+main\s*\(') { continue }
        $name = ($file.FullName.Substring($testRoot.Length + 1) -replace '\.java$', '') -replace '[\\/]', '.'
        Write-Host "Running $name"
        Invoke-OrbitTool 'java' ($headless + @('-ea', '-cp', "$classes;$tests", $name))
        $count++
    }
    if ($count -eq 0) { throw 'No standalone test mains were found.' }

    if ($env:ORBIT_GUI_TEST -eq '1') {
        Invoke-OrbitTool 'java' @('-ea', '-Dfile.encoding=UTF-8', "-Duser.home=$testHome", "-Djava.io.tmpdir=$testHome", '-cp', "$classes;$tests", 'orbit.DesktopSmoke')
    }
    Invoke-OrbitTool 'java' ($headless + @('-cp', $classes, 'orbit.Orbit', '--icon', $icon))
    if (-not [IO.File]::Exists($icon) -or (Get-Item -LiteralPath $icon).Length -lt 22) { throw 'Missing generated Orbit.ico.' }
    $jar = Join-Path $inputDir 'Orbit.jar'
    Invoke-OrbitTool 'jar' @('--create', '--file', $jar, '--main-class', 'orbit.Orbit', '-C', $classes, '.')

    # Retain international formatting, TLS and platform providers when present.
    $modules = @('java.base', 'java.desktop', 'java.management', 'jdk.management', 'java.xml', 'java.net.http', 'jdk.unsupported', 'jdk.localedata')
    $jmods = Join-Path $Jdk 'jmods'
    foreach ($optional in 'jdk.crypto.ec', 'jdk.crypto.mscapi', 'jdk.charsets') {
        if ([IO.File]::Exists((Join-Path $jmods "$optional.jmod"))) { $modules += $optional }
    }
    Invoke-OrbitTool 'jlink' @('--add-modules', ($modules -join ','), '--output', $runtime,
                               '--no-header-files', '--no-man-pages', '--strip-debug')
    Invoke-OrbitTool 'jpackage' @('--type', 'app-image', '--name', 'Orbit', '--app-version', $version,
                                  '--dest', $images, '--input', $inputDir, '--main-jar', 'Orbit.jar',
                                  '--main-class', 'orbit.Orbit', '--runtime-image', $runtime, '--icon', $icon,
                                  '--vendor', 'Orbit', '--java-options', '-Dfile.encoding=UTF-8')

    # Smoke-test a fresh extraction in a different location, including paths with spaces.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = Join-Path $work 'Orbit-Windows.zip'
    [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $images 'Orbit'), $zip, [IO.Compression.CompressionLevel]::Optimal, $true)
    $unpacked = Join-Path $work 'extracted image'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $unpacked)
    Test-OrbitImage (Join-Path $unpacked 'Orbit') (Join-Path $work 'native test')

    # Do not replace a working archive until its successor passes every check.
    $dist = Join-Path $root 'dist'
    [void][IO.Directory]::CreateDirectory($dist)
    $target = Join-Path $dist 'Orbit-Windows.zip'
    $stage = Join-Path $dist ('.win-' + [Guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $stage)
    try {
        $candidate = Join-Path $stage 'checked.zip'
        [IO.File]::Copy($zip, $candidate)
        if ([IO.File]::Exists($target)) {
            [IO.File]::Replace($candidate, $target, (Join-Path $stage 'old.zip'))
        } else { [IO.File]::Move($candidate, $target) }
    } finally { Remove-OrbitBuildDirectory $stage }
    Write-Host "Orbit $version - $count test programs and packaged self-test passed."
    Write-Host "dist/Orbit-Windows.zip  SHA256 $((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash)"
} finally {
    Remove-OrbitBuildDirectory $work
}
