# ============================================================
#  ColorOS 16 精简回滚脚本
#  读取 logs\ops-*.log 中记录的操作，按原样精确恢复：
#    [UNINSTALL] -> cmd package install-existing
#    [DISABLE]   -> pm enable
#    [SUSPEND]   -> pm unsuspend（已卸载的先 install-existing 再 unsuspend）
#  用法： rollback-coloros16.ps1            -> 使用最新日志
#        rollback-coloros16.ps1 <日志路径>  -> 指定日志
# ============================================================

param([string]$LogPath)

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$LogDir = Join-Path ([Environment]::GetFolderPath('Desktop')) "手机优化历史"

if (-not $LogPath) {
    $latest = Get-ChildItem $LogDir -Filter "ops-*.log" -ErrorAction SilentlyContinue |
              Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $latest) {
        Write-Host "[X] $LogDir 下没有 ops-*.log，无法回滚" -ForegroundColor Red
        pause; exit 1
    }
    $LogPath = $latest.FullName
}
if (-not (Test-Path $LogPath)) {
    Write-Host "[X] 日志不存在: $LogPath" -ForegroundColor Red
    pause; exit 1
}

Write-Host "=== ColorOS 16 精简回滚 ===" -ForegroundColor Cyan
Write-Host "日志: $LogPath`n"

$dev = adb devices 2>$null | Select-Object -Skip 1 | Where-Object { $_ -match "device`$" }
if (-not $dev) {
    Write-Host "[X] 未检测到已授权的 ADB 设备" -ForegroundColor Red
    pause; exit 1
}

# 解析日志
$undo = @()
foreach ($line in Get-Content $LogPath) {
    if     ($line -match '^\[UNINSTALL\]\s+(\S+)') { $undo += ,@('UNINSTALL', $Matches[1]) }
    elseif ($line -match '^\[DISABLE\]\s+(\S+)')   { $undo += ,@('DISABLE',   $Matches[1]) }
    elseif ($line -match '^\[SUSPEND\]\s+(\S+)')   { $undo += ,@('SUSPEND',   $Matches[1]) }
}
if (-not $undo) {
    Write-Host "日志中没有可回滚的操作记录。"; pause; exit 0
}

Write-Host "共 $($undo.Count) 条操作待回滚：" -ForegroundColor Yellow
$undo | ForEach-Object { Write-Host "  [$($_[0])] $($_[1])" }
$confirm = Read-Host "确认全部回滚？(yes)"
if ($confirm -ne 'yes') { Write-Host "已取消"; exit 0 }

foreach ($item in $undo) {
    $act = $item[0]; $pkg = $item[1]
    if ($act -eq 'UNINSTALL') {
        $out = adb shell "cmd package install-existing $pkg" 2>&1
        if ("$out" -match 'Success|installed') {
            Write-Host "  [OK] 恢复安装: $pkg" -ForegroundColor Green
        } else {
            Write-Host "  [!!] 恢复安装失败: $pkg ($out) —— 试 pm install-existing" -ForegroundColor Yellow
            adb shell "pm install-existing --user 0 $pkg" 2>&1 | Out-Null
        }
    }
    elseif ($act -eq 'DISABLE') {
        $out = adb shell "pm enable $pkg" 2>&1
        if ("$out" -match 'true|enabled') {
            Write-Host "  [OK] 已启用: $pkg" -ForegroundColor Green
        } else {
            Write-Host "  [!!] 启用失败: $pkg ($out) —— 试 pm enable --user 0" -ForegroundColor Yellow
            adb shell "pm enable --user 0 $pkg" 2>&1 | Out-Null
        }
    }
    elseif ($act -eq 'SUSPEND') {
        adb shell "cmd package install-existing $pkg" 2>&1 | Out-Null
        $out = adb shell "pm unsuspend $pkg" 2>&1
        if ("$out" -match 'true|unsuspend') {
            Write-Host "  [OK] 已解冻: $pkg" -ForegroundColor Green
        } else {
            Write-Host "  [!!] 解冻失败: $pkg ($out)" -ForegroundColor Yellow
        }
    }
}

Write-Host "`n回滚完成，建议重启手机。" -ForegroundColor Cyan
pause
