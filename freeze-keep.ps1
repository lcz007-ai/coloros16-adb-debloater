# ============================================================
#  ColorOS 16 / 17 状态巡检 & 重启/更新后一键补刀脚本 v2.0
#  解决两个 ColorOS 实测痛点：
#    1. 重启后 pm suspend 可能被重置，且单用 suspend 挡不住已驻留后台进程/Doze 白名单
#    2. com.oplus.sau / com.heytap.market 静默更新会把已禁用的系统应用复活为 UPDATED_SYSTEM_APP
#  用法：
#    .\freeze-keep.ps1                  -> 自动巡检 + 对失效/驻留的 suspend 包执行组合压制
#    .\freeze-keep.ps1 -CheckOnly       -> 纯只读巡检（不修改手机任何状态）
#    .\freeze-keep.ps1 -ReapplyRevived  -> 额外对被 SAU/商店自动更新复活的已禁用包重新禁用
#    .\freeze-keep.ps1 -AnimScale 0.5   -> 顺便检查并重打易被 ColorOS 重置的 3 项动画缩放
#    .\freeze-keep.ps1 -DryRun          -> 演练模式
# ============================================================

param(
    [string]$Serial = '',
    [string[]]$ExtraPackages = @(),
    [string]$AnimScale = '',
    [switch]$CheckOnly,
    [switch]$ReapplyRevived,
    [switch]$Interactive,
    [switch]$DryRun,
    [switch]$NoPause
)

if ($Interactive -and -not $CheckOnly -and -not $DryRun -and -not $ReapplyRevived) {
    Write-Host "=== ColorOS 16/17 状态巡检与重启补冻 v2.0 ===" -ForegroundColor Cyan
    Write-Host "  1 = 仅只读巡检（不修改手机任何状态）"
    Write-Host "  2 = 执行重启补冻 + 组合压制（推荐，默认回车）"
    Write-Host "  3 = 执行补冻压制 + 重禁被商店/SAU 复活的包"
    Write-Host "  Q = 退出"
    $mSel = Read-Host "请选择"
    if ($mSel -eq 'Q') { exit 0 }
    elseif ($mSel -eq '1') { $CheckOnly = $true }
    elseif ($mSel -eq '3') { $ReapplyRevived = $true }
    Write-Host ""
}

$ErrorActionPreference = 'Continue'
$LogDir = Join-Path ([Environment]::GetFolderPath('Desktop')) "手机优化历史"
$script:AdbBaseArgs = @()
if ($Serial) { $script:AdbBaseArgs = @('-s', $Serial) }

# 不再硬编码强制冻结 bootreg/htms/openid（真机实测均 0 唤醒，避免违背用户保留意愿）；
# 目标完全由“历史 ops-*.log 的 [SUSPEND] 记录 ∪ 真机当前已 suspended 包 ∪ -ExtraPackages”动态聚合。
$DefaultProtectedSuspend = @()

# 巡检时额外关注的常见易被 SAU/商店复活包（即使暂无日志也可做健康检查）
$KnownWatchPkgs = @(
    'com.heytap.mcs'
    'com.opos.ads'
    'com.coloros.bootreg'
    'com.heytap.openid'
    'com.heytap.htms'
    'com.coloros.assistantscreen'
    'com.oplus.aiunit'
    'com.heytap.browser'
    'com.heytap.pictorial'
    'com.nearme.instant.platform'
    'com.heytap.quicksearchbox'
    'com.coloros.regservice'
    'com.oplus.framework.network.drs'
)

function Wait-Exit {
    if ($NoPause) { return }
    try {
        if ([Console]::IsInputRedirected) { return }
    } catch {}
    $null = Read-Host "按回车键退出"
}

function Invoke-Adb([string[]]$AdbArgs) {
    $allArgs = @()
    if ($script:AdbBaseArgs.Count -gt 0) { $allArgs += $script:AdbBaseArgs }
    $allArgs += $AdbArgs
    $raw = & adb @allArgs 2>&1
    $code = $LASTEXITCODE
    $list = New-Object 'System.Collections.Generic.List[string]'
    foreach ($item in $raw) {
        if ($null -ne $item) { [void]$list.Add(("$item").Replace("`r", '')) }
    }
    $lines = $list.ToArray()
    return [PSCustomObject]@{
        ExitCode = $code
        Lines    = $lines
        Text     = ($lines -join "`n").Trim()
    }
}

