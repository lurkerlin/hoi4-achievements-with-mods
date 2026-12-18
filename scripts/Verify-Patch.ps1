<#
.SYNOPSIS
  Byte-level verification that hoi4.exe differs from hoi4.exe.backup by exactly
  the expected single byte (0x85 -> 0x31).

.DESCRIPTION
  Uses the native fc.exe /b diff (fast, no full-file memory load). Exits 0 when
  exactly one byte changed and it is the expected one, 1 when not patched or the
  diff is unexpected, 2 on tooling errors.

.PARAMETER GameDir
  Game folder containing hoi4.exe. Auto-detected from Steam libraries if omitted.

.PARAMETER Language
  Output language: en or zh. Defaults to the Windows UI language.
#>
[CmdletBinding()]
param(
    [string]$GameDir,
    [ValidateSet('en', 'zh')]
    [string]$Language
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')
if ($Language) { Set-Hoi4Language $Language | Out-Null }

$script:Hoi4Strings['verify.backupNotFound'] = @{
    en = 'Backup not found: {0}. Run Patch-Hoi4.ps1 -Action patch first.'
    zh = '未找到备份：{0}。请先运行 Patch-Hoi4.ps1 -Action patch。'
}
$script:Hoi4Strings['verify.notUsable'] = @{
    en = 'Cannot verify: {0}. Run Patch-Hoi4.ps1 -Action patch to rebuild the backup.'
    zh = '无法验证：{0}。运行 Patch-Hoi4.ps1 -Action patch 重建备份。'
}
$script:Hoi4Strings['verify.notPatched'] = @{
    en = 'NOT PATCHED: backup and hoi4.exe are identical.'
    zh = '未打补丁：备份与 hoi4.exe 完全相同。'
}
$script:Hoi4Strings['verify.ok'] = @{
    en = 'OK: exactly 1 byte changed (0x85 -> 0x31) at 0x{0:X}.'
    zh = '验证通过：恰好 1 字节变化（0x85 -> 0x31），偏移 0x{0:X}。'
}
$script:Hoi4Strings['verify.unexpected'] = @{
    en = 'Unexpected patch state: {0} differing byte(s).{1}'
    zh = '补丁状态异常：{0} 个字节不同。{1}'
}

$dir = Find-Hoi4Dir -Hint $GameDir
$exe = Join-Path $dir 'hoi4.exe'
$bak = "$exe.backup"

$bakState = Get-Hoi4BackupState -ExePath $exe
if (-not $bakState.Exists) {
    Write-Error (Get-Hoi4Text 'verify.backupNotFound' @($bak))
    exit 1
}
if (-not $bakState.Usable) {
    Write-Error (Get-Hoi4Text 'verify.notUsable' @($bakState.Reason))
    exit 1
}

$fc = Join-Path $env:SystemRoot 'System32\fc.exe'
$lines = @(& $fc /b $bak $exe 2>&1)
$code = $LASTEXITCODE

if ($code -eq 0) {
    Write-Host (Get-Hoi4Text 'verify.notPatched') -ForegroundColor Yellow
    exit 1
}
if ($code -ne 1) {
    Write-Error "fc failed (exit $code): $($lines -join ' ')"
    exit 2
}

$diffs = @()
foreach ($ln in $lines) {
    $s = [string]$ln
    if ($s -match '^\s*([0-9A-Fa-f]+):\s+([0-9A-Fa-f]{2})\s+([0-9A-Fa-f]{2})\s*$') {
        $diffs += [pscustomobject]@{
            Offset = [Convert]::ToInt64($matches[1], 16)
            Old    = [Convert]::ToByte($matches[2], 16)
            New    = [Convert]::ToByte($matches[3], 16)
        }
    }
}

if ($diffs.Count -eq 1 -and $diffs[0].Old -eq 0x85 -and $diffs[0].New -eq 0x31) {
    Write-Host (Get-Hoi4Text 'verify.ok' @($diffs[0].Offset)) -ForegroundColor Green
    exit 0
}

$sample = ($diffs | Select-Object -First 5 | ForEach-Object { "0x{0:X}: {1:X2}->{2:X2}" -f $_.Offset, $_.Old, $_.New }) -join ', '
$suffix = if ($sample) { " First: $sample" } else { '' }
Write-Error (Get-Hoi4Text 'verify.unexpected' @($diffs.Count, $suffix))
exit 1
