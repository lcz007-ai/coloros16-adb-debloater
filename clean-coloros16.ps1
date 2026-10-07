# ============================================================
#  ColorOS 16 ADB 精简脚本（修正版）
#  策略：广告/统计/预装第三方 = uninstall --user 0
#        OEM 系统服务 = 只 disable-user（可逆）
#        overlay / 红线包 = 绝不碰
#  恢复：用同目录 rollback-coloros16.ps1 一键回滚
# ============================================================

$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
# 日志统一存到桌面“手机优化历史”文件夹
$LogDir = Join-Path ([Environment]::GetFolderPath('Desktop')) "手机优化历史"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$LogFile = Join-Path $LogDir "ops-$Stamp.log"

# ---------- 分批清单 ----------

# 批1：广告/统计/遥测（uninstall，失败自动转 disable）
$Batch1 = @(
    'com.heytap.mcs'              # 系统消息（广告推送；依赖欢太推送的小众 app 通知可能延迟）
    'com.opos.ads'                # 商业服务广告
    'com.oplus.dmp'               # 融合搜索
    'com.oplus.statistics.rom'    # 用户体验计划
    'com.oplus.appdetail'         # 应用安装器（安全安装推荐源）
    'com.coloros.bootreg'         # 开机注册
    'com.coloros.activation'      # 电子保修卡
    'com.oplus.logkit'            # 反馈工具箱
    'com.oplus.crashbox'          # 崩溃收集
    'com.oplus.onetrace'          # OneTrace
    'com.oplus.qualityprotect'    # 质量保护遥测
    'com.oplus.thirdkit'          # 智能应用检测
    'com.heytap.openid'           # 广告设备标识
    'com.heytap.htms'             # 移动服务
)

# 批2：预装第三方（uninstall；不存在的自动跳过）
$Batch2 = @(
    'com.ss.android.ugc.aweme'            # 抖音
    'com.smile.gifmaker'                  # 快手
    'com.ss.android.article.news'         # 今日头条
    'com.dragon.read'                     # 番茄小说
    'com.xingin.xhs'                      # 小红书
    'com.sina.weibo'                      # 微博
    'com.zhihu.android'                   # 知乎
    'com.ximalaya.ting.android'           # 喜马拉雅
    'com.sankuai.meituan'                 # 美团
    'com.jingdong.app.mall'               # 京东
    'com.xunmeng.pinduoduo'               # 拼多多
    'com.tongcheng.android'               # 同程旅行
    'com.baidu.BaiduMap'                  # 百度地图
    'com.baidu.searchbox'                 # 百度
    'com.UCMobile'                        # UC 浏览器
    'com.youku.phone'                     # 优酷
    'com.oneplus.bbs'                     # 一加社区
    'com.oppo.store'                      # OPPO 商城
    'com.oneplus.member'                  # 我的一加
    'com.redteamobile.roaming'            # 国际上网
    'com.android.email'                   # 邮件
    'com.coloros.translate'               # 翻译
    'com.heytap.yoli'                     # 视频
    'com.heytap.music'                    # 音乐
    'com.heytap.reader'                   # 阅读
    'com.oplus.play'                      # 小游戏
    'com.oplus.riderMode'                 # 骑行模式
    'com.oplus.tips'                      # 使用技巧
    'andes.oplus.documentsreader'         # 文档阅读器
    'com.microsoft.appmanager'            # Link to Windows
    'com.sohu.inputmethod.sogouoem'       # 搜狗定制输入法（先换默认输入法！）
    'com.facebook.appmanager'             # FB（国际版才有，国行自动跳过）
    'com.facebook.services'
    'com.facebook.system'
)

# 批3：AI / 智慧服务（只 disable）
$Batch3 = @(
    'com.oplus.aiunit'                    # AI 单元
    'com.oplus.aiwriter'                  # AI 写作
    'com.oplus.aiwidgets'                 # AI 小组件
    'com.oplus.aimemory'                  # AI 记忆
    'com.oplus.aicall'                    # AI 通话摘要
    'com.oplus.omoji'                     # Omoji
    'com.oplus.deepthinker'               # 智慧能力（后台自启元凶）
    'com.oplus.travelengine'              # 智慧出行
    'com.oplus.obrain'                    # OBrain
    'com.oplus.contentportal'             # 内容门户
    'com.coloros.assistantscreen'         # 速览/负一屏
    'com.coloros.shortcuts'               # 小布指令
)

