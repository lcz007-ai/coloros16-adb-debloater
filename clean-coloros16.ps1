# ============================================================
#  ColorOS 16 / 17 ADB 精简脚本 v2.0
#  实测机型：一加 Ace 5（PKG110，ColorOS 16 / ColorOS 17）
#  策略：
#    批1  广告/统计/遥测      = uninstall，失败自动降级 disable -> suspend+压制
#    批2A OEM 预装冗余应用    = uninstall（系统区可恢复；输入法防锁死拦截）
#    批2B 预装第三方商业 App  = 逐项交互确认（默认保留，防误删正在用的 App）
#    批3  AI / 智慧服务       = 只 disable（可逆）
#    批4  按需功能组件        = 只 disable（标清副作用）
#    批5  谨慎档              = 只 disable（有功能损失）
#    红线 / PERSISTENT 包     = 运行时硬拦截，绝不处理
#  恢复：同目录 rollback-coloros16.ps1（支持单次或 -All 全部回滚）
#  补刀：同目录 freeze-keep.ps1（支持 -CheckOnly 巡检 & 重启/更新后补冻）
# ============================================================

param(
    [string]$Batch = '',
    [string]$Serial = '',
    [switch]$DryRun,
    [switch]$NoPause,
    [switch]$SkipBackup
)

$ErrorActionPreference = 'Continue'
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$LogDir = Join-Path ([Environment]::GetFolderPath('Desktop')) "手机优化历史"
$LogFile = Join-Path $LogDir "ops-$Stamp.log"
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:AdbBaseArgs = @()
if ($Serial) { $script:AdbBaseArgs = @('-s', $Serial) }
$script:DefaultImePkg = ''
$script:DozeUserWhitelist = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

# ---------- 分批清单 ----------

# 批1：广告 / 统计 / 遥测（优先 uninstall，失败自动降级 disable -> suspend+压制）
$Batch1 = @(
    'com.heytap.mcs'                   # 系统消息/欢太推送（广告+高频唤醒；小众 App 依赖欢太推送可能延迟）
    'com.opos.ads'                     # 商业服务广告
    'com.oplus.dmp'                    # 融合搜索
    'com.oplus.statistics.rom'         # 用户体验计划/DCS 遥测
    'com.oplus.appdetail'              # 应用安装器安全推荐源
    'com.coloros.bootreg'              # 开机注册向导
    'com.coloros.activation'           # 电子保修卡
    'com.coloros.regservice'           # 运营商终端信息采集服务（DMYK 心跳/网络/应用上报）
    'com.oppo.ctautoregist'            # 电信自注册
    'com.oplus.framework.network.drs'  # DRS 网络数据定时采集上报（每15/30分钟唤醒）
    'com.oplus.logkit'                 # 反馈工具箱（ColorOS 16 有，17 已移除则自动跳过）
    'com.oplus.crashbox'               # 崩溃收集（ColorOS 16 有，17 已移除则自动跳过）
    'com.oplus.logtrial'               # 商业日志试用采集
    'com.oplus.onetrace'               # OneTrace 追踪
    'com.oplus.qualityprotect'         # 质量保护遥测
    'com.oplus.powermonitor'           # 耗电遥测监控
    'com.oplus.gleanerservice'         # 信息采集服务
    'com.oplus.thirdkit'               # 智能应用检测
    'com.heytap.openid'                # OAID 广告设备标识（受系统保护，走 suspend+压制）
    'com.heytap.htms'                  # 欢太移动服务（受系统保护，走 suspend+压制）
)

# 批2A：OEM / 预装系统冗余应用（uninstall；输入法会自动检测默认输入法防锁死）
$Batch2A = @(
    'com.oneplus.bbs'                           # 一加社区
    'com.oppo.store'                            # OPPO 商城
    'com.oneplus.member'                        # 我的一加
    'com.redteamobile.roaming'                  # 国际上网
    'com.android.email'                         # 系统邮件
    'com.coloros.translate'                     # 翻译
    'com.heytap.yoli'                           # 视频
    'com.heytap.music'                          # 音乐
    'com.heytap.reader'                         # 阅读
    'com.oplus.play'                            # 小游戏
    'com.oplus.riderMode'                       # 骑行模式
    'com.oplus.tips'                            # 使用技巧
    'andes.oplus.documentsreader'               # 文档阅读器
    'com.ted.number'                            # 泰迪熊号码识别
    'com.microsoft.appmanager'                  # Link to Windows
    'com.microsoft.deviceintegrationservice'    # Link to Windows 配套集成服务
    'com.microsoftsdk.crossdeviceservicebroker' # Link to Windows 跨设备代理
    'com.baidu.input_oppo'                      # 百度定制输入法（内置默认输入法防误删拦截）
    'com.sohu.inputmethod.sogouoem'             # 搜狗定制输入法（内置默认输入法防误删拦截）
    'com.facebook.appmanager'                   # FB（国际版才有，国行自动跳过）
    'com.facebook.services'
    'com.facebook.system'
)

