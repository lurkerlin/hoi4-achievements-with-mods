#Requires -Version 5.1
<#
.SYNOPSIS
  Click-to-patch GUI for HOI4 achievements with mods.

.DESCRIPTION
  Auto-detects the Steam install, reports game version / exe size / enabled mods,
  shows patch state, and patches or restores hoi4.exe with progress logging.
  Downloads universal-checksum-patcher on demand and verifies its SHA-256.

.PARAMETER SelfTest
  Print collected game info to stdout and exit (no window).

.PARAMETER RunAction
  Run one action headlessly (no window): patch or restore. Used for scripting
  and smoke tests.

.PARAMETER Language
  UI and log language: en or zh. Defaults to the Windows UI language.
#>
[CmdletBinding()]
param(
    [switch]$SelfTest,
    [ValidateSet('patch', 'restore')]
    [string]$RunAction,
    [ValidateSet('en', 'zh')]
    [string]$Language
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

. (Join-Path $PSScriptRoot 'Common.ps1')
if ($Language) { Set-Hoi4Language $Language | Out-Null }

$script:Hoi4Strings['gui.title'] = @{ en = 'HOI4 Achievements with Mods'; zh = 'HOI4 成就 + Mod 解锁' }
$script:Hoi4Strings['gui.groupInfo'] = @{ en = 'Game info'; zh = '游戏信息' }
$script:Hoi4Strings['gui.captionDir'] = @{ en = 'Game folder'; zh = '游戏目录' }
$script:Hoi4Strings['gui.captionVersion'] = @{ en = 'Game version'; zh = '游戏版本' }
$script:Hoi4Strings['gui.captionMods'] = @{ en = 'Enabled mods'; zh = '启用 Mod' }
$script:Hoi4Strings['gui.captionState'] = @{ en = 'Patch state'; zh = '补丁状态' }
$script:Hoi4Strings['gui.captionTool'] = @{ en = 'Tool / signatures'; zh = '工具 / 签名' }
$script:Hoi4Strings['gui.captionBackup'] = @{ en = 'Backup state'; zh = '备份状态' }
$script:Hoi4Strings['gui.btnPatch'] = @{ en = 'Patch'; zh = '打补丁' }
$script:Hoi4Strings['gui.btnRestore'] = @{ en = 'Restore'; zh = '还原原版' }
$script:Hoi4Strings['gui.btnRefresh'] = @{ en = 'Refresh'; zh = '刷新信息' }
$script:Hoi4Strings['gui.btnOpen'] = @{ en = 'Open game folder'; zh = '打开游戏目录' }
$script:Hoi4Strings['gui.groupLog'] = @{ en = 'Log'; zh = '执行日志' }
$script:Hoi4Strings['gui.ready'] = @{ en = 'Ready'; zh = '就绪' }
$script:Hoi4Strings['gui.unknown'] = @{ en = 'Unknown'; zh = '未知' }
$script:Hoi4Strings['gui.notDownloaded'] = @{ en = 'Not downloaded'; zh = '未下载' }
$script:Hoi4Strings['gui.cached'] = @{ en = '{0} (cached)'; zh = '{0}（已缓存）' }
$script:Hoi4Strings['gui.cannotInspect'] = @{ en = 'Cannot inspect: {0}'; zh = '无法检查：{0}' }
$script:Hoi4Strings['gui.running'] = @{ en = 'hoi4 is running. Close the game completely before continuing.'; zh = '检测到 hoi4 正在运行，请先完全退出游戏再操作。' }
$script:Hoi4Strings['gui.reusingPatcher'] = @{ en = 'Reusing verified patcher: {0}'; zh = '复用已校验的 patcher：{0}' }
$script:Hoi4Strings['gui.badPatcherHash'] = @{ en = 'Existing patcher hash mismatch; re-downloading.'; zh = '现有 patcher 哈希不匹配，重新下载。' }
$script:Hoi4Strings['gui.downloading'] = @{ en = 'Downloading: {0}'; zh = '下载：{0}' }
$script:Hoi4Strings['gui.downloadingPatcher'] = @{ en = 'Downloading patcher...'; zh = '正在下载 patcher…' }
$script:Hoi4Strings['gui.shaVerified'] = @{ en = 'SHA-256 verified: {0}'; zh = 'SHA-256 校验通过：{0}' }
$script:Hoi4Strings['gui.hashMismatchNext'] = @{ en = 'Hash mismatch ({0}); trying the next source.'; zh = '哈希不匹配（{0}），尝试下一个源。' }
$script:Hoi4Strings['gui.downloadFailed'] = @{ en = 'Download failed: {0}'; zh = '下载失败：{0}' }
$script:Hoi4Strings['gui.patcherUnavailable'] = @{ en = 'Could not obtain a verified patcher. Download it manually and place it in the game folder.'; zh = '无法获取校验通过的 patcher。可手动下载后放进游戏目录。' }
$script:Hoi4Strings['gui.gameFolder'] = @{ en = 'Game folder: {0}'; zh = '游戏目录：{0}' }
$script:Hoi4Strings['gui.restoreRefused'] = @{ en = 'Restore refused: {0}'; zh = '拒绝还原：{0}' }
$script:Hoi4Strings['gui.restoreHint'] = @{ en = 'Verify game files in Steam to restore a clean exe, or click Patch first to rebuild the backup.'; zh = '请用 Steam 验证游戏完整性恢复原版，或先点“打补丁”重建备份。' }
$script:Hoi4Strings['gui.runningPatcher'] = @{ en = 'Running: universal-checksum-patcher.exe {0}'; zh = '执行：universal-checksum-patcher.exe {0}' }
$script:Hoi4Strings['gui.patchNotApplied'] = @{ en = 'Patch did not take effect: {0}'; zh = '补丁未生效：{0}' }
$script:Hoi4Strings['gui.backupUnusableRebuild'] = @{ en = 'Backup unusable: {0}; rebuilding from the patched exe.'; zh = '备份不可用：{0}；正在从已打补丁的 exe 重建。' }
$script:Hoi4Strings['gui.patchState'] = @{ en = 'Patch state: {0}'; zh = '补丁状态：{0}' }
$script:Hoi4Strings['gui.backupState'] = @{ en = 'Backup state: {0}'; zh = '备份状态：{0}' }
$script:Hoi4Strings['gui.doneHint'] = @{ en = 'Done. Launch Ironman + single player to keep earning achievements.'; zh = '完成。以铁人模式 + 单人启动游戏即可继续解成就。' }
$script:Hoi4Strings['gui.restoreCheckFailed'] = @{ en = 'Post-restore check failed: {0}'; zh = '还原后检查失败：{0}' }
$script:Hoi4Strings['gui.restoredOriginal'] = @{ en = 'Restored to the original exe.'; zh = '已还原为原版。' }
$script:Hoi4Strings['gui.error'] = @{ en = 'Error: {0}'; zh = '错误：{0}' }
$script:Hoi4Strings['gui.versionWithExe'] = @{ en = '{0} · exe {1}'; zh = '{0} · exe {1}' }
$script:Hoi4Strings['gui.versionWithRaw'] = @{ en = '{0} (raw {1})'; zh = '{0}（raw {1}）' }
$script:Hoi4Strings['gui.exeLine'] = @{ en = '{0:N0} bytes · {1:yyyy-MM-dd HH:mm}'; zh = '{0:N0} 字节 · {1:yyyy-MM-dd HH:mm}' }
$script:Hoi4Strings['gui.modsCount'] = @{ en = '{0}'; zh = '{0} 个' }
$script:Hoi4Strings['gui.toolLine'] = @{ en = 'universal-checksum-patcher {0} (built-in signatures: hoi4 / eu4 / eu5)'; zh = 'universal-checksum-patcher {0}（内置签名：hoi4 / eu4 / eu5）' }
$script:Hoi4Strings['gui.gameNotFound'] = @{ en = 'Game not found'; zh = '无法定位游戏' }
$script:Hoi4Strings['gui.patching'] = @{ en = 'Patching...'; zh = '正在打补丁…' }
$script:Hoi4Strings['gui.patchDone'] = @{ en = 'Done: patch active'; zh = '完成：补丁已生效' }
$script:Hoi4Strings['gui.patchCheck'] = @{ en = 'Done, but check the state'; zh = '完成，但状态需要检查' }
$script:Hoi4Strings['gui.failed'] = @{ en = 'Failed'; zh = '失败' }
$script:Hoi4Strings['gui.restoring'] = @{ en = 'Restoring...'; zh = '正在还原…' }
$script:Hoi4Strings['gui.restored'] = @{ en = 'Restored'; zh = '已还原' }
$script:Hoi4Strings['gui.restoreFailed'] = @{ en = 'Restore failed; see the log'; zh = '还原失败，请查看日志' }
$script:Hoi4Strings['gui.refreshed'] = @{ en = 'Game info refreshed.'; zh = '已刷新游戏信息。' }
$script:Hoi4Strings['gui.shownTitle'] = @{ en = 'HOI4 Achievements with Mods · patcher {0}'; zh = 'HOI4 成就 + Mod 解锁 · patcher {0}' }
$script:Hoi4Strings['gui.shownHint'] = @{ en = 'Game detected on startup; click Patch to apply.'; zh = '启动即自动检测游戏；点“打补丁”执行。' }

$script:LogBox      = $null
$script:StatusLabel = $null
$script:IsWorking   = $false

function Write-UiLog {
    param([string]$Message)
    $line = '[' + (Get-Date -Format 'HH:mm:ss') + '] ' + $Message
    if ($script:LogBox) {
        $script:LogBox.AppendText($line + "`r`n")
        $script:LogBox.SelectionStart = $script:LogBox.TextLength
        $script:LogBox.ScrollToCaret()
        [System.Windows.Forms.Application]::DoEvents()
    }
    Write-Host $line
}

function Get-GameInfo {
    param([string]$Dir)

    $exe = Join-Path $Dir 'hoi4.exe'
    $unknown = Get-Hoi4Text 'gui.unknown'
    $info = [ordered]@{
        Dir        = $Dir
        Exe        = $exe
        Version    = $unknown
        RawVersion = ''
        ExeVersion = ''
        ExeSize    = 0
        ExeTime    = $null
        Mods       = 0
        State      = $unknown
        Backup     = $unknown
        Patcher    = (Get-Hoi4Text 'gui.notDownloaded')
    }

    $ls = Join-Path $Dir 'launcher-settings.json'
    if (Test-Path -LiteralPath $ls) {
        try {
            $j = Get-Content -LiteralPath $ls -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($j.version)    { $info.Version = [string]$j.version }
            if ($j.rawVersion) { $info.RawVersion = [string]$j.rawVersion }
        } catch { }
    }

    if (Test-Path -LiteralPath $exe) {
        $fi = Get-Item -LiteralPath $exe
        $info.ExeSize = $fi.Length
        $info.ExeTime = $fi.LastWriteTime
    }

    $dl = Join-Path $env:USERPROFILE 'Documents\Paradox Interactive\Hearts of Iron IV\dlc_load.json'
    if (Test-Path -LiteralPath $dl) {
        try {
            $dj = Get-Content -LiteralPath $dl -Raw -Encoding UTF8 | ConvertFrom-Json
            $info.Mods = @($dj.enabled_mods).Count
        } catch { }
    }

    $p = Join-Path $Dir $PatcherAsset
    if (Test-Path -LiteralPath $p) {
        $info.Patcher = Get-Hoi4Text 'gui.cached' @($PatcherVersion)
    }

    if (Test-Path -LiteralPath $exe) {
        try {
            $gate = Get-Hoi4GateState -ExePath $exe
            $info.State = Format-Hoi4GateState $gate
            $info.ExeVersion = [string]$gate.Version
            $info.Backup = (Get-Hoi4BackupState -ExePath $exe -ExeGate $gate).Reason
        } catch {
            $info.State = Get-Hoi4Text 'gui.cannotInspect' @($_.Exception.Message)
            $info.Backup = $info.State
        }
    }
    return $info
}

function Assert-NotRunning {
    $p = @(Get-Process -Name 'hoi4' -ErrorAction SilentlyContinue)
    if ($p.Count -gt 0) {
        Write-UiLog (Get-Hoi4Text 'gui.running')
        return $false
    }
    return $true
}

function Get-PatcherWithUi {
    param([string]$GameDir)

    $dest = Join-Path $GameDir $PatcherAsset
    if (Test-Path -LiteralPath $dest) {
        $h = Get-Sha256Hex -Path $dest
        if ($h -eq $PatcherSha256) {
            Write-UiLog (Get-Hoi4Text 'gui.reusingPatcher' @($dest))
            return $dest
        }
        Write-UiLog (Get-Hoi4Text 'gui.badPatcherHash')
    }

    $urls = @($PatcherRelease) + $PatcherMirrors
    $tmp = Join-Path $env:TEMP ("ucp-gui-{0}.exe" -f [guid]::NewGuid().ToString('N'))

    foreach ($u in $urls) {
        Write-UiLog (Get-Hoi4Text 'gui.downloading' @($u))
        if ($script:StatusLabel) { $script:StatusLabel.Text = Get-Hoi4Text 'gui.downloadingPatcher' }
        [System.Windows.Forms.Application]::DoEvents()
        $wc = New-Object System.Net.WebClient
        $wc.Headers.Add('User-Agent', 'Mozilla/5.0')
        try {
            $task = $wc.DownloadFileTaskAsync([uri]$u, $tmp)
            while (-not $task.IsCompleted) {
                [System.Windows.Forms.Application]::DoEvents()
                Start-Sleep -Milliseconds 80
            }
            if ($task.IsFaulted) { throw $task.Exception.GetBaseException() }
            $h = Get-Sha256Hex -Path $tmp
            if ($h -eq $PatcherSha256) {
                Move-Item -LiteralPath $tmp -Destination $dest -Force
                Write-UiLog (Get-Hoi4Text 'gui.shaVerified' @($h))
                return $dest
            }
            Write-UiLog (Get-Hoi4Text 'gui.hashMismatchNext' @($h))
        } catch {
            Write-UiLog (Get-Hoi4Text 'gui.downloadFailed' @($_.Exception.Message))
        } finally {
            $wc.Dispose()
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        }
    }
    throw (Get-Hoi4Text 'gui.patcherUnavailable')
}

function Invoke-Workflow {
    param([ValidateSet('patch', 'restore')][string]$Action)

    if (-not (Assert-NotRunning)) { return 1 }
    $dir = Find-Hoi4Dir
    $exe = Join-Path $dir 'hoi4.exe'
    Write-UiLog (Get-Hoi4Text 'gui.gameFolder' @($dir))

    if ($Action -eq 'restore') {
        $bak = Get-Hoi4BackupState -ExePath $exe
        if (-not $bak.Usable) {
            Write-UiLog (Get-Hoi4Text 'gui.restoreRefused' @($bak.Reason))
            Write-UiLog (Get-Hoi4Text 'gui.restoreHint')
            return 1
        }
    } else {
        $null = Move-Hoi4StaleBackup -ExePath $exe -Log { param($m) Write-UiLog $m }
    }

    $patcher = Get-PatcherWithUi -GameDir $dir
    Write-UiLog (Get-Hoi4Text 'gui.runningPatcher' @($Action))
    $out = @(& $patcher $Action $exe 2>&1)
    foreach ($line in $out) {
        $clean = (Remove-AnsiText ([string]$line)).TrimEnd()
        if ($clean) { Write-UiLog $clean }
    }

    $gate = Get-Hoi4GateState -ExePath $exe

    if ($Action -eq 'patch') {
        if ($gate.Status -ne 'patched') {
            Write-UiLog (Get-Hoi4Text 'gui.patchNotApplied' @((Format-Hoi4GateState $gate)))
            return 1
        }
        $bak = Get-Hoi4BackupState -ExePath $exe -ExeGate $gate
        if (-not $bak.Usable) {
            Write-UiLog (Get-Hoi4Text 'gui.backupUnusableRebuild' @($bak.Reason))
            New-Hoi4BackupFromPatched -ExePath $exe -Log { param($m) Write-UiLog $m }
            $bak = Get-Hoi4BackupState -ExePath $exe -ExeGate $gate
        }
        $stateText = Format-Hoi4GateState $gate
        if ($gate.Version) { $stateText = "$stateText ($($gate.Version))" }
        Write-UiLog (Get-Hoi4Text 'gui.patchState' @($stateText))
        Write-UiLog (Get-Hoi4Text 'gui.backupState' @($bak.Reason))
        Write-UiLog (Get-Hoi4Text 'gui.doneHint')
        return 0
    }

    if ($gate.Status -ne 'unpatched') {
        Write-UiLog (Get-Hoi4Text 'gui.restoreCheckFailed' @((Format-Hoi4GateState $gate)))
        return 1
    }
    Write-UiLog (Get-Hoi4Text 'gui.restoredOriginal')
    return 0
}

# ------------------------------------------------------- headless modes ---

if ($SelfTest) {
    try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
    $dir = Find-Hoi4Dir
    $info = Get-GameInfo -Dir $dir
    "GameDir    = $($info.Dir)"
    "Version    = $($info.Version)"
    "RawVersion = $($info.RawVersion)"
    "ExeVersion = $($info.ExeVersion)"
    "ExeSize    = $($info.ExeSize)"
    "ExeTime    = $($info.ExeTime)"
    "Mods       = $($info.Mods)"
    "State      = $($info.State)"
    "Backup     = $($info.Backup)"
    "Patcher    = $($info.Patcher)"
    exit 0
}

if ($RunAction) {
    try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
    try {
        exit (Invoke-Workflow -Action $RunAction)
    } catch {
        Write-Host (Get-Hoi4Text 'gui.error' @($_.Exception.Message))
        exit 1
    }
}

# ---------------------------------------------------------------- UI ------

$uiFont = if ((Get-Hoi4Language) -eq 'zh') { 'Microsoft YaHei UI' } else { 'Segoe UI' }

$form = New-Object System.Windows.Forms.Form
$form.Text = Get-Hoi4Text 'gui.title'
$form.ClientSize = New-Object System.Drawing.Size(780, 680)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'Sizable'
$form.MaximizeBox = $false
$form.Font = New-Object System.Drawing.Font($uiFont, 9)
$form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi

$grpInfo = New-Object System.Windows.Forms.GroupBox
$grpInfo.Text = Get-Hoi4Text 'gui.groupInfo'
$grpInfo.Location = New-Object System.Drawing.Point(12, 10)
$grpInfo.Size = New-Object System.Drawing.Size(756, 206)
$form.Controls.Add($grpInfo)

function New-InfoRow {
    param($Parent, [int]$Y, [string]$Caption)
    $cap = New-Object System.Windows.Forms.Label
    $cap.Text = $Caption
    $cap.Location = New-Object System.Drawing.Point(12, $Y)
    $cap.Size = New-Object System.Drawing.Size(92, 20)
    $cap.ForeColor = [System.Drawing.Color]::DimGray
    $Parent.Controls.Add($cap)

    $val = New-Object System.Windows.Forms.Label
    $val.Location = New-Object System.Drawing.Point(108, $Y)
    $val.Size = New-Object System.Drawing.Size(632, 20)
    $val.AutoEllipsis = $true
    $Parent.Controls.Add($val)
    return $val
}

$lblGame    = New-InfoRow $grpInfo 26 (Get-Hoi4Text 'gui.captionDir')
$lblVersion = New-InfoRow $grpInfo 52 (Get-Hoi4Text 'gui.captionVersion')
$lblExe     = New-InfoRow $grpInfo 78 'hoi4.exe'
$lblMods    = New-InfoRow $grpInfo 104 (Get-Hoi4Text 'gui.captionMods')
$lblState   = New-InfoRow $grpInfo 130 (Get-Hoi4Text 'gui.captionState')
$lblTool    = New-InfoRow $grpInfo 156 (Get-Hoi4Text 'gui.captionTool')
$lblBackup  = New-InfoRow $grpInfo 182 (Get-Hoi4Text 'gui.captionBackup')

$btnPatch = New-Object System.Windows.Forms.Button
$btnPatch.Text = Get-Hoi4Text 'gui.btnPatch'
$btnPatch.Location = New-Object System.Drawing.Point(12, 226)
$btnPatch.Size = New-Object System.Drawing.Size(150, 38)
$btnPatch.Font = New-Object System.Drawing.Font($uiFont, 10, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnPatch)

$btnRestore = New-Object System.Windows.Forms.Button
$btnRestore.Text = Get-Hoi4Text 'gui.btnRestore'
$btnRestore.Location = New-Object System.Drawing.Point(172, 226)
$btnRestore.Size = New-Object System.Drawing.Size(120, 38)
$form.Controls.Add($btnRestore)

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = Get-Hoi4Text 'gui.btnRefresh'
$btnRefresh.Location = New-Object System.Drawing.Point(302, 226)
$btnRefresh.Size = New-Object System.Drawing.Size(110, 38)
$form.Controls.Add($btnRefresh)

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = Get-Hoi4Text 'gui.btnOpen'
$btnOpen.Location = New-Object System.Drawing.Point(422, 226)
$btnOpen.Size = New-Object System.Drawing.Size(140, 38)
$form.Controls.Add($btnOpen)

$grpLog = New-Object System.Windows.Forms.GroupBox
$grpLog.Text = Get-Hoi4Text 'gui.groupLog'
$grpLog.Location = New-Object System.Drawing.Point(12, 274)
$grpLog.Size = New-Object System.Drawing.Size(756, 370)
$grpLog.Anchor = 'Top,Left,Right,Bottom'
$form.Controls.Add($grpLog)

$logBox = New-Object System.Windows.Forms.TextBox
$logBox.Multiline = $true
$logBox.ReadOnly = $true
$logBox.ScrollBars = 'Vertical'
$logBox.WordWrap = $false
$logBox.Font = New-Object System.Drawing.Font('Consolas', 9)
$logBox.Location = New-Object System.Drawing.Point(10, 20)
$logBox.Size = New-Object System.Drawing.Size(736, 338)
$logBox.Anchor = 'Top,Left,Right,Top'
$grpLog.Controls.Add($logBox)
$logBox.Anchor = 'Top,Left,Right,Bottom'
$script:LogBox = $logBox

$status = New-Object System.Windows.Forms.StatusStrip
$statusLabel = New-Object System.Windows.Forms.ToolStripStatusLabel
$statusLabel.Text = Get-Hoi4Text 'gui.ready'
$status.Items.Add($statusLabel) | Out-Null
$form.Controls.Add($status)
$script:StatusLabel = $statusLabel

# ----------------------------------------------------------- behavior ------

function Update-GameInfo {
    try {
        $dir = Find-Hoi4Dir
        $info = Get-GameInfo -Dir $dir
        $lblGame.Text = $info.Dir
        $lblVersion.Text =
            if ($info.ExeVersion) { Get-Hoi4Text 'gui.versionWithExe' @($info.Version, $info.ExeVersion) }
            else { Get-Hoi4Text 'gui.versionWithRaw' @($info.Version, $info.RawVersion) }
        $lblExe.Text = Get-Hoi4Text 'gui.exeLine' @($info.ExeSize, $info.ExeTime)
        $lblMods.Text = Get-Hoi4Text 'gui.modsCount' @($info.Mods)
        $lblState.Text = $info.State
        $lblTool.Text = Get-Hoi4Text 'gui.toolLine' @($PatcherVersion)
        $lblBackup.Text = $info.Backup
        return $info
    } catch {
        $lblGame.Text = $_.Exception.Message
        $lblVersion.Text = '-'
        $lblExe.Text = '-'
        $lblMods.Text = '-'
        $lblState.Text = Get-Hoi4Text 'gui.gameNotFound'
        $lblTool.Text = "universal-checksum-patcher $PatcherVersion"
        $lblBackup.Text = '-'
        return $null
    }
}

function Set-Busy {
    param([bool]$Busy)
    $script:IsWorking = $Busy
    $btnPatch.Enabled = -not $Busy
    $btnRestore.Enabled = -not $Busy
    $btnRefresh.Enabled = -not $Busy
    $form.UseWaitCursor = $Busy
}

function Start-Patch {
    if ($script:IsWorking) { return }
    Set-Busy $true
    $script:StatusLabel.Text = Get-Hoi4Text 'gui.patching'
    try {
        $rc = Invoke-Workflow -Action 'patch'
        $script:StatusLabel.Text =
            if ($rc -eq 0) { Get-Hoi4Text 'gui.patchDone' } else { Get-Hoi4Text 'gui.patchCheck' }
        Update-GameInfo | Out-Null
    } catch {
        Write-UiLog (Get-Hoi4Text 'gui.error' @($_.Exception.Message))
        $script:StatusLabel.Text = Get-Hoi4Text 'gui.failed'
    } finally {
        Set-Busy $false
    }
}

function Start-Restore {
    if ($script:IsWorking) { return }
    Set-Busy $true
    $script:StatusLabel.Text = Get-Hoi4Text 'gui.restoring'
    try {
        $rc = Invoke-Workflow -Action 'restore'
        $script:StatusLabel.Text =
            if ($rc -eq 0) { Get-Hoi4Text 'gui.restored' } else { Get-Hoi4Text 'gui.restoreFailed' }
        Update-GameInfo | Out-Null
    } catch {
        Write-UiLog (Get-Hoi4Text 'gui.error' @($_.Exception.Message))
        $script:StatusLabel.Text = Get-Hoi4Text 'gui.failed'
    } finally {
        Set-Busy $false
    }
}

$btnPatch.Add_Click({ Start-Patch })
$btnRestore.Add_Click({ Start-Restore })
$btnRefresh.Add_Click({ Update-GameInfo | Out-Null; Write-UiLog (Get-Hoi4Text 'gui.refreshed'); $script:StatusLabel.Text = Get-Hoi4Text 'gui.ready' })
$btnOpen.Add_Click({
    try { Start-Process explorer.exe (Find-Hoi4Dir) } catch { Write-UiLog (Get-Hoi4Text 'gui.error' @($_.Exception.Message)) }
})

$form.Add_Shown({
    Write-UiLog (Get-Hoi4Text 'gui.shownTitle' @($PatcherVersion))
    Write-UiLog (Get-Hoi4Text 'gui.shownHint')
    Update-GameInfo | Out-Null
    $script:StatusLabel.Text = Get-Hoi4Text 'gui.ready'
})

[void]$form.ShowDialog()