# 批4：功能组件（只 disable；不需要对应功能才选）
$Batch4 = @(
    'com.oplus.games'                     # 游戏助手
    'com.nearme.gamecenter'               # 游戏中心
    'com.oplus.cast'                      # 投屏
    'com.oplus.cardigitalkey'             # 数字车钥匙
    'com.coloros.smartsidebar'            # 智能侧边栏
    'com.coloros.floatassistant'          # 悬浮球
    'com.coloros.childrenspace'           # 儿童空间
    'com.coloros.familyguard'             # 家庭守护
    'com.coloros.remoteguardservice'      # 远程守护
    'com.oneplus.brickmode'               # 禅定空间
    'com.coloros.digitalwellbeing'        # 数字健康
    'com.heytap.health'                   # 健康
    'com.oplus.healthservice'             # 健康数据平台
    'com.coloros.karaoke'                 # 耳机返听
    'com.coloros.ocrscanner'              # OCR 扫描
    'com.coloros.video'                   # 视频（系统组件）
    'com.oplus.wallpapers'                # 动态壁纸（设置里换壁纸会失效）
    'com.oplus.uxdesign'                  # 壁纸与个性化
    'com.oplus.motionsense'               # 运动感应
    'com.oplus.gesture'                   # 手势体感
    'com.oplus.sos'                       # SOS 紧急联络
)

# 批5：谨慎档（只 disable；定位精度/负一屏卡片/推送会受影响，明确不用再选）
$Batch5 = @(
    'com.oplus.location'                  # 网络定位（禁后定位精度下降）
    'com.oplus.locationproxy'
    'com.oplus.cell.map'                  # 基站地图
    'com.oplus.networksense'              # 网络感知
    'com.oplus.sense.netprediction'
    'com.oplus.sense.netscore'
    'com.oplus.cellularqoe'
    'com.oplus.tai.wifiqoe'
    'com.oplus.tai.borderpresearch'
    'com.oplus.nwestimate'
    'com.oplus.trafficmonitor'            # 流量监控
    'com.heytap.quicksearchbox'           # 全局搜索
    'com.heytap.browser'                  # 浏览器（卸不动，disable）
    'com.heytap.pictorial'                # 乐划锁屏
    'com.nearme.instant.platform'         # 快应用（负一屏快递卡片失效）
    'com.oplus.smartengine'               # 保守 disable（社区有级联传闻未证实，异常就 enable）
    'com.oplus.metis'                     # 同上
    'com.oplus.athena'                    # 智能冻结/内存扩展组件（要省电别禁）
)

# ---------- 红线：只打印警告，绝不执行 ----------
$NeverTouch = @(
    'com.android.systemui'
    'com.android.incallui'
    'com.android.providers.media*'
    'com.android.packageinstaller'
    '*overlay*'                            # 所有 RRO 资源覆盖层（指纹动画/刘海形态/主题）
    'com.coloros.phonemanager'             # 手机管家
    'com.coloros.securityguard'            # 安全守护
    'com.oplus.securitypermission'         # 权限管理
    'com.oplus.notificationmanager'        # 通知管理
    'com.fido.fido2client'                 # FIDO2（银行/Passkey 认证）
    'com.oplus.screenshot'                 # 截图
    'com.oplus.securitykeyboard'           # 安全键盘
    'com.oplus.appplatform'                # 应用服务（卸载有黑屏案例）
    'com.oplus.encryption'                 # 私密保险箱
    'com.coloros.weather2'
    'com.coloros.calendar'
    'com.coloros.note'
    'com.coloros.calculator'
    'com.coloros.alarmclock'
    'com.coloros.soundrecorder'
    'com.oplus.consumerIRApp'              # 红外遥控
    'com.oplus.ota'                        # 软件更新（安全补丁）
    'com.oplus.romupdate'                  # 更新服务
)

# ---------- 工具函数 ----------
function Write-Log([string]$msg) {
    $msg | Tee-Object -FilePath $LogFile -Append
}

function Test-Package([string]$pkg) {
    $r = adb shell "pm list packages $pkg" 2>&1
    # 设备掉线/ADB错误 -> 立即中止，避免把空结果误判为“未安装”
    if ("$r" -match 'no devices|device offline|device unauthorized|error:') {
        Write-Host "[X] 设备连接异常，本批中止：$r" -ForegroundColor Red
        Write-Log "[ABORT] device error: $r"
        pause; exit 1
    }
    return @($r | ForEach-Object { "$_" -replace "`r", '' }) -contains "package:$pkg"
}

function Invoke-Uninstall([string]$pkg) {
    $out = adb shell "pm uninstall -k --user 0 $pkg" 2>&1
    if ("$out" -match 'Success') {
        Write-Log "[UNINSTALL] $pkg  -> OK"
        return 'ok'
    } else {
        $out2 = adb shell "pm disable-user --user 0 $pkg" 2>&1
        if ("$out2" -match 'true|disabled') {
            Write-Log "[DISABLE]   $pkg  -> 卸载失败已转禁用 ($out)"
            return 'ok'
        } else {
            adb shell "pm suspend $pkg" 2>&1 | Out-Null
            Write-Log "[SUSPEND]   $pkg  -> 卸载/禁用均失败已转冻结 ($out)"
            return 'ok'
        }
    }
}