# 批2B：预装第三方商业 App（强制逐项确认，默认保留；纯 /data/app 卸载后回滚脚本无法自动恢复）
$Batch2B = @(
    'com.ss.android.ugc.aweme'      # 抖音
    'com.smile.gifmaker'            # 快手
    'com.ss.android.article.news'   # 今日头条
    'com.dragon.read'               # 番茄小说
    'com.xingin.xhs'                # 小红书
    'com.sina.weibo'                # 微博
    'com.zhihu.android'             # 知乎
    'com.ximalaya.ting.android'     # 喜马拉雅
    'com.sankuai.meituan'           # 美团
    'com.jingdong.app.mall'         # 京东
    'com.xunmeng.pinduoduo'         # 拼多多
    'com.tongcheng.android'         # 同程旅行
    'com.baidu.BaiduMap'            # 百度地图
    'com.baidu.searchbox'           # 百度
    'com.UCMobile'                  # UC 浏览器
    'com.youku.phone'               # 优酷
)

# 批3：AI / 智慧服务（只 disable）
$Batch3 = @(
    'com.oplus.aiunit'              # AI 单元
    'com.oplus.aiwriter'            # AI 写作
    'com.oplus.aiwidgets'           # AI 小组件
    'com.oplus.aimemory'            # AI 记忆
    'com.oplus.aicall'              # AI 通话摘要
    'com.heytap.speechassist'       # 小布语音助手
    'com.aiunit.aon'                # AON 视觉/隔空感知
    'com.coloros.colordirectservice'# 识屏/直达服务
    'com.oplus.omoji'               # Omoji
    'com.oplus.deepthinker'         # 智慧能力（后台自启大户）
    'com.oplus.travelengine'        # 智慧出行
    'com.oplus.obrain'              # OBrain
    'com.oplus.contentportal'       # 内容门户
    'com.coloros.assistantscreen'   # 速览/负一屏
    'com.coloros.shortcuts'         # 小布指令
)

# 批4：按需功能组件（只 disable；不需要对应功能再选）
$Batch4 = @(
    'com.oplus.games'                  # 游戏助手
    'com.nearme.gamecenter'            # 游戏中心
    'com.oplus.cast'                   # 投屏
    'com.oplus.cardigitalkey'          # 数字车钥匙
    'com.coloros.smartsidebar'         # 智能侧边栏
    'com.coloros.floatassistant'       # 悬浮球
    'com.coloros.childrenspace'        # 儿童空间
    'com.coloros.familyguard'          # 家庭守护
    'com.coloros.remoteguardservice'   # 远程守护
    'com.oneplus.brickmode'            # 禅定空间
    'com.coloros.digitalwellbeing'     # 数字健康
    'com.heytap.health'                # 健康
    'com.oplus.healthservice'          # 健康数据平台（PERSISTENT，真机实测可安全禁用）
    'com.coloros.karaoke'              # 耳机返听
    'com.coloros.ocrscanner'           # OCR 扫描
    'com.coloros.video'                # 系统视频组件
    'com.oplus.wallpapers'             # 动态壁纸（禁后设置里动态壁纸失效）
    'com.oplus.uxdesign'               # 壁纸与个性化（禁后个性设置受影响）
    'com.oplus.motionsense'            # 运动感应
    'com.oplus.gesture'                # 手势体感
    'com.oplus.sos'                    # SOS 紧急联络
    'com.oplus.pantanal.ums'           # 潘塔纳尔流体云/智慧建议（禁后流体云胶囊与建议失效）
    'com.coloros.sceneservice'         # 情景服务/智慧场景
    'com.heytap.mydevices'             # 我的设备/跨端协同
    'com.oplus.linker'                 # 跨屏互联/一加互传协作
    'com.oplus.appsense'               # 子系统应用感知
)

