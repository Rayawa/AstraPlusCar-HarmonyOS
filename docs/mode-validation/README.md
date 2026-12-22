# 2026-12-19 鸿蒙模式开发验证记录

测试使用连接 HDC 的 HarmonyOS 手机与本机模拟车端，真实小车不在现场。下节记录第一版界面验证，最后一节记录当日最终布局与安全区的复验，以最终版为准。

| 项目 | 结果 |
| --- | --- |
| HAP debug 构建与签名 | 通过 |
| HDC 覆盖安装及启动 | 通过，最终包支持自动旋转 |
| 竖屏 HdsNavigation 原生溢出菜单 | 连接、图库、更多，三个功能入口顺序正确，[截图](portrait-menu.jpg) |
| 独立双摄状态、雷达和模型状态 | 模拟车端在线/离线状态显示通过 |
| 竖屏摄像头切换 | Orange Pi 合成流正确显示，确认切换后视频序号独立，[截图](portrait-camera-switch.jpg) |
| 横屏布局及切换菜单 | 使用临时横屏构建检查左上摄像头按钮和右上三个入口，最终包恢复自动旋转。[切换后](landscape-camera-switch.jpg)、[菜单](landscape-menu.jpg) |
| 竖屏巡检 | 启动、续期、检测通知和停止成功，HDS 全局双边流光实际出现在屏幕两侧，[截图](portrait-patrol.jpg) |
| 横屏巡检 | 流光到达全屏边缘，顶部和底部的不同动画阶段可见，急停成功，[截图](landscape-patrol.jpg) |
| 地图模式 | HDS 独立导航页面，Final 原图加载成功，连接后显示位置与朝向。点选目标、模拟开始导航、位置变化、到达均通过。[选点](map-goal.jpg)、[到达](map-arrived.jpg) |
| 截图及图库 | 监看画面点击截图，模拟 API 保存及下载后显示在图库。测试完清除本次生成的单张模拟截图 |
| 控制、视频、语音离线回归 | 通过三套 Node 检查，新增地图坐标、过期位姿、双摄旧帧隔离和迟到自动任务启动取消覆盖 |

第一版地图曾包含缩放与拖动，最终版按需求移除了两种手势，固定显示并直接点选导航。语音真实识别、导航物理坐标、路径跟踪、双摄硬件、模型检测及急停的真实车端执行仍待现场验证。

本轮结束后停止模拟服务、移除本次反向端口、恢复手机原来的车端连接地址。接口文档见 [PHONE_API_MODES.md](../PHONE_API_MODES.md)。

## 同日地图布局与安全区复验

- 竖屏上方监看、下方固定地图，移除连接状态区域及缩放平移功能。导航栏和页面背景延伸一致，标题位于状态栏下方，底部状态、速度和急停位于系统手势区上方。[竖屏截图](map-redesign/portrait.jpg)。
- 横屏通过临时强制横屏的 HAP 验证满窗双栏结构。窗口避让区域由官方 Window API 获取并随变化刷新，地图及急停、速度、摄像头切换、返回均布局在净安全区域内。[横屏截图](map-redesign/landscape.jpg)。
- 竖屏布局树中地图标题 y=193–275 px、急停 y=2423–2549 px、速度文字 y=2599–2648 px，屏幕高度 2832 px。
- 横屏屏幕宽高 2832×1316 px，急停 y=942–1068 px、速度文字 y=1118–1167 px，未进入底部系统手势区域。
- 直接点选目标启动导航，导航期间切至 0 速度车标暂停；速度恢复为 79 时向目标移动，模拟到达后发送 stop。地图页的视频切换也通过。[速度 0](map-redesign/speed-zero.jpg)、[恢复速度](map-redesign/speed-moving.jpg)。
- 真实小车的目标点可通行判断、速度映射及停车仍需硬件联调。
- 语音模式仍使用 UI Design Kit 的 `hdsEffect.EffectType.DUAL_EDGE_FLOW_LIGHT`，本次改为挂载后明确启动、退出时停止，并通过屏幕混合保留正常页面内容。手机能进入语音聆听，但数次 HDC 截图未显示明显流光，实际显示效果尚未确认；巡检继续采用此前已在手机上确认的 HdsVisualComponent 自带背景双边流光。

