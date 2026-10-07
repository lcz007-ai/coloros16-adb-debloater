# ColorOS 16 ADB 精简工具包

无需 root，纯 ADB 的一加 ColorOS 16 系统应用精简方案：**分批精简 + 一键回滚 + 重启补冻**，内置红线保护，防止误删关键组件。

> 实测机型：**一加 Ace 5 Pro（PKG110）**，ColorOS 16 `PKG110_16.0.10.500(CN01)`
> 其他机型/版本请先看清清单再执行，出问题请用回滚脚本。

## ⚠️ 免责声明

- 精简系统应用**有风险**：可能导致个别功能异常，极端情况下影响 OTA 升级
- **ColorOS 大版本 OTA 升级前，建议先全部回滚**，升完再精简
- 批 5 属谨慎档，新手不要盲跑；所有包在执行前都会先自动备份清单
- 使用本工具包产生的一切后果由使用者自行承担

## 文件说明

| 文件 | 用途 |
|---|---|
| `精简-启动.bat` | 双击启动（自动选 pwsh / PowerShell 5.1） |
| `clean-coloros16.ps1` | 执行脚本：备份 → 分批精简 → 记日志 |
| `rollback-coloros16.ps1` | 回滚脚本：按最新日志一键精确还原 |
| `freeze-keep.ps1` | 补冻脚本：重启后检查冻结状态，失效自动重新 suspend |

## 快速开始

1. 手机：设置 → 关于手机 → 连点版本号 7 次 → 开发者选项 → 开启 **USB 调试**
2. 数据线连电脑，手机弹窗点"允许 USB 调试"
3. 双击 `精简-启动.bat`
4. 先输 `L` 看清单，再按批次执行。**建议节奏：`1` → 重启观察 1 天 → `2` → 观察 → `3` → 按需 `4`/`5`**
5. 出现任何异常：运行 `rollback-coloros16.ps1` 一键还原，或恢复出厂兜底

## 批次说明

| 批次 | 内容 | 方式 | 风险 |
|---|---|---|---|
| 1 | 广告/统计/遥测（14 个） | 卸载，失败自动降级禁用→冻结 | 低 |
| 2 | 预装第三方（34 个） | 卸载 | 低（未装的自动跳过） |
| 3 | AI/智慧服务/负一屏（12 个） | 仅禁用 | 低；不用 AI 可禁 |
| 4 | 功能组件（21 个） | 仅禁用 | 按需：对应功能会失效 |
| 5 | 谨慎档（18 个） | 仅禁用 | 定位精度/浏览器/快应用等受影响 |

## 红线（脚本内置，绝不处理）

- 所有 `overlay` 资源层（指纹动画/刘海形态/主题）——禁错会显示异常
- 手机管家/安全守护/权限管理/通知管理——禁了设置页易闪退
- `fido.fido2client`（银行/Passkey）、`screenshot`、`securitykeyboard`
- `systemui`、`weather2`、`calendar`、闹钟、计算器、录音、红外
- `appplatform`（有黑屏案例）、`encryption`（私密保险箱）、`ota`/`romupdate`（安全补丁）

## ColorOS 16 权限保护实测（一手踩坑结论）

对欢太核心服务包（`com.coloros.bootreg` / `com.heytap.openid` / `com.heytap.htms` 等），ColorOS 16 做了分级保护：

| 操作 | 结果 |
|---|---|
| `appops set <pkg> RUN_ANY_IN_BACKGROUND ignore` | ❌ `uid 2000 does not have android.permission.MANAGE_APP_OPS_MODES`（shell 无写权限，只能读） |
| `pm disable-user --user 0 <pkg>` | ❌ 命令返回 `new state: enabled`，**被系统静默拒绝**（对非保护包如 `childrenspace` 则正常生效） |
| `pm suspend --user 0 <pkg>` | ✅ 可用，但**重启后可能被系统重置**回 enabled |

**对策**：用 `pm suspend` 冻结 + 重启后跑一次 `freeze-keep.ps1` 自动补冻（只补失效的包，2 秒完成）。

另：`getprop ro.serialno` 在 ColorOS 16 返回的是 ADB 设备 ID 而非真实 SN，验机请拨 `*#06#` 对比后壳标签。

## 实测效果（优化后一周）

- 连续运行 3 天+ 无重启，dropbox 零崩溃零 ANR
- wakelock 耗电降至 15.6 mAh/充电周期，后台唤醒明显克制
- 存储释放约 1–2 GB（视机型预装情况）

## 已知无害现象

- 个别包提示"未安装"——机型差异，自动跳过即可
- 禁用状态重启后 `pm list` 可能显示 default，但实际不运行（以 `dumpsys package` 的 `enabled=` 为准）
- 批 1 禁 `com.heytap.mcs` 后，依赖欢太推送的小众 app 通知可能延迟（微信等大厂不受影响）
- 批 2 卸搜狗定制输入法前，先把默认输入法换成别的

## 建议

- 每次重启手机后顺手跑一次 `freeze-keep.ps1`
- OTA 升级前先回滚全部
- 包清单整合自社区 debloat 资源 + 本机逐包实测，欢迎 issue 反馈其他机型的兼容性

## License

[MIT](LICENSE)