# 批5：谨慎档（只 disable；定位精度/浏览器/快应用/穿戴配件受影响，明确不用再选）
$Batch5 = @(
    'com.oplus.location'               # 网络定位（禁后室内/网络定位精度下降）
    'com.oplus.locationproxy'
    'com.oplus.cell.map'               # 基站地图
    'com.oplus.networksense'           # 网络感知
    'com.oplus.sense.netprediction'
    'com.oplus.sense.netscore'
    'com.oplus.cellularqoe'
    'com.oplus.tai.wifiqoe'
    'com.oplus.tai.borderpresearch'
    'com.oplus.nwestimate'
    'com.oplus.trafficmonitor'         # 流量监控
    'com.heytap.quicksearchbox'        # 全局搜索
    'com.heytap.browser'               # 系统浏览器
    'com.heytap.pictorial'             # 乐划锁屏
    'com.nearme.instant.platform'      # 快应用平台（负一屏快递卡片失效）
    'com.nearme.instant.card'          # 流体云 Seedling 卡片公共渲染服务（CardService）：冻结后所有流体云卡片（通知/媒体胶囊）消失；disable 被 ColorOS 17 保护拒绝，suspend 可行
    'com.oppo.instant.local.service'   # 快应用本地服务
    'com.heytap.accessory'             # 欢太配件服务（使用 OPPO/一加耳机或手表切勿禁！）
    'com.oplus.smartengine'            # 智能引擎（保守 disable，若掉帧/动画异常请启用）
    'com.oplus.metis'                  # 场景调度组件（同上）
)

$BatchCatalog = [ordered]@{
    '1'  = @{ Title = '广告/统计/遥测';     Mode = 'uninstall';   Packages = $Batch1;  Note = '推荐（失败自动降级 disable -> suspend+压制）' }
    '2A' = @{ Title = 'OEM 预装冗余应用';   Mode = 'uninstall';   Packages = $Batch2A; Note = '推荐（系统预装，输入法自动防锁死）' }
    '2B' = @{ Title = '预装第三方商业 App'; Mode = 'interactive'; Packages = $Batch2B; Note = '逐项确认，默认保留（纯第三方卸后需重装）' }
    '3'  = @{ Title = 'AI / 智慧服务';      Mode = 'disable';     Packages = $Batch3;  Note = '不用 AI 可禁' }
    '4'  = @{ Title = '按需功能组件';       Mode = 'disable';     Packages = $Batch4;  Note = '按需（含流体云/互联等，对应功能失效）' }
    '5'  = @{ Title = '谨慎档';             Mode = 'disable';     Packages = $Batch5;  Note = '有功能损失（定位/快应用/穿戴配件）' }
}

# ---------- 红线：运行时硬拦截，绝不处理 ----------
$NeverTouch = @(
    'com.android.systemui'
    'com.android.incallui'
    'com.android.providers.media*'
    'com.android.packageinstaller'
    '*overlay*'                        # 所有 RRO 资源覆盖层（指纹动画/刘海形态/主题）
    'com.coloros.phonemanager'         # 手机管家
    'com.coloros.securityguard'        # 安全守护
    'com.oplus.safecenter'             # 安全中心底座
    'com.oplus.securitypermission'     # 权限管理
    'com.oplus.notificationmanager'    # 通知管理
    'com.oplus.battery'                # 电池核心服务
    'com.oplus.athena'                 # 墓碑冻结与内存压缩核心引擎（PERSISTENT，省电底座）
    'com.oplus.subsys'                 # 子系统框架（PERSISTENT）
    'com.oplus.exsystemservice'        # 系统扩展守护（PERSISTENT）
    'com.oplus.olc'                    # 系统日志基础守护（PERSISTENT）
    'com.fido.fido2client'             # FIDO2（银行/Passkey 认证）
    'com.oplus.screenshot'             # 截图
    'com.oplus.securitykeyboard'       # 安全键盘
    'com.oplus.appplatform'            # 应用服务（卸载有黑屏案例）
    'com.oplus.encryption'             # 私密保险箱
    'com.coloros.weather2'
    'com.coloros.calendar'
    'com.coloros.note'
    'com.coloros.calculator'
    'com.coloros.alarmclock'
    'com.coloros.soundrecorder'
    'com.oplus.consumerIRApp'          # 红外遥控
    'com.oplus.ota'                    # 软件更新（安全补丁）
    'com.oplus.romupdate'              # 更新服务
    'com.oplus.sau'                    # 系统组件更新框架（不直接精简，防破坏核心热更新）
    'com.oplus.sauhelper'
)

# 经真机验证可安全禁用的 PERSISTENT 例外包
$PersistentAllowlist = @('com.oplus.healthservice')

# ---------- 工具函数 ----------
function Wait-Exit {
    if ($NoPause) { return }
    try {
        if ([Console]::IsInputRedirected) { return }
    } catch {}
    $null = Read-Host "按回车键退出"
}

function Write-Log([string]$msg) {
    Write-Host $msg
    if (-not $DryRun) {
        if (-not (Test-Path $LogDir)) {
            New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
        }
        [System.IO.File]::AppendAllText($LogFile, "$msg`r`n", $Utf8NoBom)
    }
}

