# Installs Ciphwren DAV on Windows from its GitHub releases (the latest one), or updates it: downloads
# ciphwren-dav.exe, checks its checksum, puts it in %LOCALAPPDATA%\Programs\Ciphwren DAV with a Start menu
# shortcut, and starts it now and at every login. Nothing needs administrator rights. In PowerShell:
#
#   irm https://raw.githubusercontent.com/ciphwren/ciphwren-dav/master/get.ps1 | iex
#
# Options, set before that line in the same window (they apply to that one run):
#   $env:VERSION = "0.38.1"     a given version
#   $env:FORCE = "1"            install it again even when it's that version already
#   $env:SERVICE = "no"         don't start it at login (nor now): start it from the Start menu
#   $env:UNINSTALL = "1"        remove the program and its shortcuts (keeps your data)
# RELEASES (default: this repository's releases on GitHub) is where the files are downloaded from,
# VERSION's files being in RELEASES/download/vVERSION/.
#
# Run through iex, so it never calls exit (that would close the window): errors are thrown.

# All in a function that's only called at the end, so that nothing runs if the download of this
# script breaks off
function Install-CiphwrenDav {
    $ErrorActionPreference = 'Stop'
    # Invoke-WebRequest's progress bar makes downloads many times slower in Windows PowerShell
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    # The options are for this run only: $env: variables last as long as the window, and a later plain run
    # mustn't uninstall again or stay on a version
    $uninstallIt = $env:UNINSTALL -eq '1'
    $force = $env:FORCE -eq '1'
    $noAutostart = $env:SERVICE -eq 'no'
    $version = $env:VERSION
    Remove-Item Env:UNINSTALL, Env:FORCE, Env:SERVICE, Env:VERSION -ErrorAction SilentlyContinue

    $releases = if ($env:RELEASES) { $env:RELEASES.TrimEnd('/') } else { 'https://github.com/ciphwren/ciphwren-dav/releases' }
    $dir = Join-Path $env:LOCALAPPDATA 'Programs\Ciphwren DAV'
    $exe = Join-Path $dir 'ciphwren-dav.exe'
    $versionFile = Join-Path $dir 'VERSION'
    $startMenu = Join-Path ([Environment]::GetFolderPath('Programs')) 'Ciphwren DAV.lnk'
    $startup = Join-Path ([Environment]::GetFolderPath('Startup')) 'Ciphwren DAV.lnk'
    $url = 'http://localhost:37358/'
    $dataDir = if ($env:CIPHWREN_DATA_DIR) { $env:CIPHWREN_DATA_DIR } else { Join-Path $env:LOCALAPPDATA 'ciphwren\ciphwren-dav' }

    if ($uninstallIt) {
        Stop-CiphwrenDav $exe
        foreach ($file in @($startup, $startMenu)) {
            if (Test-Path -LiteralPath $file) {
                Remove-Item -LiteralPath $file -Force
                Write-Host "Removed $file"
            }
        }
        if (Test-Path -LiteralPath $dir) {
            Remove-Item -LiteralPath $dir -Recurse -Force
            Write-Host "Removed $dir"
        } else {
            Write-Host "Ciphwren DAV isn't installed in $dir"
        }
        Write-Host "Your accounts and cache are kept in $dataDir; delete that folder to remove them too."
        return
    }

    if (-not [Environment]::Is64BitOperatingSystem) {
        throw "There's no Ciphwren DAV program for 32-bit Windows"
    }

    if (-not $version) {
        # The latest release's page redirects to its tag (this needs no API, which has rate limits)
        $request = [Net.WebRequest]::Create("$releases/latest")
        $request.Method = 'HEAD'
        try {
            $response = $request.GetResponse()
        } catch {
            throw "Couldn't find the latest release at ${releases}: $($_.Exception.Message)"
        }
        $latest = $response.ResponseUri.AbsoluteUri
        $response.Close()
        if ($latest -notmatch '/tag/([^/]+)$') {
            throw "There's no release at $releases yet"
        }
        $version = $Matches[1]
    }
    $version = $version -replace '^v', ''
    if ($version -notmatch '^[A-Za-z0-9._-]+$') {
        throw "`"$version`" isn't a version"
    }

    if ((Test-Path -LiteralPath $exe) -and (Test-Path -LiteralPath $versionFile) -and -not $force -and
        (Get-Content -LiteralPath $versionFile -TotalCount 1) -eq $version) {
        Write-Host "Ciphwren DAV $version is installed already (`$env:FORCE = `"1`" installs it again)"
        return
    }

    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("ciphwren-dav-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        Write-Host "Downloading Ciphwren DAV $version (ciphwren-dav.exe)"
        $download = Join-Path $tmp 'ciphwren-dav.exe'
        $sums = Join-Path $tmp 'SHA256SUMS'
        try {
            Invoke-WebRequest -UseBasicParsing -Uri "$releases/download/v$version/ciphwren-dav.exe" -OutFile $download
        } catch {
            throw "Couldn't download ciphwren-dav.exe from ${releases}: $($_.Exception.Message)"
        }
        try {
            Invoke-WebRequest -UseBasicParsing -Uri "$releases/download/v$version/SHA256SUMS" -OutFile $sums
        } catch {
            throw "Couldn't download its checksums, SHA256SUMS: $($_.Exception.Message)"
        }
        $expected = Get-Content -LiteralPath $sums | ForEach-Object {
            $fields = $_ -split '\s+', 2
            if ($fields.Count -eq 2 -and $fields[1].TrimStart('*') -eq 'ciphwren-dav.exe') { $fields[0].ToLower() }
        } | Select-Object -First 1
        $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $download).Hash.ToLower()
        if (-not $expected -or $expected -ne $actual) {
            throw "The download doesn't match its checksum, it wasn't installed"
        }

        # A running copy keeps its file locked, and any other program on the port would make it fail
        Stop-CiphwrenDav $exe
        if (Test-Answers) {
            throw "Something already answers on $url (a ciphwren-dav started from another folder?); stop it and run this again"
        }

        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        Move-Item -LiteralPath $download -Destination $exe -Force
        Unblock-File -LiteralPath $exe
        Set-Content -LiteralPath $versionFile -Value $version
        Write-Host "Installed $exe"
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }

    New-Shortcut $startMenu $exe $dir
    if ($noAutostart) {
        if (Test-Path -LiteralPath $startup) {
            Remove-Item -LiteralPath $startup -Force
        }
        Write-Host ""
        Write-Host "Start it from the Start menu (Ciphwren DAV), then open $url to add your Ciphwren account."
        return
    }
    New-Shortcut $startup $exe $dir
    Start-Process -FilePath $exe -WorkingDirectory $dir
    Write-Host "Started it; it also starts at every login"
    $answered = $false
    for ($i = 0; $i -lt 30 -and -not $answered; $i++) {
        Start-Sleep -Seconds 1
        $answered = Test-Answers
    }
    Write-Host ""
    if ($answered) {
        Write-Host "Open $url to add your Ciphwren account, then set up your apps:"
        Write-Host "https://github.com/ciphwren/ciphwren-dav#setting-up-clients"
    } else {
        Write-Warning "It didn't answer on $url yet; see https://github.com/ciphwren/ciphwren-dav#debugging"
    }
    Write-Host "To update it later, run this installer again. To remove it: `$env:UNINSTALL = `"1`" before the same line."
}

# Stops the copies of this program that run (the one-file program runs as two processes)
function Stop-CiphwrenDav($exe) {
    $running = @(Get-Process -Name 'ciphwren-dav' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
    if ($running.Count -gt 0) {
        $running | Stop-Process -Force -ErrorAction SilentlyContinue
        $running | Wait-Process -Timeout 15 -ErrorAction SilentlyContinue
        Write-Host "Stopped the running Ciphwren DAV"
    }
}

# Whether something listens on its port (over http or, once it made its certificate, https)
function Test-Answers {
    foreach ($address in @('127.0.0.1', '::1')) {
        $client = New-Object Net.Sockets.TcpClient
        try {
            $client.Connect($address, 37358)
            return $true
        } catch {
        } finally {
            $client.Close()
        }
    }
    return $false
}

function New-Shortcut($path, $target, $workingDirectory) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null
    $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
    $shortcut.TargetPath = $target
    $shortcut.WorkingDirectory = $workingDirectory
    $shortcut.Description = 'Ciphwren DAV: CalDAV and CardDAV for your Ciphwren account'
    $shortcut.Save()
}

Install-CiphwrenDav
