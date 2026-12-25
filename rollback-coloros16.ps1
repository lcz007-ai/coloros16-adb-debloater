# ============================================================
#  ColorOS 16 / 17 精简回滚脚本 v2.0
#  读取桌面“手机优化历史\ops-*.log”中的记录，按原样精确恢复：
#    [UNINSTALL]      -> cmd package install-existing
#    [UNINSTALL_DATA] -> 提示为纯第三方包，需从商店重装
#    [DISABLE]        -> pm enable
#    [SUSPEND]        -> pm unsuspend --user 0 + 尝试恢复 active 桶
#  用法：
#    .\rollback-coloros16.ps1                 -> 交互（多份日志时可选最新或全部）
#    .\rollback-coloros16.ps1 -All            -> 合并回滚全部历史日志（OTA 升级前推荐）
#    .\rollback-coloros16.ps1 <日志路径>      -> 指定单份日志
#    .\rollback-coloros16.ps1 -All -DryRun    -> 只读演练预览回滚清单
# ============================================================

param(
    [string]$LogPath = '',
    [string]$Serial = '',
    [switch]$All,
    [switch]$DryRun,
    [switch]$NoPause
)

$ErrorActionPreference = 'Continue'
$LogDir = Join-Path ([Environment]::GetFolderPath('Desktop')) "手机优化历史"
$script:AdbBaseArgs = @()
if ($Serial) { $script:AdbBaseArgs = @('-s', $Serial) }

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

$modeLabel = if ($DryRun) { ' [DRY-RUN 只读演练]' } else { '' }
Write-Host "=== ColorOS 16/17 精简回滚 v2.0$modeLabel ===" -ForegroundColor Cyan

# ---------- 1. 选择日志文件 ----------
$targetLogs = @()
if ($LogPath) {
    if (-not (Test-Path $LogPath)) {
        Write-Host "[X] 日志不存在: $LogPath" -ForegroundColor Red
        Wait-Exit; exit 1
    }
    $targetLogs = @(Get-Item $LogPath)
} else {
    $allLogs = @(Get-ChildItem $LogDir -Filter "ops-*.log" -ErrorAction SilentlyContinue |
                 Where-Object { $_.Name -notmatch '-reapply\.log$' } |
                 Sort-Object LastWriteTime)
    if ($allLogs.Count -eq 0) {
        Write-Host "[X] $LogDir 下没有精简脚本生成的 ops-*.log，无法回滚。" -ForegroundColor Red
        Write-Host "    如需指定其他日志，请运行：.\rollback-coloros16.ps1 <日志路径>" -ForegroundColor Gray
        Wait-Exit; exit 1
    }

    if ($All) {
        $targetLogs = $allLogs
    } elseif ($allLogs.Count -eq 1) {
        $targetLogs = @($allLogs[0])
    } else {
        Write-Host "检测到 $($allLogs.Count) 份历史精简日志（最新：$($allLogs[-1].Name)）：" -ForegroundColor Yellow
        Write-Host "  1 = 仅回滚最新一份日志"
        Write-Host "  2 = 回滚全部 $($allLogs.Count) 份日志（OTA 大版本升级前推荐）"
        Write-Host "  Q = 退出"
        $choice = Read-Host "请选择"
        if ($choice -eq '1') { $targetLogs = @($allLogs[-1]) }
        elseif ($choice -eq '2') { $targetLogs = $allLogs }
        else { Write-Host "已取消"; Wait-Exit; exit 0 }
    }
}

Write-Host "待解析日志（共 $($targetLogs.Count) 份）：" -ForegroundColor Cyan
foreach ($f in $targetLogs) { Write-Host "  - $($f.FullName)" }
Write-Host ""

# ---------- 2. 检查 ADB 连接 ----------
if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
    Write-Host "[X] 未找到 adb 命令，请检查 Android Platform-Tools 环境变量。" -ForegroundColor Red
    Wait-Exit; exit 1
}
Start-AdbServerSafe

if (-not $Serial) {
    $devRaw = & adb devices 2>&1
    $devLines = @($devRaw | ForEach-Object { ("$_") -replace "`r", '' } | Select-Object -Skip 1 | Where-Object { $_.Trim() -ne '' })
    $authDevs = @($devLines | Where-Object { $_ -match '\tdevice$' } | ForEach-Object { ($_ -split '\t')[0].Trim() })
    if ($authDevs.Count -eq 0) {
        Write-Host "[X] 未检测到已授权的 ADB 设备，请连接手机并允许 USB 调试。" -ForegroundColor Red
        Wait-Exit; exit 1
    }
    if ($authDevs.Count -gt 1) {
        Write-Host "[X] 检测到多台设备（$($authDevs -join ', ')），请通过 -Serial 指定目标手机。" -ForegroundColor Red
        Wait-Exit; exit 1
    }
    $Serial = $authDevs[0]
    $script:AdbBaseArgs = @('-s', $Serial)
}

$st = Invoke-Adb @('get-state')
if ($st.ExitCode -ne 0 -or $st.Text.Trim() -ne 'device') {
    Write-Host "[X] 设备状态异常（$($st.Text)），中止回滚。" -ForegroundColor Red
    Wait-Exit; exit 1
}

