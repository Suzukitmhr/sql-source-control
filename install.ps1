# Install sql-source-control (ssc) from GitHub.
#
#   irm https://raw.githubusercontent.com/Suzukitmhr/sql-source-control/main/install.ps1 | iex
#
# The package is not published to npm. This script clones the repository into a
# temporary folder, builds it, packs it and installs the package globally.
#
# Environment variables:
#   SSC_REF   Branch or tag to install (default: main).
#   SSC_REPO  Repository URL to clone (default: the GitHub repository).

# Everything runs in a child scope, so that `irm | iex` does not leave the
# settings and functions below in the caller's session.
& {
    $ErrorActionPreference = 'Stop'

    $ref = if ($env:SSC_REF) { $env:SSC_REF } else { 'main' }
    $repo = if ($env:SSC_REPO) { $env:SSC_REPO } else { 'https://github.com/Suzukitmhr/sql-source-control.git' }

    function Fail($message) {
        Write-Host "ERROR: $message" -ForegroundColor Red
        # Do not use exit: it would close the window when run with `irm | iex`.
        throw $message
    }

    function Invoke-Step($description, [scriptblock]$command) {
        Write-Host $description
        & $command
        if ($LASTEXITCODE -ne 0) {
            Fail "$description failed. See the messages above."
        }
    }

    # On Windows, call the .cmd shims: npm.ps1 is blocked where the execution policy
    # does not allow scripts, even though `irm | iex` itself runs.
    $npm = if (Get-Command npm.cmd -ErrorAction SilentlyContinue) { 'npm.cmd' } else { 'npm' }
    # $env:OS works on Windows PowerShell 5.1 under StrictMode, unlike $IsWindows.
    $ssc = if ($env:OS -eq 'Windows_NT') { 'ssc.cmd' } else { 'ssc' }

    if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
        Fail 'Node.js is not installed. Install Node.js 18 or later first: https://nodejs.org/'
    }

    $major = [int]((node -v) -replace '^v(\d+).*', '$1')
    if ($major -lt 18) {
        Fail "Node.js 18 or later is required (found $(node -v))."
    }

    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Fail 'git is not installed: https://git-scm.com/'
    }

    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ssc-install-' + [guid]::NewGuid())

    try {
        Invoke-Step "Cloning $repo ($ref) ..." { git clone --quiet --depth 1 --branch $ref $repo $tmp }

        Push-Location $tmp
        try {
            Invoke-Step 'Installing dependencies ...' { & $npm ci --include=dev --no-audit --no-fund --loglevel=error }
            Invoke-Step 'Building ...' { & $npm run build --silent }
            $expected = (Get-Content -Raw (Join-Path $tmp 'package.json') | ConvertFrom-Json).version
            Write-Host 'Packing ...'
            $tgz = & $npm pack --ignore-scripts --silent | Select-Object -Last 1
            if ($LASTEXITCODE -ne 0 -or -not $tgz) {
                Fail 'Packing failed. See the messages above.'
            }
            $tgz = Join-Path $tmp $tgz.Trim()
        }
        finally {
            Pop-Location
        }

        Invoke-Step 'Installing ssc globally ...' { & $npm install -g --no-audit --no-fund --loglevel=error $tgz }
    }
    finally {
        if (Test-Path $tmp) {
            Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
        }
    }

    Write-Host ''
    $version = $null
    if (Get-Command $ssc -ErrorAction SilentlyContinue) {
        try { $version = & $ssc --version 2>$null } catch { $version = $null }
    }

    if (-not $version) {
        Write-Host "Installed ssc $expected, but ssc was not found on PATH. Open a new terminal and run: ssc --version" -ForegroundColor Yellow
    }
    elseif ("$version".Trim() -ne $expected) {
        Write-Host "Installed ssc $expected, but another ssc ($version) comes first on PATH: $((Get-Command $ssc).Source)" -ForegroundColor Yellow
    }
    else {
        Write-Host "Installed: ssc $version" -ForegroundColor Green
    }
}