function Start-AdbServerSafe {
    & adb start-server | Out-Null
}

function Test-AdbFatalError($res) {
    if ($res.ExitCode -ne 0) { return $true }
    if ($res.Text -match '(?i)adb(\.exe)?:.*(not found|offline|unauthorized|no devices|closed|more than one)|^error:\s*(no devices|device offline|device unauthorized|more than one|device .* not found)') {
        return $true
    }
    return $false
}

function Get-AllPkgInfoMap {
    $res = Invoke-Adb @('shell', 'dumpsys', 'package', 'packages')
    if (Test-AdbFatalError $res) {
        Write-Host "[X] 拉取全机包状态时设备断开：$($res.Text)" -ForegroundColor Red
        Wait-Exit; exit 1
    }
    $map = @{}
    $inPackages = $false
    $curObj = $null
    foreach ($line in $res.Lines) {
        if ($line -eq 'Packages:') { $inPackages = $true; continue }
        if ($line -eq 'Hidden system packages:' -or $line -eq 'Shared users:') { break }
        if (-not $inPackages) { continue }
        if ($line.StartsWith('  Package [') -and $line -match '^\s{2}Package \[([^\]]+)\]') {
            $curObj = [PSCustomObject]@{
                Exists          = $true
                Installed       = $false
                IsUpdatedSystem = $false
                Enabled         = 0
                Suspended       = $false
                LastCaller      = ''
                HasUser0        = $false
            }
            $map[$Matches[1]] = $curObj
            continue
        }
        if ($null -eq $curObj) { continue }
        if ($line -match '^\s+flags=\[(.*)\]') {
            if ($Matches[1] -match '\bUPDATED_SYSTEM_APP\b') { $curObj.IsUpdatedSystem = $true }
        }
        elseif (-not $curObj.HasUser0 -and $line -match '^\s+User 0:(.+)$') {
            $curObj.HasUser0 = $true
            $u = $Matches[1]
            if ($u -match 'installed=true') { $curObj.Installed = $true }
            if ($u -match 'suspended=true') { $curObj.Suspended = $true }
            if ($u -match 'enabled=(\d+)')  { $curObj.Enabled = [int]$Matches[1] }
        }
        elseif ($line -match '^\s+lastDisabledCaller:\s*(.+)$') {
            $curObj.LastCaller = $Matches[1].Trim()
        }
    }
    return $map
}

function Get-PkgInfo([string]$pkg) {
    if ($script:PkgCache -and $script:PkgCache.ContainsKey($pkg)) {
        return $script:PkgCache[$pkg]
    }
    return [PSCustomObject]@{
        Exists          = $false
        Installed       = $false
        IsUpdatedSystem = $false
        Enabled         = 0
        Suspended       = $false
        LastCaller      = ''
    }
}

$isReadOnly = $CheckOnly -or $DryRun
$tagLabel = if ($CheckOnly) { ' [只读巡检]' } elseif ($DryRun) { ' [DRY-RUN 演练]' } else { '' }
Write-Host "=== ColorOS 16/17 状态巡检与重启补冻 v2.0$tagLabel ===" -ForegroundColor Cyan

if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
    Write-Host "[X] 未找到 adb 命令，请检查环境变量。" -ForegroundColor Red
    Wait-Exit; exit 1
}
Start-AdbServerSafe

if (-not $Serial) {
    $devRaw = & adb devices 2>&1
    $devLines = @($devRaw | ForEach-Object { ("$_") -replace "`r", '' } | Select-Object -Skip 1 | Where-Object { $_.Trim() -ne '' })
    $authDevs = @($devLines | Where-Object { $_ -match '\tdevice$' } | ForEach-Object { ($_ -split '\t')[0].Trim() })
    if ($authDevs.Count -eq 0) {
        Write-Host "[X] 未检测到已授权手机，请连接并允许 USB 调试。" -ForegroundColor Red
        Wait-Exit; exit 1
    }
    if ($authDevs.Count -gt 1) {
        Write-Host "[X] 检测到多台设备（$($authDevs -join ', ')），请用 -Serial 指定。" -ForegroundColor Red
        Wait-Exit; exit 1
    }
    $Serial = $authDevs[0]
    $script:AdbBaseArgs = @('-s', $Serial)
}