# ---------- 3. 解析并合并去重（同一包按 恢复安装 -> 启用 -> 解冻 顺序） ----------
$pkgActions = [ordered]@{}
foreach ($f in $targetLogs) {
    foreach ($line in (Get-Content -Path $f.FullName -Encoding UTF8)) {
        if ($line -match '^\[(UNINSTALL_DATA|UNINSTALL|DISABLE|SUSPEND)\]\s+(\S+)') {
            $act = $Matches[1]
            $pkg = $Matches[2]
            if (-not $pkgActions.Contains($pkg)) {
                $pkgActions[$pkg] = New-Object 'System.Collections.Generic.HashSet[string]'
            }
            [void]$pkgActions[$pkg].Add($act)
        }
    }
}

if ($pkgActions.Count -eq 0) {
    Write-Host "日志中没有可回滚的操作记录。" -ForegroundColor Yellow
    Wait-Exit; exit 0
}

Write-Host "合并去重后共 $($pkgActions.Count) 个包待处理：" -ForegroundColor Yellow
foreach ($pkg in $pkgActions.Keys) {
    $acts = @($pkgActions[$pkg]) -join '+'
    Write-Host ("  [{0,-18}] {1}" -f $acts, $pkg)
}

if (-not $DryRun) {
    $confirm = Read-Host "`n确认执行回滚？(输入 yes 确认)"
    if ($confirm -ne 'yes') { Write-Host "已取消"; Wait-Exit; exit 0 }
} else {
    Write-Host "`n[DRY-RUN] 以上为演练清单，未修改手机任何状态。" -ForegroundColor Yellow
    Wait-Exit; exit 0
}

# ---------- 4. 执行精确回滚 ----------
$okCount = 0; $warnCount = 0; $dataAppCount = 0
foreach ($pkg in $pkgActions.Keys) {
    $acts = $pkgActions[$pkg]

    if ($acts.Contains('UNINSTALL_DATA') -and -not $acts.Contains('UNINSTALL')) {
        Write-Host "  [提示] $pkg 为纯第三方包，卸载时已移除 APK，请从应用商店重新安装。" -ForegroundColor Yellow
        $dataAppCount++
    }

    if ($acts.Contains('UNINSTALL')) {
        $out = Invoke-Adb @('shell', "cmd package install-existing $pkg")
        if (Test-AdbFatalError $out) {
            Write-Host "[X] 回滚期间设备断开：$($out.Text)" -ForegroundColor Red; Wait-Exit; exit 1
        }
        if ($out.Text -match 'Success|installed for user') {
            Write-Host "  [OK] 恢复安装: $pkg" -ForegroundColor Green
            $okCount++
        } else {
            $out2 = Invoke-Adb @('shell', "pm install-existing --user 0 $pkg")
            if ($out2.Text -match 'Success|installed for user') {
                Write-Host "  [OK] 恢复安装(fallback): $pkg" -ForegroundColor Green
                $okCount++
            } else {
                Write-Host "  [!!] 恢复安装失败: $pkg ($($out.Text)) —— 若为 /data/app 纯第三方包请从商店重装" -ForegroundColor Yellow
                $warnCount++
            }
        }
    }

    if ($acts.Contains('DISABLE')) {
        $out = Invoke-Adb @('shell', "pm enable $pkg")
        if (Test-AdbFatalError $out) {
            Write-Host "[X] 回滚期间设备断开：$($out.Text)" -ForegroundColor Red; Wait-Exit; exit 1
        }
        if ($out.Text -match 'new state:\s*enabled') {
            Write-Host "  [OK] 已启用: $pkg" -ForegroundColor Green
            $okCount++
        } else {
            $out2 = Invoke-Adb @('shell', "pm enable --user 0 $pkg")
            if ($out2.Text -match 'new state:\s*enabled') {
                Write-Host "  [OK] 已启用(user 0): $pkg" -ForegroundColor Green
                $okCount++
            } else {
                Write-Host "  [!!] 启用失败: $pkg ($($out.Text))" -ForegroundColor Yellow
                $warnCount++
            }
        }
    }

    if ($acts.Contains('SUSPEND')) {
        $out = Invoke-Adb @('shell', "pm unsuspend --user 0 $pkg")
        if (Test-AdbFatalError $out) {
            Write-Host "[X] 回滚期间设备断开：$($out.Text)" -ForegroundColor Red; Wait-Exit; exit 1
        }
        # AOSP PackageManagerShellCommand.runSuspend(false) 成功返回: new suspended state: false
        if ($out.Text -match 'new suspended state:\s*false') {
            $null = Invoke-Adb @('shell', "am set-standby-bucket $pkg active")
            Write-Host "  [OK] 已解冻: $pkg" -ForegroundColor Green
            $okCount++
        } else {
            Write-Host "  [!!] 解冻失败: $pkg ($($out.Text))" -ForegroundColor Yellow
            $warnCount++
        }
    }
}

Write-Host "`n回滚完成：成功 $okCount 项 / 告警 $warnCount 项 / 需商店重装第三方包 $dataAppCount 项。建议重启手机。" -ForegroundColor Cyan
Wait-Exit