## 同日 18:05–18:07 正式车端 API 无车联调

本轮使用设备仓库 `python/main.py --mode=phone --simulate --phone-port 18080`，由 HDC 反向端口连接鸿蒙手机。服务运行设备端实际 HTTP 接口，传感器、底盘和模型事件为模拟数据。

| 项目 | 结果 |
| --- | --- |
| 连接、状态与 Astra Plus 取流 | 通过，截图显示 28.7 FPS。[证据](production-sim/phone-astra.jpeg) |
| 切换 Orange Pi | 通过，截图显示 29.9 FPS。[证据](production-sim/phone-orange-pi.jpeg) |
| 手动前进与释放停车 | 通过，HTTP session、command、renew、stop 均返回 200，模拟位姿 x 从 5.500 m 变为 5.559 m，释放后 moving=false、controlBusy=false。 |
| 截图及手机图库 | 通过，当前 Orange Pi 图像由真实捕获和下载接口送达手机。[证据](production-sim/phone-capture.jpeg) |
| 地图导航、巡检、平板 UI | 手机切换为平板时本轮中断，Mac 可枚举平板 USB HDC 设备，HDC `list targets` 仍为空，尚待平板调试授权。 |

手机切换后原 HDC 转发已经消失，模拟车端确认停止运动并退出。手机图库中本轮生成的一张模拟截图尚待清理，App 的回环测试地址不写入上次车端地址偏好。

## 平板实机与正式车端模拟联调

使用 HDC 连接 HarmonyOS 平板，竖屏分辨率 1600×2560，横屏分辨率 2560×1600。车端继续运行设备仓库的正式 HTTP 服务模拟模式。

| 项目 | 实机结果 |
| --- | --- |
| 竖屏连接、双摄切换、截图及图库 | 通过，测试截图保存、查看和删除均成功。[预览](production-sim/tablet-portrait-astra.jpeg) |
| 竖屏地图 | 通过，速度为 0 暂停、恢复后到达 (6.48, 2.11)，不可达目标拒绝，急停成功。[暂停](production-sim/tablet-map-paused.jpeg)、[到达](production-sim/tablet-map-arrived.jpeg) |
| 横屏手动控制 | 通过，前进、左平移、释放停车及全屏安全区布局通过。[横屏主页](production-sim/tablet-landscape-home.jpeg) |
| 横屏地图双摄 | 上方 Orange Pi、下方 Astra Plus，主摄约 30 FPS、副摄约 20 FPS（解码统计）。修复第二画面首次刷新后冻结的问题，两路截图时间戳及位姿同时更新；切换主摄后固定排列及刷新仍正确。退出地图后服务日志仅保留主页当前视频源。 |
| 横屏导航 | 通过，从 (5.21, 1.55) 向 (7.01, 2.12) 移动，界面确认到达，服务状态 `moving=false`、`controlBusy=false`。[移动中](production-sim/tablet-fixed-dual-moving.jpeg)、[到达](production-sim/tablet-fixed-dual-arrived.jpeg)、[状态采样](production-sim/tablet-fixed-dual-nav.json) |
| 横竖屏巡检 | 通过，检测通知、全屏边缘流光、急停或巡检自然完成均通过。[竖屏](production-sim/tablet-patrol-clean.jpeg)、[横屏](production-sim/tablet-patrol-landscape-final.jpeg) |
| 导航中网络中断 | 移除 HDC 测试端口后，模拟车端约 1.196 秒采样到租约超时停车，位置保持不变；恢复转发后双路预览重连且旧任务未恢复。[离线画面](production-sim/tablet-disconnected.jpeg)、[状态采样](production-sim/tablet-network-loss.json) |
| 巡检中切到后台 | 通过，正在运行的巡检停止，服务状态 `moving=false`、`controlBusy=false`。[状态采样](production-sim/tablet-after-background.json) |