function Invoke-Adb([string[]]$AdbArgs) {
    $all = @()
    if ($script:AdbBaseArgs.Count -gt 0) { $all += $script:AdbBaseArgs }
    $all += $AdbArgs
    $raw = & adb @all 2>&1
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
    # 预先拉起 adb daemon（避免首次调用被变量赋值捕获时产生多余提示；不用 Start-Process -Wait 防止 fork-server 句柄挂起）
    & adb start-server | Out-Null
}

function Test-AdbFatalError($res) {
    if ($res.ExitCode -ne 0) { return $true }
    if ($res.Text -match '(?i)adb(\.exe)?:.*(not found|offline|unauthorized|no devices|closed|more than one)|^error:\s*(no devices|device offline|device unauthorized|more than one|device .* not found)') {
        return $true
    }
    return $false
}

function Assert-DeviceOnline([string]$Context) {
    $st = Invoke-Adb @('get-state')
    if ($st.ExitCode -ne 0 -or $st.Text.Trim() -ne 'device') {
        Write-Host "[X] $Context 检测到设备连接异常（$($st.Text)），中止执行" -ForegroundColor Red
        Write-Log "[ABORT] device error ($Context): $($st.Text)"
        Wait-Exit; exit 1
    }
}

function Test-NeverTouch([string]$pkg) {
    foreach ($pattern in $NeverTouch) {
        if ($pkg -like $pattern) { return $pattern }
    }
    return $null
}