$st = Invoke-Adb @('get-state')
if ($st.ExitCode -ne 0 -or $st.Text.Trim() -ne 'device') {
    Write-Host "[X] 设备状态异常（$($st.Text)）。" -ForegroundColor Red
    Wait-Exit; exit 1
}

$uptime = (Invoke-Adb @('shell', 'uptime')).Text
$model  = (Invoke-Adb @('shell', 'getprop', 'ro.product.model')).Text
$ver    = (Invoke-Adb @('shell', 'getprop', 'ro.build.version.oplusrom')).Text
Write-Host "[OK] 设备: $model  ColorOS: $ver  运行: $uptime`n" -ForegroundColor Green

# 读取当前运行进程与 Doze user 白名单
$runningMap = @{}
$psRes = Invoke-Adb @('shell', 'ps', '-A', '-o', 'RSS,NAME')
foreach ($l in ($psRes.Lines | Select-Object -Skip 1)) {
    if ($l -match '^\s*(\d+)\s+(\S+)') {
        $base = ($Matches[2] -split ':')[0]
        if (-not $runningMap.ContainsKey($base)) { $runningMap[$base] = 0 }
        $runningMap[$base] += [int]$Matches[1]
    }
}

$dozeUserSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
$wlRes = Invoke-Adb @('shell', 'dumpsys', 'deviceidle', 'whitelist')
foreach ($l in $wlRes.Lines) {
    if ($l -match '^user,([^,]+),') { [void]$dozeUserSet.Add($Matches[1].Trim()) }
}

# 1. 从历史日志聚合 [SUSPEND] 与 [DISABLE] 目标 + 真机当前已 suspended 的包 + -ExtraPackages
$suspendTargets = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
$disableTargets = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($p in $DefaultProtectedSuspend) { [void]$suspendTargets.Add($p) }
foreach ($p in $ExtraPackages) { if ($p.Trim()) { [void]$suspendTargets.Add($p.Trim()) } }

$opsLogs = @(Get-ChildItem $LogDir -Filter "ops-*.log" -ErrorAction SilentlyContinue |
             Where-Object { $_.Name -notmatch '-reapply\.log$' } |
             Sort-Object LastWriteTime)
foreach ($lf in $opsLogs) {
    foreach ($line in (Get-Content -Path $lf.FullName -Encoding UTF8)) {
        if ($line -match '^\[SUSPEND\]\s+(\S+)') { [void]$suspendTargets.Add($Matches[1]) }
        elseif ($line -match '^\[DISABLE\]\s+(\S+)') { [void]$disableTargets.Add($Matches[1]) }
    }
}

# 一次性拉取全机包状态快照，并同步发现设备上当前所有已 suspended=true 的包
$script:PkgCache = Get-AllPkgInfoMap
foreach ($entry in $script:PkgCache.GetEnumerator()) {
    if ($entry.Value.Installed -and $entry.Value.Suspended) {
        [void]$suspendTargets.Add($entry.Key)
    }
}

Write-Host "--- 一、受保护 / 冻结目标巡检与组合压制（共 $($suspendTargets.Count) 个）---" -ForegroundColor Cyan
if ($suspendTargets.Count -eq 0) {
    Write-Host "  (未在日志或设备中发现需要维护的冻结包；如需手动指定请传 -ExtraPackages pkg1,pkg2)" -ForegroundColor DarkGray
}
$okCount = 0; $needFix = 0; $fixedCount = 0; $failCount = 0