最终版 HAP 构建、签名、HDC 覆盖安装及三套 Node 回归通过。最终版横屏双路画面已再次确认，平板仍处于横屏，最新竖屏地图摄像头切换及在地图页内旋转的实机回归待补测。

本轮验证使用合成摄像头图像、模拟位姿及巡检事件。实际摄像头、车载网络、模型识别、定位和底盘运动仍待真实小车联调。语音实际识别未在平板进行。

## 2026-12-20 理论活动区域与中文提示

以用户标注的 11 个红框为参考录入米制区域，App 实际显示绿色边界和理论可活动区域图例。点击非绿色区域显示中文提示，正在执行的目标不受影响。生产模拟模式使用相同区域及 5 段短连接测试理论车体中心路径；离线 A* 验证从右下起点到所有 11 个区域中心均有可行路径。

- HAP 构建、安装和竖屏真机显示通过。[区域边界](activity-regions/regions.jpg)
- 点击非绿色位置，提示“请点击绿色理论可活动区域”。[中文提示](activity-regions/invalid-target.jpg)
- 使用真实 HTTP 服务与模拟底盘，车标从 (5.50, 2.50) m 出发到左侧约 (2.56, 2.79) m，再到左上约 (1.73, 5.86) m。到达后 App 显示“已到达目的地”，两次远端状态均为 moving=false、controlBusy=false，自动任务已停止。[左上到达](activity-regions/upper-arrival.jpg)
- 控制/地图、语音、MJPEG 三套离线检查通过；车端导航离线测试和生产 HTTP 模拟测试通过。未进行真实车辆运动或标定，横屏新增区域图层尚未单独真机复验。模拟端口已清理。

## 理论活动区域轮廓修正

红框属于示意范围。已将显示与点选改为单个连续外轮廓，并按地图中央深色障碍物初步标出内多边形，模拟栅格采用相同的外轮廓和内轮廓。上节矩形截图属于历史记录。原 11 个位置的路径测试及内部障碍拒绝测试通过，HAP 编译并安装成功。当前 HDC 设备锁屏，未完成真机界面复查。

按最新红线微调左上、中央斜向避让、下侧家具及右下缺口，移除被斜向凹口包入外部不可通行区的独立内轮廓。理论区域保持连通，原代表点及变更边界测试通过。

## 2026-12-21 平板 5 模式接口冒烟复验（无车模拟）

使用 HarmonyOS 平板（`6MFBB26126200991`，竖屏 1600×2560）通过 HDC 反向端口连接本机 `python/main.py --mode=phone --simulate --phone-port 18080`。按用户指示重点核验跨端接口连通性与各模式核心状态，未进行全量横竖屏旋转复测。

