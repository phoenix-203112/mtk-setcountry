# MTK-SetCountry.ps1 (generic version)
# For any MediaTek Wi-Fi card served by the mtkwecx driver family
# (MT7921 / MT7922 / MT7925 / MT7927, incl. AMD RZ616 / RZ717 rebrands).
#
# What it does: freezes the driver's dynamic country decision and pins a
# static country, so the firmware regulatory (CLC) table of that country
# applies permanently - e.g. pin US to make 6 GHz visible where the
# dynamic decision kept voting CN (whose table has no 6 GHz at all).
#
# Usage:
#   MTK-SetCountry.ps1                interactive country menu (default US)
#   MTK-SetCountry.ps1 -Country JP    pin a specific 2-letter country
#   MTK-SetCountry.ps1 -Rollback      restore INF defaults (WW / 1 / 1 / 0)
#   MTK-SetCountry.ps1 -Status        read-only: print current values
#
# Idempotent. Before writing, the current registry key of each card is
# exported to a timestamped .reg backup next to this script.
# Note: driver updates re-apply INF defaults - just run this again.

param(
    [string]$Country,
    [switch]$Rollback,
    [switch]$Status
)

$ErrorActionPreference = 'Stop'

function Test-Admin {
    $p = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not $Status -and -not (Test-Admin)) {
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($Country) { $argList += " -Country $Country" }
    if ($Rollback) { $argList += ' -Rollback' }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
    exit
}

# ---- choose target country (write mode only) ----
if (-not $Rollback -and -not $Status) {
    if (-not $Country) {
        Write-Host 'Select target country (Enter = US):'
        Write-Host '  1) US   2) HK   3) JP   4) TW   5) CA   6) AU   7) GB   8) DE   9) other'
        $sel = Read-Host 'Choice'
        switch ($sel) {
            '2' { $Country = 'HK' }
            '3' { $Country = 'JP' }
            '4' { $Country = 'TW' }
            '5' { $Country = 'CA' }
            '6' { $Country = 'AU' }
            '7' { $Country = 'GB' }
            '8' { $Country = 'DE' }
            '9' { $Country = Read-Host 'Country code (2 letters)' }
            default { $Country = 'US' }
        }
    }
    if ($Country -notmatch '^[A-Za-z]{2}$') {
        Write-Host '[FAIL] Country must be a 2-letter code.'
        Read-Host 'Press Enter to exit'
        exit 1
    }
    $Country = $Country.ToUpper()
}

# ---- detect all mtkwecx-family cards ----
$classGuid = '{4d36e972-e325-11ce-bfc1-08002be10318}'
$classRoot = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$classGuid"
$cards = @()
foreach ($sub in Get-ChildItem $classRoot -ErrorAction SilentlyContinue) {
    $props = Get-ItemProperty $sub.PSPath -ErrorAction SilentlyContinue
    $desc = $props.DriverDesc
    if (-not $desc) { continue }
    $adapter = $null
    $drvFile = $null
    if ($props.NetCfgInstanceId) {
        $adapter = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { ('{' + $_.InterfaceGuid.ToString() + '}') -ieq $props.NetCfgInstanceId } | Select-Object -First 1
        if ($adapter) { $drvFile = $adapter.DriverFileName }
    }
    $isMtk = ($desc -match 'MT79') -or ($desc -like '*MediaTek*Wi-Fi*') -or ($desc -match 'RZ[67]') -or ($drvFile -like 'mtkwecx*')
    if ($isMtk) {
        $cards += [pscustomobject]@{ Instance = $sub.PSChildName; KeyPath = $sub.PSPath; Desc = $desc; Adapter = $adapter }
    }
}
if ($cards.Count -eq 0) {
    Write-Host '[FAIL] No MediaTek mtkwecx-family card found.'
    Read-Host 'Press Enter to exit'
    exit 1
}
foreach ($c in $cards) { Write-Host "Found: $($c.Desc)  (instance $($c.Instance))" }
Write-Host '============================================================'

$valueNames = 'CountryRegionString', 'DynamicCountryDecisionEn', 'CountryRoamingEn', 'SmartCountryDecisionEn', 'CountryDecisionNum'

