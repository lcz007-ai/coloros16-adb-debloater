# 一键补冻：重启后 ColorOS 可能重置 suspend 状态，跑一次即可恢复
# 用法：双击 run 或在 PowerShell 里 .\freeze-keep.ps1
# 说明：disable-user / appops 对欢太核心包被 ColorOS 16 保护拦截（实测），
#       suspend 是唯一可用通道，但重启可能丢失 —— 本脚本就是补刀用的。

$pkgs = @(
    'com.coloros.bootreg',   # 开机注册向导（OOBE 后无用）
    'com.heytap.openid',     # OAID 广告标识符服务
    'com.heytap.htms'        # 欢太移动服务组件（营销/深链胶水）
)

if (-not (adb devices | Select-String 'device$' -Quiet)) {
    Write-Host "[X] 未检测到手机，请连接并允许 USB 调试" -ForegroundColor Red; exit 1
}

$fixed = 0; $ok = 0
foreach ($p in $pkgs) {
    # dumpsys 有多个 User 段，取第一行（User 0 当前状态）
    $m = adb shell dumpsys package $p 2>$null | Select-String 'User 0:' | Select-Object -First 1
    $state = if ($m) { $m.Line } else { '' }
    if ($state -match 'suspended=true') {
        Write-Host "[OK] $p 已在冻结状态" -ForegroundColor Green; $ok++
    } elseif ($state -match 'installed=true') {
        adb shell pm suspend --user 0 $p | Out-Null
        Write-Host "[补冻] $p" -ForegroundColor Yellow; $fixed++
    } else {
        Write-Host "[-] $p 不存在（可能已卸载），跳过" -ForegroundColor DarkGray
    }
}
Write-Host "`n完成：$ok 个原本已冻结，$fixed 个本次补冻。" -ForegroundColor Cyan
Write-Host "建议时机：每次重启手机后顺手跑一次，或发现耗电异常时。" -ForegroundColor Gray