- 离线检查：`check-camera-stream.cjs`、`check-phone-control.cjs`、`check-voice-control.cjs` 全部通过；`room_activity.json` 与车端完全一致。
- HAP 构建与安装：debug 签名包 `entry-default-signed.hap` 构建成功并覆盖安装至平板。
- 连接与状态接口（`GET /api/v1/status`）：四项在线指示（`Astra Plus`、`Orange Pi`、`雷达`、`模型`）显示正常，模拟视频流约 29.6–30.5 FPS。[连接面板](tablet-5mode/t_connected.jpeg)
- 双摄切换与截图图库 API：驾驶模式切换至 `Orange Pi` 约 29.9 FPS，触发截图下载并在图库显示，测试截图已长按删除。[Orange Pi](tablet-5mode/t_drive_opi.jpeg)、[图库](tablet-5mode/t_gallery.jpeg)
- 建模模式：`704sdi-final-v1` 3D 模型与实时传感器字段（`Astra Plus RGB-D 在线`、`雷达前方 1400 mm`）正常显示。[建模](tablet-5mode/t_mode0_model.jpeg)
- 地图导航 API：`room_activity.json` 连续绿色活动区与车标显示正常；点击绿色区域发起导航，车端进入 `running`（`moving=true`、`controlBusy=true`），模拟位姿从 `(5.50, 2.50)` 移动至 `(5.85, 2.53)` m；点击“停车 · 急停”后状态变为 `stopped`（`moving=false`、`controlBusy=false`）。[地图初始](tablet-5mode/t_mode1_map.jpeg)、[导航中](tablet-5mode/t_map_nav.jpeg)
- 语音模式：正常弹出系统麦克风权限请求（本轮选择“不允许”，未授予麦克风权限），面板边缘 `VoiceModeGlow` 青粉流光在 HDC 截图中清晰可见；真实语音识别待现场授权后验证。[语音](tablet-5mode/t_mode3_voice.jpeg)
- 巡检模式 API：点击“开始巡检”进入 `running` 并接收模拟检测事件 `模拟巡检目标事件`，`PatrolModeGlow` 流光正常显示；点击“停车 · 急停”后恢复 `stopped`（`moving=false`、`controlBusy=false`）。[巡检运行](tablet-5mode/t_mode4_patrol.jpeg)

测试结束已断开 App、停止模拟服务、移除 `hdc rport` 转发并清理临时截图文件。真实双摄、雷达、定位、WLAN 流畅度与实车运动仍待后续第二、三部分联调。

## 2026-12-21 实车上电静止联调（鸿蒙端 ↔ 真车，零运动指令）

真车 `192.168.8.204:8080`（`astra-phone.service`）与鸿蒙端（通过无线 HDC 连接的真机 `192.168.8.150:44401`，分辨率 1316×2832，手机端）在同一局域网完成静止联调。全程未发送任何移动或自主任务启动指令，结束时 `moving=false`、`controlBusy=false`。

- 车端基线核对：`navigation.py`、`lidar_localization.py`、`live_navigation.py`、`phone_mode.py` 及 `/etc/astra-navigation-field-test.json` 的 SHA-256 与本地设备仓库一致；`localization.conf` 指向该配置；`bootId` 为 `64b54ca8739b49509762f51ab87133ae`。[状态采样](real-car-stationary/car-status.json)
- 连接与四项真实状态：`Astra Plus` 在线、`Orange Pi` 在线、`雷达` 在线、`模型` 离线（`modelReady: false`），连接面板同时显示两路真实实时画面（`Astra Plus 16 FPS`、`Orange Pi 19 FPS`）。[连接面板](real-car-stationary/real_connected.jpeg)
- 真实双摄、雷达警示 HUD 与截图图库：驾驶模式 `Astra Plus` 约 `29.1 FPS`、切换 `Orange Pi` 约 `18 FPS`；预览叠加真实雷达弧形预警（`前 0.50 m`、`右 0.20 m` 贴合右侧黑皮沙发）；点击预览成功拍摄并下载 `Orange Pi` 实拍图 `2026-12-21 20:24:13` 至图库。[Astra Plus](real-car-stationary/real_drive_astra.jpeg)、[Orange Pi](real-car-stationary/real_drive_opi.jpeg)、[图库](real-car-stationary/real_gallery.jpeg)
- 建模模式：`704sdi-final-v1` 3D 模型与真实传感器状态正常显示（`Astra Plus RGB-D 在线`、`雷达前方 502 mm`）。[建模](real-car-stationary/real_mode0_model.jpeg)
- 静止地图定位与边界保护：地图正确显示连续绿色理论可活动区及实时车标（采样位姿 `x=4.97 m, y=1.28 m, yaw=0.19 rad, age_ms=127–202`；早期采样亦曾出现 `(5.29, 1.22, yaw=0.51)` 及短暂 `pose: null`，与右侧 `sector_90_mm=195 mm` 近距离遮挡相关，待实车绝对误差标定）。点击绿色区域外黑色空白区域后界面提示“请选择绿色理论可活动区域”，未触发导航，`moving=false`、`controlBusy=false`。[地图定位](real-car-stationary/real_mode1_map.jpeg)、[越界点击](real-car-stationary/real_map_invalid_toast.jpeg)
- 巡检模式降级保护：正确显示 `巡检模型离线`、`模型 离线`，未启动巡检任务。[巡检](real-car-stationary/real_mode4_patrol.jpeg)
- 真实 WLAN 视频稳定性（Mac 侧 15s × 2 采样，[原始数据](real-car-stationary/wlan-stream-metrics.json)）：`astra` 平均 **27.37 FPS**（410 帧，8.69 MB，P50 `32.6 ms`、P95 `74.0 ms`、最大 `1092.0 ms`、0 错误）；`orange_pi` 平均 **10.47 FPS**（157 帧，3.15 MB，P50 `50.7 ms`、P95 `87.2 ms`、1 次 `timed out` 最大 `7257.2 ms`）。

