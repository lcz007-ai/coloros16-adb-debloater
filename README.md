# ColorOS 16 / 17 ADB 精简工具包（v2.0）

无需 root，纯 ADB 的一加 ColorOS 16 / 17 系统应用精简方案：**风险递进分批 + 运行时红线硬拦截 + 全量精确回滚 + 重启/更新后状态巡检与组合压制**。

> 实测机型：**一加 Ace 5（`PKG110`）**，已实测覆盖 **ColorOS 16**（`PKG110_16.0.10.500(CN01)`）与 **ColorOS 17 / Android 17**（`PKG110_17.0.0.105(CN01)`）。  
> 其他一加 / OPPO 机型与版本同样可用，建议先用 `-DryRun`（演练模式）只读预演再执行。

## ⚠️ 免责声明

- 精简系统应用**有风险**：可能导致个别功能异常，极端情况下影响 OTA 升级
- **ColorOS 大版本 OTA 升级前，建议先全部回滚**（`回滚-启动.bat` 选全部日志，或 `.\rollback-coloros16.ps1 -All`），升完再精简
- 批 `2B`（第三方商业 App）为纯 `/data/app` 包，**卸载后回滚脚本无法自动装回**，脚本已改为逐项询问且默认保留
- 批 `5` 属谨慎档，新手不要盲跑；执行前脚本会自动备份当前包清单至桌面 `手机优化历史`
- 使用本工具包产生的一切后果由使用者自行承担

## 文件说明

| 文件 | 用途 |
|---|---|
| `精简-启动.bat` | 双击启动精简脚本（自动选 `pwsh` / Windows PowerShell 5.1） |
| `回滚-启动.bat` | 双击启动回滚脚本（支持单次最新或一键合并回滚全部历史日志） |
| `补冻与巡检-启动.bat` | 双击启动巡检与补刀菜单（只读体检 / 重启补冻压制 / 重禁复活包） |
| `clean-coloros16.ps1` | 精简主脚本：备份 → 运行时红线/PERSISTENT/默认输入法硬拦截 → 分批处理 → UTF-8 日志（支持 `-DryRun`） |
| `rollback-coloros16.ps1` | 回滚脚本：精确还原 `[UNINSTALL]` / `[DISABLE]` / `[SUSPEND]`，支持 `-All` 与 `-DryRun` |
| `freeze-keep.ps1` | 巡检与补刀脚本：聚合历史日志与实机状态，执行 `suspend` + 退 Doze 白名单 + 受限桶 + `force-stop` 组合压制，并揪出被系统/商店自动更新复活的包 |
| `test-lists.ps1` | 本地静态自检脚本（免连手机）：校验 UTF-8 BOM、语法、批间去重与红线零交集 |

## 快速开始

1. **安装 ADB**：下载官方 Android Platform-Tools 并加入系统 `PATH`（命令行输入 `adb version` 有输出即可）
2. **手机开启 USB 调试**：设置 → 关于本机 → 版本信息 → 连点版本号 7 次 → 返回系统与更新 → 开发者选项 → 开启 **USB 调试**
3. **连接并授权**：用支持数据传输的原装/正规数据线连电脑，解锁手机并在弹窗点击 **“允许 USB 调试”**（建议勾选一律允许）
4. **先演练再分批**：双击 `精简-启动.bat`，可先输 `D` 开启只读演练或输 `L` 看清单，再按节奏执行：  
   **推荐节奏：`1` → 重启观察 1 天 → `2A` → 观察 → `3` → 按需 `2B`/`4`/`5`**
5. **防止自动复活（关键）**：在手机 **软件商店 → 我的 → 设置 → 关闭“WLAN 自动更新”**，系统更新设置里关闭系统应用静默自动更新
6. **重启后补刀 / 异常回滚**：每次重启或更新后双击 `补冻与巡检-启动.bat`；遇异常或 OTA 前双击 `回滚-启动.bat`

## 批次说明

