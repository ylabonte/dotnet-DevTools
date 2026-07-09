# Based on https://janjones.me/posts/clickonce-installer-build-publish-github/.

[CmdletBinding(PositionalBinding=$false)]
param (
    [switch]$OnlyBuild=$false
)

$appName = "WindowsEnvLoader"
$projDir = "WindowsEnvLoader"

Set-StrictMode -version 2.0
$ErrorActionPreference = "Stop"

Write-Output "Working directory: $pwd"

# Find MSBuild.
$msBuildPath = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" `
    -latest -requires Microsoft.Component.MSBuild -find MSBuild\**\Bin\MSBuild.exe `
    -prerelease | select-object -first 1
Write-Output "MSBuild: $((Get-Command $msBuildPath).Path)"

# Load current Git tag.
$tag = $(git describe --tags)
Write-Output "Tag: $tag"

# Parse tag into a three-number version.
$version = $tag.Split('-')[1].TrimStart('v')
$version = "$version.0"
Write-Output "Version: $version"

# Clean output directory.
$publishDir = "bin/publish"
$outDir = "$projDir/$publishDir"
if (Test-Path $outDir) {
    Remove-Item -Path $outDir -Recurse
}

# Publish the application.
Push-Location $projDir
try {
    Write-Output "Restoring:"
    dotnet restore -r win-x64
    Write-Output "Publishing:"
    $msBuildVerbosityArg = "/v:m"
    if ($env:CI) {
        $msBuildVerbosityArg = ""
    }
    & $msBuildPath /target:publish /p:PublishProfile=ClickOnceProfile `
        /p:ApplicationVersion=$version /p:Configuration=Release `
        /p:PublishDir=$publishDir /p:PublishUrl=$publishDir `
        $msBuildVerbosityArg
    if ($LASTEXITCODE -ne 0) {
        throw "MSBuild publish failed with exit code $LASTEXITCODE."
    }

    # Measure publish size.
    $publishSize = (Get-ChildItem -Path "$publishDir/Application Files" -Recurse |
        Measure-Object -Property Length -Sum).Sum / 1Mb
    Write-Output ("Published size: {0:N2} MB" -f $publishSize)
}
finally {
    Pop-Location
}

if ($OnlyBuild) {
    Write-Output "Build finished."
    exit
}