备注：图库中仍保留 1 张历史模拟测试图（`2026-12-19 18:06:20`），未做擅自删除。实车运动控制、速度/制动标定、跨区域导航及动态避障绕行待第三部分经操作者确认后执行。

## 2026-12-21 实车运动闭环联调（鸿蒙手机 ↔ 真车，进行中）

操作者确认安全条件后，先核验车端重启状态并重新启动 `astra-phone.service`（`bootId: c49ea846d7f142598bd93d6adec504e8`）。起测前实车位姿 `(6.18, 1.87, yaw=0.06 rad)`，前方净空 `2.22 m`、左侧 `0.76 m`、右侧 `1.37 m`。[起测状态](real-car-motion/preflight-status.json)、[前向实拍](real-car-motion/preflight_astra.jpg)

- 手动模式短距运动与松手停车（[记录](real-car-motion/manual-checks.json)）：
  - `前进`（速度 40）：位姿从 `(6.176, 1.875)` 移至 `(6.274, 1.875)` m（+9.8 cm，前方测距 `2224 → 2144 mm`），松手后 0.3 s 采样 `moving=false`、`controlBusy=false`。
  - `右平移`（经 `uitest longClick` 触发）：位姿从 `(6.274, 1.875)` 变为 `(6.206, 1.873)` m（`Δx=-6.7 cm, Δy=-0.2 cm`），松手后 0.3 s `moving=false`、`controlBusy=false`（实际运动方向与预期横向右移不一致，待现场核对摇杆触控区域或底盘响应）。
- 地图模式实车导航与 **1200 ms 断联看门狗保护**（[过程采样](real-car-motion/map-nav-arrival.json)）：
  - 点选绿色区域内 `(7.00, 1.87)` 发起导航，小车沿直线平滑前进：`(6.225, 1.874) → (6.829, 1.875)` m（`+60.4 cm`，横向 `y` 偏差仅约 `1–5 mm`，前方测距 `2224 → 1632 mm`）。[导航前](real-car-motion/motion_map_before.jpeg)、[运行中](real-car-motion/motion_map_running.jpeg)
  - 距目标约 17 cm 时（`t=18.64 s`）局域网出现抖动（画面降至 `1.6 FPS`），车端 **自动任务连接超时保护触发**，返回 `state: "stopped"`、`message: "自动任务连接超时，已停止"`、`moving=false`、`controlBusy=false`。[超时停车截图](real-car-motion/motion_map_arrived.jpeg)
- 中断与待补项：随后 `192.168.8.204` 与手机无线 HDC（`192.168.8.150:44401`）同时不可达（Mac 仍处于 `192.168.8.163`），尚未发送下一条导航命令。操作者确认车载 Wi-Fi 模块存在偶发自动断联的硬件局限，当前以车端看门狗安全停车与 App 重连策略缓解。网络恢复后待补测：**短距到达（`arrived`）、速度 0 暂停与恢复、急停、退后台停车不自恢复**。