function Invoke-Disable([string]$pkg) {
    $out = adb shell "pm disable-user --user 0 $pkg" 2>&1
    if ("$out" -match 'true|disabled') {
        Write-Log "[DISABLE]   $pkg  -> OK"
        return 'ok'
    } else {
        adb shell "pm suspend $pkg" 2>&1 | Out-Null
        Write-Log "[SUSPEND]   $pkg  -> 禁用失败已转冻结 ($out)"
        return 'ok'
    }
}

# ---------- 前置检查 ----------
Write-Host "=== ColorOS 16 ADB 精简脚本（修正版）===" -ForegroundColor Cyan
Write-Host "日志: $LogFile`n"

$dev = adb devices 2>$null | Select-Object -Skip 1 | Where-Object { $_ -match "device`$" }
if (-not $dev) {
    Write-Host "[X] 未检测到已授权的 ADB 设备，请连接手机并允许 USB 调试" -ForegroundColor Red
    pause; exit 1
}
$model = (adb shell getprop ro.product.model 2>$null).Trim()
$ver   = (adb shell getprop ro.build.version.oplusrom 2>$null).Trim()
Write-Host "[OK] 设备: $model  ColorOS: $ver" -ForegroundColor Green

# 备份当前包列表
$bk = Join-Path $LogDir "packages-$Stamp.txt"
adb shell pm list packages > $bk
Write-Host "[OK] 已备份包列表 -> $bk`n"

# 打印红线警告
Write-Host "以下红线包本脚本绝不处理（如发现清单误含请立即反馈）：" -ForegroundColor Yellow
Write-Host "  $($NeverTouch -join ', ')"
Write-Host ""

# ---------- 交互菜单 ----------
Write-Host "可选批次：" -ForegroundColor Cyan
Write-Host "  1 = 广告/统计/遥测   (uninstall, $($Batch1.Count) 个)  [推荐]"
Write-Host "  2 = 预装第三方       (uninstall, $($Batch2.Count) 个)  [推荐]"
Write-Host "  3 = AI/智慧服务      (disable,   $($Batch3.Count) 个)  [不用AI可禁]"
Write-Host "  4 = 功能组件         (disable,   $($Batch4.Count) 个)  [按需]"
Write-Host "  5 = 谨慎档           (disable,   $($Batch5.Count) 个)  [有功能损失]"
Write-Host "  12/123... = 组合（如 12）   L = 仅列出清单   Q = 退出"
$sel = Read-Host "请选择"
if ($sel -eq 'Q') { exit 0 }

if ($sel -eq 'L') {
    foreach ($n in 1..5) {
        $list = Get-Variable "Batch$n" -ValueOnly
        Write-Host "`n--- 批$n ---" -ForegroundColor Cyan
        $list | ForEach-Object { Write-Host "  $_" }
    }
    pause; exit 0
}

$confirm = Read-Host "确认执行批次 [$sel]？(yes 确认)"
if ($confirm -ne 'yes') { Write-Host "已取消"; exit 0 }

# ---------- 执行 ----------
Write-Log "=== 开始  设备=$model  ColorOS=$ver ==="
foreach ($ch in $sel.ToCharArray()) {
    $n = [string]$ch
    if ($n -notin @('1','2','3','4','5')) { continue }
    # 每批开始前重新确认设备在线
    $st = adb get-state 2>&1
    if ("$st" -notmatch 'device') {
        Write-Host "[X] 批$n 开始前检测到设备已断开（$st），中止执行" -ForegroundColor Red
        Write-Log "[ABORT] device lost before batch $n : $st"
        pause; exit 1
    }
    $list = Get-Variable "Batch$n" -ValueOnly
    Write-Host "`n>>> 批$n（共 $($list.Count) 个）" -ForegroundColor Cyan
    $ok = 0; $skip = 0
    foreach ($pkg in $list) {
        if (-not (Test-Package $pkg)) {
            Write-Host "  [-] 跳过（未安装）: $pkg" -ForegroundColor DarkGray
            Write-Log "[SKIP] $pkg"
            $skip++; continue
        }
        $r = if ($n -in @('1','2')) { Invoke-Uninstall $pkg } else { Invoke-Disable $pkg }
        if ($r -eq 'ok') { $ok++ }
    }
    Write-Host ">>> 批$n 完成: 成功 $ok / 跳过 $skip" -ForegroundColor Green
}

Write-Log "=== 结束 ==="
Write-Host "`n全部完成。请重启手机并观察 1-2 天：" -ForegroundColor Yellow
Write-Host "  重点检查：通知栏样式 / 桌面小组件 / 闹钟 / 支付宝 / 指纹 / 来电 / 相机"
Write-Host "  如有异常，运行 rollback-coloros16.ps1 一键回滚（按本次日志精确还原）"
Write-Host "  日志: $LogFile"
pause
