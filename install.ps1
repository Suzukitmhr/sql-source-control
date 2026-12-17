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
        Invoke-Step 'Installing dependencies ...' { npm ci --no-audit --no-fund --loglevel=error }
        Invoke-Step 'Building ...' { npm run build --silent }
        Write-Host 'Packing ...'
        $tgz = npm pack --ignore-scripts --silent | Select-Object -Last 1
        if ($LASTEXITCODE -ne 0 -or -not $tgz) {
            Fail 'Packing failed. See the messages above.'
        }
        $tgz = Join-Path $tmp $tgz.Trim()
    }
    finally {
        Pop-Location
    }

    Invoke-Step 'Installing ssc globally ...' { npm install -g --no-audit --no-fund --loglevel=error $tgz }
}
finally {
    if (Test-Path $tmp) {
        Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    }
}

Write-Host ''
Write-Host "Installed: ssc $(ssc --version)" -ForegroundColor Green