function Get-AllPkgInfoMap {
    # 一次性拉取全机包状态（实测 ~0.6s；避免逐个查不存在包时 ColorOS 17 耗时 5s+/包）
    $res = Invoke-Adb @('shell', 'dumpsys', 'package', 'packages')
    if (Test-AdbFatalError $res) {
        Write-Host "[X] 拉取全机包状态时设备断开：$($res.Text)" -ForegroundColor Red
        Write-Log "[ABORT] device error querying packages: $($res.Text)"
        Wait-Exit; exit 1
    }
    $map = @{}
    $inPackages = $false
    $cur = $null
    $curObj = $null
    foreach ($line in $res.Lines) {
        if ($line -eq 'Packages:') { $inPackages = $true; continue }
        if ($line -eq 'Hidden system packages:' -or $line -eq 'Shared users:') { break }
        if (-not $inPackages) { continue }
        if ($line.StartsWith('  Package [') -and $line -match '^\s{2}Package \[([^\]]+)\]') {
            $cur = $Matches[1]
            $curObj = [PSCustomObject]@{
                Exists          = $true
                Installed       = $false
                IsSystem        = $false
                IsUpdatedSystem = $false
                IsPersistent    = $false
                Enabled         = 0
                Suspended       = $false
                LastCaller      = ''
                CodePath        = ''
                HasUser0        = $false
            }
            $map[$cur] = $curObj
            continue
        }
        if ($null -eq $curObj) { continue }
        if ($line -match '^\s+codePath=(.+)$') { $curObj.CodePath = $Matches[1].Trim() }
        elseif ($line -match '^\s+flags=\[(.*)\]') {
            $fl = $Matches[1]
            if ($fl -match '\bSYSTEM\b') { $curObj.IsSystem = $true }
            if ($fl -match '\bUPDATED_SYSTEM_APP\b') { $curObj.IsUpdatedSystem = $true }
            if ($fl -match '\bPERSISTENT\b') { $curObj.IsPersistent = $true }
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
        IsSystem        = $false
        IsUpdatedSystem = $false
        IsPersistent    = $false
        Enabled         = 0
        Suspended       = $false
        LastCaller      = ''
        CodePath        = ''
    }
}

function Invoke-Suppress([string]$pkg, [string]$reason) {
    if ($DryRun) {
        Write-Host "  [DRY-RUN][SUSPEND] $pkg  -> 将执行 suspend + 退 Doze 白名单 + 受限桶 + force-stop ($reason)" -ForegroundColor DarkYellow
        return 'ok'
    }

    $sRes = Invoke-Adb @('shell', "pm suspend --user 0 $pkg")
    if (Test-AdbFatalError $sRes) {
        Write-Host "[X] suspend 期间设备断开：$($sRes.Text)" -ForegroundColor Red
        Write-Log "[ABORT] device error during suspend $pkg : $($sRes.Text)"
        Wait-Exit; exit 1
    }
    if ($sRes.Text -notmatch 'new suspended state:\s*true') {
        Write-Log "[FAILED]    $pkg  -> 冻结也失败 ($reason | suspend=$($sRes.Text))"
        return 'fail'
    }

    $extras = @()
    if ($script:DozeUserWhitelist.Contains($pkg)) {
        $wRes = Invoke-Adb @('shell', "cmd deviceidle whitelist -$pkg")
        if ($wRes.ExitCode -eq 0) {
            [void]$script:DozeUserWhitelist.Remove($pkg)
            $extras += '退Doze白名单'
        }
    }
    $bRes = Invoke-Adb @('shell', "am set-standby-bucket $pkg restricted")
    if ($bRes.ExitCode -eq 0) { $extras += '受限桶' }
    $fRes = Invoke-Adb @('shell', "am force-stop $pkg")
    if ($fRes.ExitCode -eq 0) { $extras += '已强停' }

    $extraStr = if ($extras.Count -gt 0) { " + $($extras -join '/')" } else { '' }
    Write-Log "[SUSPEND]   $pkg  -> $reason，已转冻结$extraStr"
    return 'ok'
}

function Invoke-Uninstall([string]$pkg, $info) {
    $tag = if ($info.IsSystem) { 'UNINSTALL' } else { 'UNINSTALL_DATA' }
    $kindNote = if ($info.IsSystem) {
        if ($info.IsUpdatedSystem) { '系统更新包(可恢复原版)' } else { '系统包(可恢复)' }
    } else { '纯第三方包(卸后需重装)' }

    if ($DryRun) {
        $curState = if ($info.Suspended) { '，当前: 已冻结' } elseif ($info.Enabled -in @(2, 3, 4)) { "，当前: 已禁用(enabled=$($info.Enabled))" } elseif ($info.LastCaller -match 'com\.oplus\.sau|com\.heytap\.market') { "，当前: 活跃(caller=$($info.LastCaller))" } else { '' }
        Write-Host "  [DRY-RUN][$tag] $pkg  -> 将卸载 [$kindNote$curState]" -ForegroundColor Cyan
        return 'ok'
    }

    $out = Invoke-Adb @('shell', "pm uninstall -k --user 0 $pkg")
    if (Test-AdbFatalError $out) {
        Write-Host "[X] 卸载期间设备断开：$($out.Text)" -ForegroundColor Red
        Write-Log "[ABORT] device error during uninstall $pkg : $($out.Text)"
        Wait-Exit; exit 1
    }
    if ($out.Text -match 'Success') {
        Write-Log "[$tag] $pkg  -> OK ($kindNote)"
        return 'ok'
    }

    $out2 = Invoke-Adb @('shell', "pm disable-user --user 0 $pkg")
    if (Test-AdbFatalError $out2) {
        Write-Host "[X] 降级禁用期间设备断开：$($out2.Text)" -ForegroundColor Red
        Write-Log "[ABORT] device error during disable $pkg : $($out2.Text)"
        Wait-Exit; exit 1
    }
    if ($out2.Text -match 'new state:\s*disabled') {
        Write-Log "[DISABLE]   $pkg  -> 卸载失败已转禁用 ($($out.Text))"
        return 'ok'
    }

    $reason = if ($out2.Text -match 'new state:\s*(enabled|default)') {
        '卸载失败且 disable 被 ColorOS 保护静默拒绝'
    } else {
        "卸载/禁用均失败 ($($out.Text))"
    }
    return (Invoke-Suppress $pkg $reason)
}

function Invoke-Disable([string]$pkg, $info) {
    if ($info.Enabled -in @(2, 3, 4)) {
        Write-Host "  [=] 已处于禁用态(enabled=$($info.Enabled))，跳过: $pkg" -ForegroundColor DarkGray
        if (-not $DryRun) { Write-Log "[ALREADY_DISABLED] $pkg" }
        return 'skip'
    }
    if ($DryRun) {
        $extra = if ($info.IsUpdatedSystem) { " [UPDATED_SYSTEM_APP caller=$($info.LastCaller)]" } else { '' }
        Write-Host "  [DRY-RUN][DISABLE] $pkg  -> 将禁用$extra" -ForegroundColor Cyan
        return 'ok'
    }

    $out = Invoke-Adb @('shell', "pm disable-user --user 0 $pkg")
    if (Test-AdbFatalError $out) {
        Write-Host "[X] 禁用期间设备断开：$($out.Text)" -ForegroundColor Red
        Write-Log "[ABORT] device error during disable $pkg : $($out.Text)"
        Wait-Exit; exit 1
    }
    if ($out.Text -match 'new state:\s*disabled') {
        Write-Log "[DISABLE]   $pkg  -> OK"
        return 'ok'
    }

    $reason = if ($out.Text -match 'new state:\s*(enabled|default)') {
        'disable 被 ColorOS 保护静默拒绝'
    } else {
        "禁用失败 ($($out.Text))"
    }
    return (Invoke-Suppress $pkg $reason)
}

function Parse-BatchSelection([string]$rawSel) {
    $norm = $rawSel.Trim().ToUpperInvariant()
    $tokens = @()
    if ($norm -match '[,;\s+]') {
        $tokens = @($norm -split '[,;\s+]+' | Where-Object { $_ -ne '' })
    } else {
        # 支持简写组合：如 12A3、13、2B、12（12 等价于 1 + 2A，不自动含 2B 防误删）
        $i = 0
        while ($i -lt $norm.Length) {
            if ($i + 1 -lt $norm.Length -and $norm.Substring($i, 2) -in @('2A', '2B')) {
                $tokens += $norm.Substring($i, 2)
                $i += 2
            } else {
                $ch = $norm.Substring($i, 1)
                if ($ch -eq '2') { $tokens += '2A' }
                else { $tokens += $ch }
                $i += 1
            }
        }
    }

    $valid = New-Object 'System.Collections.Generic.List[string]'
    $invalid = @()
    foreach ($t in $tokens) {
        $mapped = if ($t -eq '2') { '2A' } else { $t }
        if ($BatchCatalog.Contains($mapped)) {
            if (-not $valid.Contains($mapped)) { [void]$valid.Add($mapped) }
        } else {
            $invalid += $t
        }
    }
    return [PSCustomObject]@{ Valid = @($valid); Invalid = $invalid }
}

# ---------- 前置检查 ----------
$modeLabel = if ($DryRun) { ' [DRY-RUN 只读演练模式]' } else { '' }
Write-Host "=== ColorOS 16/17 ADB 精简脚本 v2.0$modeLabel ===" -ForegroundColor Cyan
if (-not $DryRun) { Write-Host "日志: $LogFile`n" } else { Write-Host "演练模式：不会修改手机任何包，也不会写入操作日志`n" -ForegroundColor Yellow }

if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
    Write-Host "[X] 未在 PATH 中找到 adb 命令，请先安装 Android Platform-Tools 并加入环境变量。" -ForegroundColor Red
    Wait-Exit; exit 1
}
Start-AdbServerSafe