| 批次 | 内容 | 方式 | 风险与说明 |
|---|---|---|---|
| `1` | 广告/统计/遥测（20 个） | 卸载，失败降级禁用 → 冻结+压制 | 低；含实测 DMYK 采集 `regservice`、每15/30分钟上报的 `network.drs` 等 |
| `2A` | OEM 预装冗余应用（22 个） | 卸载 | 低；含一加社区/商店/微软互联/预装输入法（自动拦截当前默认输入法） |
| `2B` | 预装第三方商业 App（16 个） | **逐项询问（默认保留）** | 防误删正在用的小红书/抖音/美团/拼多多；纯第三方卸后需从商店重装 |
| `3` | AI/智慧服务/负一屏（15 个） | 仅禁用 | 低；含小布语音 `speechassist`、AON 视觉、识屏直达、AI 套件与负一屏 |
| `4` | 按需功能组件（26 个） | 仅禁用 | 按需；含流体云/智慧建议 `pantanal.ums`、情景服务、跨屏互联、侧边栏等，对应功能会失效 |
| `5` | 谨慎档（20 个） | 仅禁用 | 高；影响网络定位精度、浏览器、快应用全家桶、穿戴配件（用 OPPO/一加耳机手表切勿禁 `heytap.accessory`）；`instant.card` 为流体云渲染服务，想保留流体云勿选 |

> 组合输入示例：输入 `1,2A,3` 或 `12A3`。直接输入 `12` 时默认映射为 `1 + 2A`，**绝不会**自动跑 `2B` 误删你正在用的商业 App。

## 红线（运行时硬拦截，绝不处理）

脚本不仅在开头提示，还会在**执行每个包之前做运行时硬校验**（含 `*overlay*` 通配与系统 `PERSISTENT` 守护进程检测，命中即强行拒绝）：

- 所有 `overlay` 资源层（指纹动画/刘海形态/主题）——禁错会显示异常
- **`com.oplus.athena`**（ColorOS 墓碑冻结与内存压缩核心引擎，v2.0 已从批 5 移入红线，禁了反而费电）
- `com.oplus.subsys` / `com.oplus.exsystemservice` / `com.oplus.olc`（`PERSISTENT` 系统核心守护）
- 手机管家 / 安全守护 / 安全中心 / 权限管理 / 通知管理 / 电池核心
- `fido.fido2client`（银行/Passkey）、`screenshot`、`securitykeyboard`、`appplatform`、`encryption`
- `systemui`、`incallui`、`providers.media*`、`packageinstaller`、天气、日历、便签、闹钟、计算器、录音、红外
- `ota` / `romupdate` / `sau` / `sauhelper`（安全补丁与核心组件热更新通道）

## ColorOS 16 / 17 实测机制结论（一手踩坑）

在一加 Ace 5（`PKG110`）ColorOS 16 与 ColorOS 17（Android 17）真机上的实测结论：

1. **欢太核心包的分级保护**：对 `com.coloros.bootreg` / `com.heytap.openid` / `com.heytap.htms` / `com.heytap.quicksearchbox` 等包：
   - `appops set <pkg> RUN_ANY_IN_BACKGROUND ignore` → ❌ shell (`uid 2000`) 无 `MANAGE_APP_OPS_MODES` 权限
   - `pm disable-user --user 0 <pkg>` → ❌ 返回 `new state: enabled` 或 `new state: default`（被系统静默拒绝，不进入 `disabled-user`）
   - `pm suspend --user 0 <pkg>` → ✅ 可用，但 **重启后可能被重置为 `false`**
2. **仅 `pm suspend` 关不住后台进程（v2.0 实机发现）**：
   - 真机实测 `com.heytap.pictorial`、`com.nearme.instant.platform` 在 `suspended=true` 状态下**依然常驻后台占 120–160 MB 内存并触发唤醒**（因为仍在 Doze `user,` 白名单且位于豁免桶 `5`）。
   - **v2.0 对策**：`suspend` 同步组合 **`cmd deviceidle whitelist -<pkg>` + `am set-standby-bucket <pkg> restricted` + `am force-stop <pkg>`**，并逐项校验实际状态。
3. **静默自动更新“复活”机制（v2.0 实机发现）**：
   - 即使你禁用了 `com.heytap.mcs`、`com.coloros.assistantscreen`、`com.oplus.aiunit`、`com.oplus.appdetail` 等包，**`com.heytap.market`（软件商店）和 `com.oplus.sau`（系统组件更新）** 仍会在后台将其覆盖更新至 `/data/app`（`UPDATED_SYSTEM_APP`）并**重新启回 `enabled=0`**（真机实测 `com.heytap.mcs` 复活后 5 天内触发 **2492 次 Alarm 唤醒**，排全机第一）。
   - **v2.0 对策**：关闭商店自动更新 + 定期运行 `freeze-keep.ps1 -CheckOnly` 巡检复活包，必要时加 `-ReapplyRevived` 一键重禁。