# Clone `gh-pages` branch.
$ghPagesDir = "gh-pages"
if (-Not (Test-Path $ghPagesDir)) {
    git clone $(git config --get remote.origin.url) -b gh-pages `
        --depth 1 --single-branch $ghPagesDir
}

Push-Location $ghPagesDir
try {
    # Remove previous application files.
    Write-Output "Removing previous files..."
    if (Test-Path "$appName") {
        Remove-Item -Path "$appName" -Recurse
    }

    # Copy ONLY the ClickOnce deployment artifacts (setup bootstrapper, deployment
    # manifest and the versioned "Application Files" folder). This avoids leaking
    # the raw publish output (bare assemblies, .pdb, deps.json, ...) that MSBuild
    # also drops next to them when PublishDir is overridden.
    Write-Output "Copying new files..."
    $srcDir = "../$outDir"
    $dstDir = ".\$appName"
    New-Item -ItemType Directory -Path $dstDir | Out-Null
    Copy-Item -Path "$srcDir/setup.exe" -Destination $dstDir
    Copy-Item -Path "$srcDir/$appName.application" -Destination $dstDir
    Copy-Item -Path "$srcDir/Application Files" -Destination $dstDir -Recurse

    # Emit a small landing page so browsing /WindowsEnvLoader/ works instead of
    # returning 404. ClickOnce clients don't need it, but humans do.
    Write-Output "Writing landing page..."
    $installUrl   = "https://ylabonte.github.io/dotnet-DevTools/$appName/"
    $repoUrl      = "https://github.com/ylabonte/dotnet-DevTools"
    $releaseTag   = $tag
    $releaseUrl   = "$repoUrl/releases/tag/$releaseTag"
    $publishedUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm 'UTC'")
    $landingPage  = @"
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>$appName $version</title>
  <style>
    :root { color-scheme: light dark; }
    body {
      font: 16px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif;
      max-width: 42rem; margin: 3rem auto; padding: 0 1.25rem;
    }
    h1 { margin-bottom: .25rem; }
    .meta { color: #888; font-size: .9rem; margin-bottom: 2rem; }
    .cta {
      display: inline-block; padding: .75rem 1.5rem; margin: .25rem .5rem .25rem 0;
      background: #0969da; color: #fff; text-decoration: none; border-radius: 6px;
      font-weight: 600;
    }
    .cta.secondary { background: transparent; color: inherit; border: 1px solid currentColor; }
    code {
      background: rgba(127,127,127,.15); padding: .1rem .35rem; border-radius: 4px;
      font-size: .95em;
    }
    footer { margin-top: 3rem; font-size: .85rem; color: #888; }
    footer a { color: inherit; }
  </style>
</head>
<body>
  <h1>$appName</h1>
  <p class="meta">ClickOnce deployment &middot; version <strong>$version</strong> &middot; published $publishedUtc</p>

  <p>
    <a class="cta" href="setup.exe">Install / update</a>
    <a class="cta secondary" href="$appName.application">Launch via ClickOnce</a>
  </p>

  <h2>What is this?</h2>
  <p>
    $appName is a small Windows utility for managing user environment variables.
    This page is the auto-update endpoint of its ClickOnce deployment. Installed
    clients call back to <code>$installUrl</code> to check for new versions.
  </p>

  <h2>Manual install</h2>
  <ol>
    <li>Download <a href="setup.exe">setup.exe</a>.</li>
    <li>Run it. Windows SmartScreen may warn about an unsigned publisher &mdash; choose &ldquo;More info&rdquo; &rarr; &ldquo;Run anyway&rdquo;.</li>
    <li>The app installs per-user; future updates are applied automatically on launch.</li>
  </ol>

  <footer>
    <a href="$releaseUrl">Release notes</a> &middot;
    <a href="$repoUrl">Source on GitHub</a>
  </footer>
</body>
</html>
"@
    Set-Content -LiteralPath "$dstDir/index.html" -Value $landingPage -Encoding UTF8

    # Ensure the Pages root has an index too, so /dotnet-DevTools/ doesn't 404.
    if (-Not (Test-Path "index.html")) {
        Write-Output "Writing root index.html..."
        $rootPage = @"
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>dotnet-DevTools</title>
  <style>
    :root { color-scheme: light dark; }
    body {
      font: 16px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif;
      max-width: 42rem; margin: 3rem auto; padding: 0 1.25rem;
    }
    h1 { margin-bottom: .25rem; }
    .meta { color: #888; font-size: .9rem; margin-bottom: 2rem; }
    ul { padding-left: 1.25rem; }
    footer { margin-top: 3rem; font-size: .85rem; color: #888; }
    footer a { color: inherit; }
  </style>
</head>
<body>
  <h1>dotnet-DevTools</h1>
  <p class="meta">ClickOnce deployment hub for personal .NET dev tools.</p>

  <h2>Available tools</h2>
  <ul>
    <li><a href="./$appName/">$appName</a> &mdash; manage user environment variables on Windows.</li>
  </ul>

  <footer>
    <a href="https://github.com/ylabonte/dotnet-DevTools">Source on GitHub</a>
  </footer>
</body>
</html>
"@
        Set-Content -LiteralPath "index.html" -Value $rootPage -Encoding UTF8
    }

    # Stage and commit.
    Write-Output "Staging..."
    git add -A
    # Nothing changed? Skip the commit/push to keep the branch history clean.
    git diff --cached --quiet
    if ($LASTEXITCODE -eq 0) {
        Write-Output "No changes to publish."
    } else {
        Write-Output "Committing..."
        git commit -m "Update to $appName v$version"
        Write-Output "Pushing..."
        git push
    }
} finally {
    Pop-Location
}