# ---- status mode: read only ----
if ($Status) {
    foreach ($c in $cards) {
        $now = Get-ItemProperty $c.KeyPath
        Write-Host "-- $($c.Desc)"
        foreach ($n in $valueNames) { Write-Host ("  {0} = {1}" -f $n, $now.$n) }
    }
    $mtkoem = Join-Path $PSScriptRoot 'mtkoem.exe'
    if (Test-Path $mtkoem) {
        Write-Host 'mtkoem country now:'
        & $mtkoem country now | Select-Object -Last 2
    }
    Read-Host 'Press Enter to exit'
    exit 0
}

# ---- targets ----
if ($Rollback) {
    $targets = [ordered]@{ CountryRegionString = 'WW'; DynamicCountryDecisionEn = '1'; CountryRoamingEn = '1' }
    Write-Host 'Mode: ROLLBACK to INF defaults'
} else {
    $targets = [ordered]@{ CountryRegionString = $Country; DynamicCountryDecisionEn = '0'; CountryRoamingEn = '0' }
    Write-Host "Mode: pin static country = $Country"
}
$smartTarget = 0
$allOk = $true

foreach ($c in $cards) {
    Write-Host "-- $($c.Desc)"
    # backup
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backup = Join-Path $PSScriptRoot "MTK-reg-backup-$($c.Instance)-$stamp.reg"
    $native = "HKLM\SYSTEM\CurrentControlSet\Control\Class\$classGuid\$($c.Instance)"
    & reg.exe export $native $backup /y | Out-Null
    Write-Host "  Backup saved: $backup"

    # write
    $subPath = "SYSTEM\CurrentControlSet\Control\Class\$classGuid\$($c.Instance)"
    $rk = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($subPath, $true)
    foreach ($name in $targets.Keys) {
        $rk.SetValue($name, [string]$targets[$name], [Microsoft.Win32.RegistryValueKind]::String)
    }
    $rk.SetValue('SmartCountryDecisionEn', [int]$smartTarget, [Microsoft.Win32.RegistryValueKind]::DWord)
    $rk.Close()
    Write-Host '  Values written.'

    # restart adapter
    if ($c.Adapter) {
        Write-Host "  Restarting adapter [$($c.Adapter.Name)] - WiFi will drop for about 15 seconds..."
        Disable-NetAdapter -Name $c.Adapter.Name -Confirm:$false
        Start-Sleep -Seconds 5
        Enable-NetAdapter -Name $c.Adapter.Name -Confirm:$false
        Start-Sleep -Seconds 10
    } else {
        Write-Host '  [NOTE] Adapter not located; disable/enable this card manually once.'
    }

    # verify
    $now = Get-ItemProperty $c.KeyPath
    foreach ($name in $targets.Keys) {
        $v = $now.$name
        if ([string]$v -eq [string]$targets[$name]) { $mark = 'OK' } else { $allOk = $false; $mark = 'MISMATCH' }
        Write-Host ("  {0} = {1}  [{2}]" -f $name, $v, $mark)
    }
    $v = $now.SmartCountryDecisionEn
    if ([int]$v -eq $smartTarget) { $mark = 'OK' } else { $allOk = $false; $mark = 'MISMATCH' }
    Write-Host ("  {0} = {1}  [{2}]" -f 'SmartCountryDecisionEn', $v, $mark)
}

$mtkoem = Join-Path $PSScriptRoot 'mtkoem.exe'
if (Test-Path $mtkoem) {
    Write-Host 'mtkoem country now:'
    & $mtkoem country now | Select-Object -Last 2
}

Write-Host '============================================================'
if ($allOk) {
    if ($Rollback) {
        Write-Host 'DONE: INF defaults restored on all cards.'
    } else {
        Write-Host "DONE: country pinned to $Country on all cards. Open the WiFi list to check."
        Write-Host 'Note: 6 GHz availability follows the chosen country''s regulations (CN has none).'
    }
} else {
    Write-Host 'WARNING: some values were rewritten after reload. Send the output above back for diagnosis.'
}
Read-Host 'Press Enter to exit'