$devRes = & adb devices 2>&1
$devLines = @($devRes | ForEach-Object { ("$_") -replace "`r", '' } | Select-Object -Skip 1 | Where-Object { $_.Trim() -ne '' })
$authDevs = @($devLines | Where-Object { $_ -match '\tdevice$' } | ForEach-Object { ($_ -split '\t')[0].Trim() })
$unauthDevs = @($devLines | Where-Object { $_ -match '\tunauthorized$' })
$offlineDevs = @($devLines | Where-Object { $_ -match '\toffline$' })

if (-not $Serial) {
    if ($authDevs.Count -eq 0) {
        if ($unauthDevs.Count -gt 0) {
            Write-Host "[X] 检测到手机但尚未授权（unauthorized）：请解锁手机屏幕并点击“允许 USB 调试”。" -ForegroundColor Red
        } elseif ($offlineDevs.Count -gt 0) {
            Write-Host "[X] 检测到手机但处于 offline 状态：请重新插拔数据线或重开 USB 调试。" -ForegroundColor Red
        } else {
            Write-Host "[X] 未检测到任何 ADB 设备：请检查数据线（需支持数据传输）、开发者选项与 USB 调试开关。" -ForegroundColor Red
        }
        Wait-Exit; exit 1
    }
    if ($authDevs.Count -gt 1) {
        Write-Host "[X] 检测到多台已授权设备（$($authDevs -join ', ')），请通过 -Serial <设备ID> 指定目标手机。" -ForegroundColor Red
        Wait-Exit; exit 1
    }
    $Serial = $authDevs[0]
    $script:AdbBaseArgs = @('-s', $Serial)
} else {
    Assert-DeviceOnline "启动阶段"
}

$model  = (Invoke-Adb @('shell', 'getprop', 'ro.product.model')).Text
$market = (Invoke-Adb @('shell', 'getprop', 'ro.vendor.oplus.market.name')).Text
$ver    = (Invoke-Adb @('shell', 'getprop', 'ro.build.version.oplusrom')).Text
$disp   = (Invoke-Adb @('shell', 'getprop', 'ro.build.display.id')).Text
$sdk    = (Invoke-Adb @('shell', 'getprop', 'ro.build.version.sdk')).Text
Write-Host "[OK] 设备: $market ($model)  ColorOS: $ver  版本: $disp  SDK: $sdk  Serial: $Serial" -ForegroundColor Green

