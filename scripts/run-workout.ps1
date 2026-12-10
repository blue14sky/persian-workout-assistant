# FITO local preview for Windows - no Docker or PostgreSQL.
# Prerequisites: Git for Windows and Python 3.10+ (Python launcher "py" is preferred).
# Local artifacts are kept in .fito-local beside the scripts folder.
# If scripts is inside an existing repository, that repository is reused.
# Otherwise the project is cloned into a sibling persian-workout-assistant folder.
# Uses Django development server + isolated local SQLite DB. Never connects to production DB.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$RepoUrl = 'https://github.com/blue14sky/persian-workout-assistant.git'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
if (Test-Path -LiteralPath (Join-Path $ProjectRoot '.git')) {
    $RepoDir = $ProjectRoot
} else {
    $RepoDir = Join-Path $ProjectRoot 'persian-workout-assistant'
}
$LocalDir = Join-Path $ProjectRoot '.fito-local'
$VenvDir = Join-Path $LocalDir '.venv'
$VenvPython = Join-Path $VenvDir 'Scripts\python.exe'
$SettingsPath = Join-Path $LocalDir 'fito_local_settings.py'
$SqlitePath = Join-Path $LocalDir 'fito.sqlite3'
$Port = 8765
$BaseUrl = "http://127.0.0.1:$Port"
$LogPath = Join-Path $LocalDir 'launcher.log'
$ServerOut = Join-Path $LocalDir 'server.stdout.log'
$ServerErr = Join-Path $LocalDir 'server.stderr.log'
$ServerPid = Join-Path $LocalDir 'server.pid'

New-Item -ItemType Directory -Force -Path $LocalDir | Out-Null
Start-Transcript -Path $LogPath -Append -ErrorAction SilentlyContinue | Out-Null

function Run {
    param([string] $Executable, [string[]] $Arguments)
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Executable $($Arguments -join ' ') failed with exit code $LASTEXITCODE."
    }
}

function Find-Python {
    # Windows PowerShell 5.1 can turn native stderr into a terminating error.
    # Avoid Python -c quoting entirely; use --version to discover a working interpreter.
    $candidates = @(
        @{ Command = 'py'; Args = @('-3.12') },
        @{ Command = 'py'; Args = @('-3') },
        @{ Command = 'python'; Args = @() },
        @{ Command = 'python3'; Args = @() }
    )
    foreach ($candidate in $candidates) {
        if (-not (Get-Command $candidate.Command -ErrorAction SilentlyContinue)) { continue }
        $previousPreference = $ErrorActionPreference
        $versionOutput = ''
        $exitCode = 1
        try {
            $ErrorActionPreference = 'Continue'
            $interpreterArgs = [string[]]$candidate.Args
            $versionOutput = (& $candidate.Command @interpreterArgs --version 2>&1 | Out-String)
            $exitCode = $LASTEXITCODE
        }
        catch { continue }
        finally { $ErrorActionPreference = $previousPreference }
        if ($exitCode -ne 0) { continue }
        $match = [regex]::Match($versionOutput, 'Python\s+(\d+)\.(\d+)(?:\.\d+)?')
        if (-not $match.Success) { continue }
        $major = [int]$match.Groups[1].Value
        $minor = [int]$match.Groups[2].Value
        if ($major -eq 3 -and $minor -ge 10) { return $candidate }
    }
    throw 'Python 3.10+ not found. Install Python from https://www.python.org/downloads/windows/ (enable Add Python to PATH).'
}

function Check-ExistingServer {
    try {
        $response = Invoke-WebRequest -Uri "$BaseUrl/health/" -UseBasicParsing -TimeoutSec 2
        if ($response.StatusCode -eq 200 -and $response.Content -match '"status"\s*:\s*"ok"') {
            return $true
        }
    } catch {}
    return $false
}

