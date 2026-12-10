# EMBER for Windows: set up or repair the Windows boot of an EMBER machine in one go.
#
#   irm https://tjabo.dev/win.ps1 | iex
#
# Runs the repo's install\firstlogon.ps1 again (bloat removal, Discord, Riot Client, EMBER tuning and
# look, Clipper; all safe to repeat) and then does what that script leaves to you: the Windows password,
# the clip share login and the AMD Adrenalin driver. Nothing personal lives in this file: the clip share
# and its account are read from the repo copy that the install stick put on the machine.
& {
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
$Self = 'https://tjabo.dev/win.ps1'

$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'This needs admin rights: opening an elevated PowerShell window (click Yes).'
    Start-Process powershell.exe -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-Command', "irm $Self | iex"
    return
}

function Step($msg) { Write-Host "`n=== $msg" -ForegroundColor DarkYellow }
function Plain($secure) {
    $p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p) }
}

Step 'Finding the EMBER repo'
$Root = "$env:USERPROFILE\magi-windows"
if (-not (Test-Path "$Root\install\firstlogon.ps1")) {
    $src = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root 'magi-windows' } |
        Where-Object { Test-Path "$_\install\firstlogon.ps1" } | Select-Object -First 1
    if (-not $src) {
        Write-Host "  No magi-windows repo in $Root, C:\magi-windows or on a plugged-in stick." -ForegroundColor Red
        Write-Host '  Plug in the install stick (it has a copy) and run this again.'
        return
    }
    Write-Host "  copying $src -> $Root"
    robocopy $src $Root /E /NFL /NDL /NJH /NJS /NP | Out-Null
}
Write-Host "  $Root"
$first = Get-Content -Raw "$Root\install\firstlogon.ps1"
$share = if ($first -match "\`$ClipShare\s*=\s*'([^']+)'") { $Matches[1] }
$shareHost = if ($first -match 'cmdkey /add:(\S+)') { $Matches[1] }
$shareUser = if ($first -match 'cmdkey /add:\S+ /user:(\S+)') { $Matches[1] }

# Questions first, so everything after this runs without you.
Step 'Windows password'
$pw1 = Read-Host -AsSecureString "  New password for $env:USERNAME (Enter = leave it as it is)"
if ($pw1.Length -gt 0) {
    $pw2 = Read-Host -AsSecureString '  Same password again'
    if ((Plain $pw1) -ceq (Plain $pw2)) {
        try { Set-LocalUser -Name $env:USERNAME -Password $pw1 -ErrorAction Stop; Write-Host '  password set' }
        catch { Write-Host "  could not set it: $_" -ForegroundColor Red }
    } else { Write-Host '  they did not match, password left as it was (Settings > Accounts > Sign-in options)' -ForegroundColor Red }
}

if ($share -and $shareHost -and $shareUser) {
    # The share lives on the server ($shareHost), not on another PC. $shareUser is only the Samba
    # account's name there, so nothing else has to be switched on.
    Step "Clip share login: $share (on the server $shareHost, Samba account '$shareUser')"
    $tcp = New-Object Net.Sockets.TcpClient
    $up = $false
    try { $up = $tcp.ConnectAsync($shareHost, 445).Wait(3000) } catch { } finally { $tcp.Close() }
    if (-not $up) {
        Write-Host "  $shareHost does not answer right now, skipping. Run this again later or: cmdkey /add:$shareHost /user:$shareUser /pass" -ForegroundColor Red
    } else {
        $ok = $false
        for ($try = 1; $try -le 3 -and -not $ok; $try++) {
            $sp = Read-Host -AsSecureString "  Samba password for '$shareUser' on $shareHost (Enter = skip)"
            if ($sp.Length -eq 0) { Write-Host '  skipped'; break }
            cmdkey "/delete:$shareHost" 2>&1 | Out-Null
            cmdkey "/add:$shareHost" "/user:$shareUser" "/pass:$(Plain $sp)" | Out-Null
            net use $share /delete /y 2>&1 | Out-Null
            $ok = Test-Path $share
            if ($ok) { Write-Host '  saved, and the share opens' }
            else { Write-Host '  wrong password (the server answered but refused it)' -ForegroundColor Red }
        }
    }
} else {
    Write-Host '  (no clip share found in firstlogon.ps1, skipping its login)'
}

Step 'EMBER setup (install\firstlogon.ps1: bloat, Discord, Riot Client, tuning, look, Clipper)'
Write-Host '  This takes a while. You can leave it running.'
# Same script as the first logon, minus its closing "left for you" popup: this script does that part.
$body = $first -replace '(?s)Add-Type -AssemblyName PresentationFramework.*?\|\s*Out-Null', ''
& ([scriptblock]::Create($body))

Step 'AMD Adrenalin driver'
if (Test-Path "$env:ProgramFiles\AMD\CNext\CNext\RadeonSoftware.exe") {
    Write-Host '  already installed (AMD Software keeps itself up to date)'
} else {
    $ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
    $page = curl.exe -sL -m 30 -A $ua 'https://www.amd.com/en/support/download/drivers.html' | Out-String
    $url = [regex]::Matches($page, 'https://drivers\.amd\.com/drivers/installer/[^"''\s]+minimalsetup[^"''\s]+\.exe') |
        ForEach-Object Value | Select-Object -First 1
    if ($url) {
        $exe = Join-Path $env:TEMP ([IO.Path]::GetFileName($url))
        Write-Host "  downloading $([IO.Path]::GetFileName($url))"
        curl.exe -sL -m 600 -A $ua -e 'https://www.amd.com/' -o $exe $url
        if ((Test-Path $exe) -and (Get-Item $exe).Length -gt 1MB) {
            Write-Host '  starting the installer: it detects the card, then click Install (screens blink while it works)'
            Start-Process $exe
        } else { Write-Host '  download failed: get "Auto-Detect and Install" from amd.com/en/support/download/drivers.html' -ForegroundColor Red }
    } else {
        Write-Host '  could not find the download link: opening AMD''s driver page instead' -ForegroundColor Red
        Start-Process 'https://www.amd.com/en/support/download/drivers.html'
    }
}

Step 'Riot Client'
$riot = 'C:\Riot Games\Riot Client\RiotClientServices.exe'
if (Test-Path $riot) { Start-Process $riot; Write-Host '  opened: sign in and let Valorant download' }
else { Write-Host '  not installed (the winget step above failed): get it from playvalorant.com' -ForegroundColor Red }

Step 'Done'
Write-Host "  Logs: $Root\logs"
Write-Host '  Left: finish the AMD installer and the Riot sign-in, then reboot (HAGS and power settings need it).'
}