if ($model -and $model -ne 'PKG110') {
    Write-Host "[!] 提示：当前机型为 $model，本工具实测基线为一加 Ace 5 (PKG110)。建议先加 -DryRun 或输入 L 核对清单。" -ForegroundColor Yellow
}

# 读取默认输入法、Doze 用户白名单与全机包状态快照（一次拉取，避免逐包慢查询）
$imeRaw = (Invoke-Adb @('shell', 'settings', 'get', 'secure', 'default_input_method')).Text
if ($imeRaw -match '^([^/\s]+)/') { $script:DefaultImePkg = $Matches[1] }
$wlRes = Invoke-Adb @('shell', 'dumpsys', 'deviceidle', 'whitelist')
foreach ($l in $wlRes.Lines) {
    if ($l -match '^user,([^,]+),') { [void]$script:DozeUserWhitelist.Add($Matches[1].Trim()) }
}
$script:PkgCache = Get-AllPkgInfoMap

# 备份当前包列表（DryRun 跳过写盘）
if (-not $DryRun -and -not $SkipBackup) {
    if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Force -Path $LogDir | Out-Null }
    $bk = Join-Path $LogDir "packages-$Stamp.txt"
    $pkgDump = Invoke-Adb @('shell', 'pm', 'list', 'packages', '-f')
    [System.IO.File]::WriteAllLines($bk, $pkgDump.Lines, $Utf8NoBom)
    Write-Host "[OK] 已备份包列表 -> $bk`n" -ForegroundColor Green
}

Write-Host "内置红线保护（运行时硬拦截，共 $($NeverTouch.Count) 条规则，含 *overlay* / athena / 管家 / 权限 / 通知 / OTA）：" -ForegroundColor Yellow
Write-Host "  任何命中红线或非允许 PERSISTENT 标志的包均会被强制拒绝。`n"

# ---------- 交互菜单 ----------
$sel = $Batch
if (-not $sel) {
    Write-Host "可选批次：" -ForegroundColor Cyan
    foreach ($key in $BatchCatalog.Keys) {
        $b = $BatchCatalog[$key]
        Write-Host ("  {0,-3} = {1,-16} ({2,-11}, {3,2} 个)  [{4}]" -f $key, $b.Title, $b.Mode, $b.Packages.Count, $b.Note)
    }
    Write-Host "  组合示例: 1,2A,3 或 13（输入 2 默认只跑 2A，不会误删 2B 常用 App）"
    Write-Host "  D = 切换演练模式(当前: $(if ($DryRun) { '开' } else { '关' }))   L = 列出清单   Q = 退出"
    $sel = Read-Host "请选择"
}

if ($sel -eq 'D') {
    $DryRun = -not $DryRun
    Write-Host "已切换演练模式: $(if ($DryRun) { '开启(只读)' } else { '关闭(实操)' })" -ForegroundColor Yellow
    $sel = Read-Host "请输入要执行的批次（如 1,2A,3；Q 退出）"
}
if (-not $sel -or $sel -eq 'Q') { exit 0 }

if ($sel -eq 'L') {
    foreach ($key in $BatchCatalog.Keys) {
        $b = $BatchCatalog[$key]
        Write-Host "`n--- 批$key : $($b.Title) [$($b.Mode)] ---" -ForegroundColor Cyan
        $b.Packages | ForEach-Object { Write-Host "  $_" }
    }
    Wait-Exit; exit 0
}

$parsed = Parse-BatchSelection $sel
if ($parsed.Invalid.Count -gt 0) {
    Write-Host "[X] 包含无效批次选项：$($parsed.Invalid -join ', ')。有效值为：1, 2A, 2B, 3, 4, 5" -ForegroundColor Red
    Wait-Exit; exit 1
}
if ($parsed.Valid.Count -eq 0) {
    Write-Host "[X] 未选择任何有效批次。" -ForegroundColor Red
    Wait-Exit; exit 1
}

$chosenStr = $parsed.Valid -join ', '
if (-not $DryRun -and -not $Batch) {
    $confirm = Read-Host "确认执行批次 [$chosenStr]？(输入 yes 确认)"
    if ($confirm -ne 'yes') { Write-Host "已取消"; Wait-Exit; exit 0 }
}

# ---------- 执行 ----------
Write-Log "=== 开始 v2.0 设备=$market($model) ColorOS=$ver 版本=$disp 批次=[$chosenStr] ==="
$totalOk = 0; $totalSkip = 0; $totalBlock = 0; $totalFail = 0