try {
    Write-Host "`n=== FITO Local Preview (No Docker) ===" -ForegroundColor Cyan

    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw 'Git not found. Install Git for Windows from https://git-scm.com/downloads/win.'
    }
    $python = Find-Python
    Write-Host "Python found: $($python.Command) $($python.Args -join ' ')" -ForegroundColor Green

    Write-Host '[1/5] Clone or synchronize Git main...' -ForegroundColor Cyan
    if (-not (Test-Path -LiteralPath $RepoDir)) {
        Run 'git' @('clone', '--branch', 'main', '--single-branch', $RepoUrl, $RepoDir)
    } else {
        if (-not (Test-Path -LiteralPath (Join-Path $RepoDir '.git'))) {
            throw "Existing folder is not a Git repository: $RepoDir"
        }
        $branch = & git -C $RepoDir branch --show-current
        if ($LASTEXITCODE -ne 0 -or ([string]$branch).Trim() -ne 'main') {
            throw "Repo is not on main. Current branch: $branch"
        }
        $origin = & git -C $RepoDir remote get-url origin
        if ($LASTEXITCODE -ne 0 -or
            -not (([string]$origin) -match '(^https://github\.com/blue14sky/persian-workout-assistant(\.git)?/?$|^git@github\.com:blue14sky/persian-workout-assistant(\.git)?$)')) {
            throw "Unexpected Git origin: $origin"
        }
        $modified = & git -C $RepoDir status --porcelain --untracked-files=no
        if ($LASTEXITCODE -ne 0 -or $modified) {
            throw 'Local edits detected. Commit or stash manually; this script never overwrites your work.'
        }
        Run 'git' @('-C', $RepoDir, 'fetch', 'origin', 'main')
        Run 'git' @('-C', $RepoDir, 'merge', '--ff-only', 'origin/main')
    }

    Write-Host '[2/5] Prepare isolated Python environment...' -ForegroundColor Cyan
    if (-not (Test-Path -LiteralPath $VenvPython)) {
        Run $python.Command (@($python.Args) + @('-m', 'venv', $VenvDir))
    }
    # For local preview, install only cross-platform packages. Gunicorn is Linux-only.
    Run $VenvPython @('-m', 'pip', 'install', '--disable-pip-version-check',
        'Django>=5.2,<5.3', 'whitenoise>=6.9,<7')

    Write-Host '[3/5] Configure SQLite (local only)...' -ForegroundColor Cyan
    # This file lives OUTSIDE the Git repo and overrides the PostgreSQL settings.
    # Python's UTF-8 read handles non-ASCII Windows folders.
    $settings = @'
import os
from pathlib import Path
from config.settings import *

DEBUG = True
ALLOWED_HOSTS = ["127.0.0.1", "localhost"]
CSRF_TRUSTED_ORIGINS = ["http://127.0.0.1:8765", "http://localhost:8765"]
DATABASES = {
    "default": {
        "ENGINE": "django.db.backends.sqlite3",
        "NAME": Path(__file__).resolve().parent / "fito.sqlite3",
    }
}
STATICFILES_STORAGE = "django.contrib.staticfiles.storage.StaticFilesStorage"
STORAGES = {
    "staticfiles": {
        "BACKEND": "django.contrib.staticfiles.storage.StaticFilesStorage"
    }
}
'@
    # UTF8 without BOM keeps the file compatible with Python on Windows.
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($SettingsPath, $settings, $utf8)
    $env:DJANGO_SETTINGS_MODULE = 'fito_local_settings'
    $env:PYTHONPATH = "$LocalDir;$RepoDir"
    $env:DJANGO_SECRET_KEY = 'local-preview-only-not-for-production'
    $env:DJANGO_DEBUG = 'true'
    $env:POSTGRES_PASSWORD = ''

    Push-Location $RepoDir
    try {
        Run $VenvPython @('manage.py', 'check')
        Run $VenvPython @('manage.py', 'migrate', '--noinput')
    } finally { Pop-Location }

    Write-Host '[4/5] Start Django web server...' -ForegroundColor Cyan
    if (Check-ExistingServer) {
        Write-Host "An existing Fito server is responding at $BaseUrl. Restart it manually if Git files changed." -ForegroundColor Yellow
    } else {
        # Refuse to hijack a busy port.
        $listener = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
        if ($listener) { throw "Port $Port is already in use by another program." }
        $proc = Start-Process -FilePath $VenvPython `
            -ArgumentList @('manage.py', 'runserver', "127.0.0.1:$Port", '--noreload') `
            -WorkingDirectory $RepoDir -PassThru `
            -RedirectStandardOutput $ServerOut -RedirectStandardError $ServerErr
        [System.IO.File]::WriteAllText($ServerPid, [string]$proc.Id)
        $ready = $false
        for ($i = 0; $i -lt 30; $i++) {
            if (Check-ExistingServer) { $ready = $true; break }
            Start-Sleep -Seconds 1
            $proc.Refresh()
            if ($proc.HasExited) { break }
        }
        if (-not $ready) {
            if (Test-Path $ServerErr) { Get-Content $ServerErr -Tail 35 }
            throw "Django did not start. Check $ServerErr"
        }
    }

    Write-Host '[5/5] Open browser...' -ForegroundColor Cyan
    Start-Process "$BaseUrl/profile/"
    Write-Host "`nSUCCESS" -ForegroundColor Green
    Write-Host "Homepage: $BaseUrl/"
    Write-Host "Profile:  $BaseUrl/profile/"
    Write-Host "SQLite database: $SqlitePath"
    Write-Host "Server keeps running after this launcher window closes."
    Write-Host 'To stop it: use Task Manager to end the python.exe process listed in .fito-local\server.pid.'
    exit 0
}
catch {
    Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Launcher log: $LogPath"
    exit 1
}
finally {
    Stop-Transcript -ErrorAction SilentlyContinue | Out-Null
}
