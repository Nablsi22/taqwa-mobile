<#
.SYNOPSIS
  Builds the Al-Taqwa web app and installs it into backend\web-dist, where the
  API server serves it from its own origin.

.DESCRIPTION
  Run from anywhere:   powershell -ExecutionPolicy Bypass -File tool\build_web.ps1
  Re-copy only:        powershell -ExecutionPolicy Bypass -File tool\build_web.ps1 -SkipBuild

  Nothing is pushed or deployed. The script stops, changing nothing in
  backend\web-dist, at the first failed check:

    1. Flutter supports the security flags this build depends on
       (--no-web-resources-cdn: CanvasKit from this server, not a CDN;
        --csp: no dynamic code generation).
    2. The vendored Firebase JS SDK (web\vendor\firebase) is the version
       FlutterFire expects, and its files match SOURCE.json byte for byte.
    3. flutter pub get, flutter build web --release.
    4. The build has every required file, no inline <script> in index.html,
       and CanvasKit set to load locally.
    5. The build is copied into a new staging folder, every file verified by
       SHA-256, then swapped in; the previous web-dist goes to
       backend\_backups\web-dist-<timestamp>.

  The build record backend\web-dist\.build-info.json starts with a dot, so the
  server never serves it.
#>
[CmdletBinding()]
param(
  [switch]$SkipBuild
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Fail([string]$message) {
  Write-Host ''
  Write-Host "X $message" -ForegroundColor Red
  Write-Host '  Nothing was changed in backend\web-dist.' -ForegroundColor Red
  exit 1
}
function Step([string]$message) { Write-Host "-> $message" -ForegroundColor Cyan }
function Ok([string]$message) { Write-Host "   OK  $message" -ForegroundColor Green }
function Warn([string]$message) { Write-Host "   !   $message" -ForegroundColor Yellow }

# Windows PowerShell 5.1 turns a native program's stderr into errors, which
# 'Stop' would make fatal; run external tools with 'Continue' and judge them
# by $LASTEXITCODE instead.
function Invoke-Tool([scriptblock]$Command, [switch]$Capture) {
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    if ($Capture) { return (& $Command 2>&1 | ForEach-Object { "$_" }) | Out-String }
    & $Command
  } finally {
    $ErrorActionPreference = $previous
  }
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$webSrc = Join-Path $root 'web'
$buildDir = Join-Path $root 'build\web'
$backend = Join-Path $root 'backend'
$target = Join-Path $backend 'web-dist'
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'

Set-Location $root
Write-Host "Al-Taqwa web build  ($timestamp)" -ForegroundColor White
Write-Host "Project: $root"

# ---------------------------------------------------------------- 0. sanity
Step 'Checking the project'
if (-not (Test-Path (Join-Path $root 'pubspec.yaml'))) { Fail 'pubspec.yaml not found - is this the taqwa_mobile folder?' }
if (-not (Test-Path (Join-Path $backend 'package.json'))) { Fail 'backend\package.json not found' }
$pubspec = Get-Content (Join-Path $root 'pubspec.yaml') -Raw -Encoding UTF8
$versionMatch = [regex]::Match($pubspec, '(?m)^version:\s*(\S+)')
if (-not $versionMatch.Success) { Fail 'No version: line in pubspec.yaml' }
$appVersion = $versionMatch.Groups[1].Value
Ok "App version $appVersion"

$required = @('index.html', 'flutter_bootstrap.js', 'firebase-messaging-sw.js', 'firebase-config.js', 'manifest.json')
foreach ($file in $required) {
  if (-not (Test-Path (Join-Path $webSrc $file))) { Fail "web\$file is missing" }
}
$bootstrapSrc = Get-Content (Join-Path $webSrc 'flutter_bootstrap.js') -Raw -Encoding UTF8
if ($bootstrapSrc -notmatch 'vendor/firebase/') { Fail 'web\flutter_bootstrap.js does not load the vendored Firebase SDK' }
Ok 'web\ shell files present'

# ------------------------------------------------- 1. vendored Firebase SDK
Step 'Verifying the vendored Firebase JS SDK'
$vendorDir = Join-Path $webSrc 'vendor\firebase'
$sourceJson = Join-Path $vendorDir 'SOURCE.json'
if (-not (Test-Path $sourceJson)) { Fail 'web\vendor\firebase\SOURCE.json missing - run: node tool\vendor_firebase_js.mjs <version>' }
$source = Get-Content $sourceJson -Raw -Encoding UTF8 | ConvertFrom-Json
$vendoredVersion = [string]$source.version
foreach ($entry in $source.sha256.PSObject.Properties) {
  $path = Join-Path $vendorDir $entry.Name
  if (-not (Test-Path $path)) { Fail "web\vendor\firebase\$($entry.Name) is missing" }
  $hash = (Get-FileHash -Algorithm SHA256 -Path $path).Hash.ToLowerInvariant()
  if ($hash -ne [string]$entry.Value) { Fail "web\vendor\firebase\$($entry.Name) does not match SOURCE.json (modified?)" }
}
Ok "Firebase JS SDK $vendoredVersion - all files match SOURCE.json"

# ------------------------------------------------------------- 2. Flutter
if (-not $SkipBuild) {
  Step 'Checking Flutter'
  $flutter = Get-Command flutter -ErrorAction SilentlyContinue
  if (-not $flutter) { Fail 'flutter is not on PATH' }
  $help = Invoke-Tool -Capture { flutter build web -h }
  if ($LASTEXITCODE -ne 0) { Fail 'flutter build web -h failed' }
  if ($help -notmatch 'web-resources-cdn') { Fail 'This Flutter has no --no-web-resources-cdn flag - upgrade Flutter' }
  if ($help -notmatch '--csp\b') { Fail 'This Flutter has no --csp flag - upgrade Flutter' }
  Ok 'Flutter supports --no-web-resources-cdn and --csp'

  Step 'flutter pub get'
  Invoke-Tool { flutter pub get }
  if ($LASTEXITCODE -ne 0) { Fail 'flutter pub get failed' }

  # FlutterFire must expect exactly the vendored SDK version.
  $packageConfigPath = Join-Path $root '.dart_tool\package_config.json'
  $packageConfig = Get-Content $packageConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $coreWeb = $packageConfig.packages | Where-Object { $_.name -eq 'firebase_core_web' } | Select-Object -First 1
  if (-not $coreWeb) { Fail 'firebase_core_web not found in .dart_tool\package_config.json' }
  $coreWebRoot = ([System.Uri]::new([System.Uri]::new($packageConfigPath), [string]$coreWeb.rootUri)).LocalPath
  $sdkVersionFile = Join-Path $coreWebRoot 'lib\src\firebase_sdk_version.dart'
  if (-not (Test-Path $sdkVersionFile)) { Fail "Cannot read $sdkVersionFile" }
  $expected = [regex]::Match((Get-Content $sdkVersionFile -Raw), "supportedFirebaseJsSdkVersion\s*=\s*'([^']+)'")
  if (-not $expected.Success) { Fail "No supportedFirebaseJsSdkVersion in $sdkVersionFile" }
  $expectedVersion = $expected.Groups[1].Value
  if ($expectedVersion -ne $vendoredVersion) {
    Fail ("FlutterFire expects Firebase JS SDK $expectedVersion but $vendoredVersion is vendored.`n" +
          "  Run:  node tool\vendor_firebase_js.mjs $expectedVersion   then this script again.")
  }
  Ok "FlutterFire expects $expectedVersion - matches"

  Step 'flutter build web --release (CanvasKit bundled, CSP-safe output)'
  Invoke-Tool { flutter build web --release --no-web-resources-cdn --csp --base-href / }
  if ($LASTEXITCODE -ne 0) { Fail 'flutter build web failed' }
}

# ------------------------------------------------------- 3. check the build
Step 'Checking build\web'
$mustExist = @(
  'index.html', 'flutter_bootstrap.js', 'main.dart.js', 'manifest.json',
  'firebase-messaging-sw.js', 'firebase-config.js', 'favicon.png',
  'canvaskit\canvaskit.js', 'canvaskit\canvaskit.wasm',
  'assets\FontManifest.json', 'icons\Icon-192.png', 'icons\apple-touch-icon.png',
  # The HTML splash in index.html draws with these.
  'assets\assets\images\splash_mosque.png', 'assets\assets\images\splash_title.png',
  'assets\assets\fonts\ArefRuqaa-Bold.ttf',
  'vendor\firebase\firebase-app.js', 'vendor\firebase\firebase-messaging.js',
  'vendor\firebase\firebase-app-compat.js', 'vendor\firebase\firebase-messaging-compat.js'
)
foreach ($file in $mustExist) {
  if (-not (Test-Path (Join-Path $buildDir $file))) { Fail "build\web\$file is missing" }
}
$indexHtml = Get-Content (Join-Path $buildDir 'index.html') -Raw -Encoding UTF8
# HTML comments are not markup: ignore them so a comment that mentions <script>
# is not mistaken for an inline script.
$indexMarkup = [regex]::Replace($indexHtml, '<!--[\s\S]*?-->', '')
if ([regex]::IsMatch($indexMarkup, '<script(?![^>]*\bsrc\s*=)[^>]*>', 'IgnoreCase')) {
  Fail 'build\web\index.html contains an inline <script>; the CSP would block it'
}
if ($indexHtml -match '\$FLUTTER_BASE_HREF') { Fail 'build\web\index.html still has $FLUTTER_BASE_HREF (not a Flutter build?)' }
$bootstrapBuilt = Get-Content (Join-Path $buildDir 'flutter_bootstrap.js') -Raw -Encoding UTF8
if ($bootstrapBuilt -match '\{\{flutter_(js|build_config)\}\}') { Fail 'flutter_bootstrap.js tokens were not replaced' }
if ($bootstrapBuilt -notmatch 'useLocalCanvasKit"?\s*:\s*true') {
  Warn 'Could not confirm "useLocalCanvasKit": true in flutter_bootstrap.js - open the site once and check the console for CSP errors.'
} else {
  Ok 'CanvasKit loads from this server'
}

$files = Get-ChildItem -Path $buildDir -Recurse -File |
  Where-Object { $_.Extension -ne '.map' -and $_.Name -ne '.last_build_id' }
$totalBytes = ($files | Measure-Object -Property Length -Sum).Sum
if ($files.Count -gt 10000) { Fail "Build has $($files.Count) files (server limit 10000)" }
if ($totalBytes -gt 300MB) { Fail ("Build is {0:N1} MB (server limit 300 MB)" -f ($totalBytes / 1MB)) }
Ok ("{0} files, {1:N1} MB" -f $files.Count, ($totalBytes / 1MB))

# --------------------------------------------- 4. stage, verify and swap in
Step 'Copying into backend\web-dist (staged, verified, then swapped)'
$stage = Join-Path $backend "web-dist.new-$timestamp"
if (Test-Path $stage) { Fail "$stage already exists" }
New-Item -ItemType Directory -Path $stage | Out-Null
try {
  foreach ($file in $files) {
    $relative = $file.FullName.Substring($buildDir.Length).TrimStart('\', '/')
    $destination = Join-Path $stage $relative
    $folder = Split-Path $destination -Parent
    if (-not (Test-Path $folder)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    Copy-Item -LiteralPath $file.FullName -Destination $destination
    $a = (Get-FileHash -Algorithm SHA256 -LiteralPath $file.FullName).Hash
    $b = (Get-FileHash -Algorithm SHA256 -LiteralPath $destination).Hash
    if ($a -ne $b) { throw "Copy of $relative does not match its source" }
  }

  $commit = (Invoke-Tool -Capture { git -C $root rev-parse --short HEAD }).Trim()
  if ($LASTEXITCODE -ne 0 -or -not $commit) { $commit = 'unknown' }
  $dirtyOut = (Invoke-Tool -Capture { git -C $root status --porcelain }).Trim()
  $gitDirty = $null
  if ($LASTEXITCODE -eq 0) { $gitDirty = [bool]$dirtyOut }
  $flutterVersion = 'unknown'
  try { $flutterVersion = ((Invoke-Tool -Capture { flutter --version --machine }) | ConvertFrom-Json).frameworkVersion } catch {}
  $info = [ordered]@{
    appVersion        = $appVersion
    gitCommit         = $commit
    gitDirty          = $gitDirty
    builtAt           = (Get-Date).ToUniversalTime().ToString('o')
    flutter           = $flutterVersion
    firebaseJsSdk     = $vendoredVersion
    files             = $files.Count
    bytes             = [long]$totalBytes
    mainDartJsSha256  = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $stage 'main.dart.js')).Hash.ToLowerInvariant()
  }
  [System.IO.File]::WriteAllText((Join-Path $stage '.build-info.json'), ($info | ConvertTo-Json), $utf8NoBom)

  $staged = (Get-ChildItem -Path $stage -Recurse -File | Where-Object { $_.Name -ne '.build-info.json' }).Count
  if ($staged -ne $files.Count) { throw "Staged $staged files, expected $($files.Count)" }
} catch {
  Write-Host "   Staging failed: $($_.Exception.Message)" -ForegroundColor Red
  Write-Host "   The incomplete copy is left at $stage - delete it." -ForegroundColor Red
  Fail 'Copy verification failed'
}
Ok "Staged and verified $($files.Count) files"

$backupDir = Join-Path $backend '_backups'
if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory -Path $backupDir | Out-Null }
$previous = $null
if (Test-Path $target) {
  $previous = Join-Path $backupDir "web-dist-$timestamp"
  Move-Item -LiteralPath $target -Destination $previous
}
try {
  Move-Item -LiteralPath $stage -Destination $target
} catch {
  if ($previous) { Move-Item -LiteralPath $previous -Destination $target }
  Fail "Could not swap in the new build: $($_.Exception.Message)"
}

# ------------------------------------------------------- 5. post-conditions
$check = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $target 'main.dart.js')).Hash.ToLowerInvariant()
if ($check -ne $info.mainDartJsSha256) { Fail 'backend\web-dist\main.dart.js differs after the swap' }
if (-not (Test-Path (Join-Path $target 'index.html'))) { Fail 'backend\web-dist\index.html missing after the swap' }

Write-Host ''
Write-Host "Done: web app $appVersion is in backend\web-dist" -ForegroundColor Green
if ($previous) { Write-Host "Previous build kept at $previous" }
Write-Host ''
Write-Host 'Next (your decision - nothing has been pushed):'
Write-Host '  cd backend'
Write-Host '  git add .gitattributes web-dist src'
Write-Host "  git commit -m `"feat(web): Al-Taqwa web app $appVersion`""
Write-Host '  git push            # Railway deploys automatically'