foreach ($key in $parsed.Valid) {
    Assert-DeviceOnline "批$key 开始前"
    $b = $BatchCatalog[$key]
    $list = $b.Packages
    Write-Host "`n>>> 批$key : $($b.Title)（共 $($list.Count) 个，策略=$($b.Mode)）" -ForegroundColor Cyan
    if ($key -eq '2B') {
        Write-Host "  [!] 批2B 均为第三方商业 App，将逐项询问（默认保留）；卸载后回滚脚本无法自动恢复。" -ForegroundColor Yellow
    }

    $ok = 0; $skip = 0; $blocked = 0; $fail = 0
    foreach ($pkg in $list) {
        # 1. 运行时红线硬拦截
        $hitRule = Test-NeverTouch $pkg
        if ($hitRule) {
            Write-Host "  [BLOCKED] 命中红线规则 [$hitRule]，强制跳过: $pkg" -ForegroundColor Red
            Write-Log "[BLOCKED_REDLINE] $pkg (rule=$hitRule)"
            $blocked++; continue
        }

        # 2. 读取真实包状态
        $info = Get-PkgInfo $pkg
        if (-not $info.Exists -or -not $info.Installed) {
            Write-Host "  [-] 跳过（未安装）: $pkg" -ForegroundColor DarkGray
            if (-not $DryRun) { Write-Log "[SKIP] $pkg" }
            $skip++; continue
        }

        # 3. PERSISTENT 防误伤保护
        if ($info.IsPersistent -and ($pkg -notin $PersistentAllowlist)) {
            Write-Host "  [BLOCKED] 系统 PERSISTENT 守护进程，拒绝处理: $pkg" -ForegroundColor Red
            Write-Log "[BLOCKED_PERSISTENT] $pkg"
            $blocked++; continue
        }

        # 4. 默认输入法防锁死拦截
        if ($b.Mode -in @('uninstall', 'interactive') -and $script:DefaultImePkg -and ($pkg -eq $script:DefaultImePkg)) {
            Write-Host "  [BLOCKED] $pkg 是当前默认输入法！请先在系统设置中切换其他输入法后再卸。" -ForegroundColor Red
            Write-Log "[BLOCKED_DEFAULT_IME] $pkg"
            $blocked++; continue
        }

        # 5. 批 2B 逐项交互确认
        if ($b.Mode -eq 'interactive') {
            if ($DryRun) {
                $kind = if ($info.IsSystem) { '系统包' } else { '纯第三方包(不可install-existing恢复)' }
                Write-Host "  [DRY-RUN][2B-ASK] $pkg  -> 已安装 [$kind]，实操时将逐项询问是否卸载（默认保留）" -ForegroundColor Yellow
                $ok++; continue
            }
            $ans = Read-Host "  是否卸载已安装的第三方 App [$pkg]？(输入 y 卸载，回车默认保留)"
            if ($ans -ne 'y') {
                Write-Host "  [-] 用户保留: $pkg" -ForegroundColor DarkGray
                Write-Log "[KEEP_USER] $pkg"
                $skip++; continue
            }
            $r = Invoke-Uninstall $pkg $info
        }
        elseif ($b.Mode -eq 'uninstall') {
            $r = Invoke-Uninstall $pkg $info
        }
        else {
            $r = Invoke-Disable $pkg $info
        }

        if ($r -eq 'ok')   { $ok++ }
        elseif ($r -eq 'skip') { $skip++ }
        else { $fail++ }
    }

    Write-Host ">>> 批$key 完成: 处理 $ok / 跳过 $skip / 拦截 $blocked / 失败 $fail" -ForegroundColor Green
    $totalOk += $ok; $totalSkip += $skip; $totalBlock += $blocked; $totalFail += $fail
}

Write-Log "=== 结束：处理 $totalOk / 跳过 $totalSkip / 拦截 $totalBlock / 失败 $totalFail ==="

if ($DryRun) {
    Write-Host "`n[DRY-RUN 完成] 以上为只读模拟结果，未对手机做任何修改。" -ForegroundColor Yellow
} else {
    Write-Host "`n全部完成。请重启手机并观察 1-2 天：" -ForegroundColor Yellow
    Write-Host "  重点检查：通知栏 / 桌面小组件 / 闹钟 / 支付宝 / 指纹 / 来电 / 相机"
    Write-Host "  防复活提醒：请在软件商店关闭“WLAN 自动更新”，避免被系统静默更新复活。"
    Write-Host "  重启后补刀：运行 freeze-keep.ps1（或双击 补冻与巡检-启动.bat）"
    Write-Host "  一键回滚：  运行 rollback-coloros16.ps1（支持 -All 全部回滚）"
    Write-Host "  日志路径：  $LogFile"
}
Wait-Exit