foreach ($p in ($suspendTargets | Sort-Object)) {
    $info = Get-PkgInfo $p
    if (-not $info.Exists -or -not $info.Installed) {
        Write-Host "  [-] $p 不存在或已卸载，跳过" -ForegroundColor DarkGray
        continue
    }

    $inWl = $dozeUserSet.Contains($p)
    $rssMB = if ($runningMap.ContainsKey($p)) { [math]::Round($runningMap[$p] / 1024, 1) } else { 0 }
    $bucketStr = (Invoke-Adb @('shell', 'am', 'get-standby-bucket', $p)).Text
    $bucketNum = 0
    if ($bucketStr -match '(\d+)') { $bucketNum = [int]$Matches[1] }

    # ColorOS 16/17 对系统签名包常限制最低桶为 20 或 5，因此 bucket 仅作信息展示，不触发误报
    $issues = @()
    if (-not $info.Suspended) { $issues += 'suspend已失效' }
    if ($inWl)                { $issues += '仍在Doze白名单' }
    if ($rssMB -gt 0)         { $issues += "后台运行中(${rssMB}MB)" }

    if ($issues.Count -eq 0) {
        Write-Host ("  [OK]  {0,-32} 已冻结且后台静默 (bucket={1})" -f $p, $bucketStr) -ForegroundColor Green
        $okCount++
        continue
    }

    $needFix++
    $issueText = $issues -join ', '
    if ($isReadOnly) {
        Write-Host ("  [需补] {0,-31} {1} (bucket={2})" -f $p, $issueText, $bucketStr) -ForegroundColor Yellow
        continue
    }

    $actionsDone = @()
    $stepOk = $true
    if (-not $info.Suspended) {
        $sRes = Invoke-Adb @('shell', "pm suspend --user 0 $p")
        if ($sRes.Text -match 'new suspended state:\s*true') {
            $actionsDone += '已补冻'
        } else {
            Write-Host ("  [!!]  {0,-32} suspend 失败: {1}" -f $p, $sRes.Text) -ForegroundColor Red
            $stepOk = $false; $failCount++
        }
    }
    if ($inWl) {
        $wRes = Invoke-Adb @('shell', "cmd deviceidle whitelist -$p")
        if ($wRes.ExitCode -eq 0) { $actionsDone += '已退Doze白名单' }
    }
    if ($bucketNum -gt 0 -and $bucketNum -lt 45) {
        $null = Invoke-Adb @('shell', "am set-standby-bucket $p restricted")
        $afterB = (Invoke-Adb @('shell', 'am', 'get-standby-bucket', $p)).Text
        if ($afterB -ne $bucketStr) { $actionsDone += "桶:$bucketStr->$afterB" }
    }
    if ($rssMB -gt 0) {
        $fRes = Invoke-Adb @('shell', "am force-stop $p")
        if ($fRes.ExitCode -eq 0) { $actionsDone += '已强停进程' }
    }
    if ($stepOk) {
        Write-Host ("  [补刀] {0,-31} 原状态: {1}  ==>  {2}" -f $p, $issueText, ($actionsDone -join ' / ')) -ForegroundColor Yellow
        $fixedCount++
    }
}

# 2. 检查被 SAU / 软件商店自动更新复活的包
$reviveCheckSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($p in $disableTargets) { [void]$reviveCheckSet.Add($p) }
foreach ($p in $KnownWatchPkgs) { [void]$reviveCheckSet.Add($p) }

Write-Host "`n--- 二、复活与活跃组件巡检（caller 为历史变更记录；是否刚被更新应对比包的 lastUpdateTime 时间戳）---" -ForegroundColor Cyan
$revivedList = @()
foreach ($p in ($reviveCheckSet | Sort-Object)) {
    if ($suspendTargets.Contains($p)) { continue }
    $info = Get-PkgInfo $p
    if (-not $info.Exists -or -not $info.Installed) { continue }
    if ($info.Enabled -in @(0, 1) -and -not $info.Suspended) {
        $rssMB = if ($runningMap.ContainsKey($p)) { [math]::Round($runningMap[$p] / 1024, 1) } else { 0 }
        $isFromLog = $disableTargets.Contains($p)
        $isUpdaterCaller = $info.LastCaller -match 'com\.oplus\.sau|com\.heytap\.market'
        if ($isFromLog -or $isUpdaterCaller -or $rssMB -gt 0) {
            $tag = if ($isFromLog) { '[日志已禁却复活]' } elseif ($isUpdaterCaller) { '[历史被商店/SAU改]' } else { '[运行中]' }
            $callerNote = if ($info.LastCaller) { "caller=$($info.LastCaller)" } else { '默认启用' }
            $runNote = if ($rssMB -gt 0) { "RUNNING ${rssMB}MB" } else { 'idle' }
            $updNote = if ($info.IsUpdatedSystem) { 'UPD_SYS' } else { 'SYS' }
            Write-Host ("  {0,-18} {1,-32} | {2,-7} | {3,-16} | {4}" -f $tag, $p, $updNote, $runNote, $callerNote) -ForegroundColor Magenta
            if ($isFromLog) { $revivedList += $p }
        }
    }
}