4. **流体云（实时活动胶囊）依赖链与开关（2026-12-25 真机逆向实测）**：
   - 通知类胶囊（第三方通知接管）与媒体类胶囊（音乐等 MediaSession）都依赖 `com.nearme.instant.card`（`/product/app/CardService`，流体云 Seedling 卡片公共渲染服务）——**冻结它 = 全部流体云卡片消失**，SystemUI 日志会反复尝试唤醒失败。包名像快应用卡片，实为流体云渲染底座（批 5 注释已勘误）。
   - 媒体胶囊另有独立开关 `mediaControllerSetting`：SystemUI 仅在启动时经 `content://com.oplus.pantanal.ums.statictis`（`queryFluidCloud`，媒体 serviceId `268452006`）查询并缓存，重试耗尽会回退默认 `false`。该 provider 需 `com.oplus.permission.safe.ASSISTANT` 权限，**ADB shell 无法读写**；管理入口 `am start -a com.android.settings.action.MINI_CAPSULE`（设置 → 通知与状态栏 → 流体云/胶囊管理，含 per-app 开关列表），开关改动会经 observer 触发 SystemUI 重查。
   - **不用流体云的推荐姿势**：批 4 禁 `pantanal.ums` + `sceneservice`（`disable-user` 生效，重启不重置）+ 批 5 处理 `instant.card`（disable 被保护拒绝，`pm suspend` 可行，重启可能重置，跑 `freeze-keep.ps1` 补刀）。真机实测三件套处理后进程归零、`dropbox` 0 崩溃 0 ANR；所有流体云形态随之消失，属预期。
   - **`pantanal.ums` 无法彻底杀死（2026-12-25 实测极限）**：即使 `suspended=true` + 移除其通知监听资格（`settings put secure enabled_notification_listeners`）+ `force-stop`，SystemUI（`seedling_client_notification` 通道）与你保留的负一屏（`assistantscreen.AlwaysPuller`）仍会以 binder 常驻绑定其 `CardComponentService` 在几秒内拉起进程（“负一屏卡片数据源就是 UMS”）；组件级 `pm disable` 亦被拒（`Shell cannot change component state`）。**无 root 的最优解**：接受它以 suspended + 无监听 + restricted 桶的压制态常驻（约 220 MB，原 416 MB），重启后跑 `freeze-keep.ps1` 补刀。
5. 另：`getprop ro.serialno` 在 ColorOS 返回的是 ADB 设备 ID 而非真实 SN，验机请拨 `*#06#` 对比后壳标签。

## 小白 ADB 连接排查指南（解决“未检测到已授权设备”）

如果运行脚本提示未检测到设备或 `unauthorized`，按顺序检查：

1. **先确认装了 ADB**：按 `Win+R` 输入 `cmd` 回车，运行 `adb devices`。如果提示 `'adb' 不是内部或外部命令`，需要先下载 [Android Platform-Tools](https://developer.android.com/tools/releases/platform-tools) 解压并把目录加到系统环境变量 `Path`。
2. **换数据线 / USB 接口**：很多充电线没有数据线芯；优先用原装线直插主板后置 USB 口，避免通过扩展坞。连接后在手机下拉通知栏把 USB 用途切到 **“传输文件”**。
3. **重触发授权弹窗**：如果 `adb devices` 显示 `unauthorized`（未授权），解锁手机看屏幕是否弹出“允许 USB 调试”；若没弹窗，在开发者选项里点 **“撤销 USB 调试授权”**，关闭再重开 USB 调试并重插数据线。
4. **避免同时连模拟器或其他手机**：电脑开了安卓模拟器（雷电/MuMu/WSA）会导致出现多台设备，先关掉模拟器，或用命令行加 `-Serial <设备ID>` 指定手机。
5. **Windows 驱动问题**：打开设备管理器若看到黄色感叹号的 `ADB Interface`，通过 Windows Update 可选更新安装 Android ADB 驱动，或安装一加/OPPO 官方 USB 驱动。

## 命令行高级用法

```powershell
# 只读演练（不修改手机任何包，预览批1、2A、3的精确执行计划）
.\clean-coloros16.ps1 -DryRun -Batch 1,2A,3

# 纯只读巡检（检查重启失效的 suspend、仍在跑的后台、被商店/SAU 复活的包）
.\freeze-keep.ps1 -CheckOnly

# 重启/更新后一键补冻压制 + 重禁复活包 + 顺便防动画缩放回弹到 1.0
.\freeze-keep.ps1 -ReapplyRevived -AnimScale 0.5

# OTA 升级前一键合并回滚全部历史日志（可先加 -DryRun 预览）
.\rollback-coloros16.ps1 -All -DryRun
.\rollback-coloros16.ps1 -All

# 本地静态自检（改清单或提 PR 前跑一遍）
.\test-lists.ps1
```

## License

[MIT](LICENSE)