if ($ReapplyRevived -and $revivedList.Count -gt 0) {
    Write-Host "`n--- 三、重打日志中已复活的包（共 $($revivedList.Count) 个）---" -ForegroundColor Cyan
    foreach ($p in $revivedList) {
        if ($isReadOnly) {
            Write-Host "  [DRY-RUN] 将重新禁用: $p" -ForegroundColor Yellow
            continue
        }
        $out = Invoke-Adb @('shell', "pm disable-user --user 0 $p")
        if ($out.Text -match 'new state:\s*disabled') {
            $null = Invoke-Adb @('shell', "am force-stop $p")
            Write-Host "  [重禁OK] $p" -ForegroundColor Green
        } else {
            $sRes = Invoke-Adb @('shell', "pm suspend --user 0 $p")
            if ($sRes.Text -match 'new suspended state:\s*true') {
                $null = Invoke-Adb @('shell', "am force-stop $p")
                Write-Host "  [转冻OK] $p（disable 被拒）" -ForegroundColor Yellow
            } else {
                Write-Host "  [失败]   $p ($($out.Text))" -ForegroundColor Red
            }
        }
    }
}

if ($AnimScale) {
    Write-Host "`n--- 动画缩放校验与防回弹（目标=$AnimScale）---" -ForegroundColor Cyan
    foreach ($ak in @('window_animation_scale', 'transition_animation_scale', 'animator_duration_scale')) {
        $curV = (Invoke-Adb @('shell', 'settings', 'get', 'global', $ak)).Text
        $curNum = 0.0; $tgtNum = 0.0
        $same = ($curV -eq $AnimScale)
        if (-not $same -and [double]::TryParse($curV, [ref]$curNum) -and [double]::TryParse($AnimScale, [ref]$tgtNum)) {
            $same = ([math]::Abs($curNum - $tgtNum) -lt 0.001)
        }
        if ($same) {
            Write-Host ("  [OK]  {0,-28} = {1}" -f $ak, $curV) -ForegroundColor Green
        } elseif ($isReadOnly) {
            Write-Host ("  [需补] {0,-27} 当前={1} -> 目标={2}" -f $ak, $curV, $AnimScale) -ForegroundColor Yellow
        } else {
            $null = Invoke-Adb @('shell', 'settings', 'put', 'global', $ak, $AnimScale)
            $afterV = (Invoke-Adb @('shell', 'settings', 'get', 'global', $ak)).Text
            Write-Host ("  [补打] {0,-27} {1} -> {2}" -f $ak, $curV, $afterV) -ForegroundColor Yellow
        }
    }
}

Write-Host ""
if ($isReadOnly) {
    Write-Host "巡检完成（只读）：$okCount 项状态良好，$needFix 项需要补冻/压制。" -ForegroundColor Cyan
    Write-Host "提示：去除 -CheckOnly 运行即可执行补刀；若需防止被自动复活，请在软件商店关闭 WLAN 自动更新。" -ForegroundColor Gray
} else {
    Write-Host "补刀完成：$okCount 项原本正常，$fixedCount 项本次已补冻/压制，$failCount 项失败。" -ForegroundColor Cyan
    Write-Host "建议时机：每次重启手机后，或软件商店/系统更新后顺手跑一次。" -ForegroundColor Gray
}
Wait-Exit
