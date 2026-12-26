# Astra Plus Drive · 双摄、地图与巡检对接契约

日期：2026-12-19。本文由鸿蒙端实现和本机模拟服务共同验证。对应的真实车端 HTTP 服务已接入双摄、地图及自动任务，并通过模拟硬件离线测试。实车定位、运动、双摄硬件和检测模型联调仍待完成。继续使用 `python3 main.py --mode=phone`，与车端原有 `/api/v1` HTTP API 共存。

## 1. 状态与双摄

继续每 250 ms 请求 `GET /api/v1/status`，保留原有 bootId、mode、speed、moving、controlBusy、camera、lidar 等字段。下列字段为新增字段，老版本缺少它们时仍可连接原有单摄接口。

```json
{
  "bootId": "boot-unique-id",
  "mode": "phone",
  "speed": 40,
  "moving": false,
  "controlBusy": false,
  "camera": {"status":"live","frame_time":null,"age_ms":30},
  "cameras": {
    "astra": {"status":"live","frame_time":null,"age_ms":30},
    "orange_pi": {"status":"live","frame_time":null,"age_ms":40}
  },
  "lidar": {"status":"scanning","health":"OK","points":360,"nearest_mm":900,
    "front_nearest_mm":1200,"sector_90_mm":1100,"sector_270_mm":900,"age_seconds":0},
  "modelReady": true,
  "map": {"mapId":"704sdi-final-v1","pose":{"x":5.5,"y":2.5,"yaw":0.0,"age_ms":100}},
  "autonomy": {"operationId":"1710000000000-1","controlEpoch":0,"kind":"patrol","state":"running"},
  "detection": {"eventId":"evt-1","operationId":"1710000000000-1","label":"demo","message":"检测到巡检目标"}
}
```

- `cameras.astra` 为 Astra Plus 前向摄像头，`cameras.orange_pi` 为香橙派摄像头。两个状态独立，`live` 表示可读取新鲜视频，其他值均显示离线。旧服务只有 camera 时，按原 phone 模式 Astra Plus 单摄显示；模型及第二摄像头显示离线。
- `modelReady` 仅在检测模型已经加载并可处理帧时为 true。
- `GET /api/v1/camera/stream.mjpg?fps=30&frames=12&source=astra` 或 `source=orange_pi`。每个请求按指定视频源返回 MJPEG，沿用现有帧序号、短段和超时合同。帧序号在各自视频源内单调递增。未知 source 返回 400，视频源无法提供新鲜帧返回 503。单帧通过 GET /api/v1/camera/frame.jpg?source=astra 或 orange_pi 获取。
- `POST /api/v1/camera/captures` 接受 `{"source":"orange_pi"}` 或 `{"source":"astra"}`，响应保持 `{"captureId":"...jpg","url":"/api/v1/camera/captures/...jpg"}`。既有下载接口无需变化。未传 source 时沿用旧默认源。
- 视频切换请求只影响指定客户端的取流和截图，无需修改全局车端摄像头。切换时 App 主动结束手动控制及旧视频流，清空旧画面和帧序号，首帧恢复后才能移动。自动任务进行中须先停止任务再换摄像头。视频 2 秒看门狗保持原有行为。
- 横屏地图模式左侧固定上方 Orange Pi、下方 Astra Plus，右侧固定地图及导航控制。两路分别解码和刷新，主页当前摄像头请求 `fps=30&frames=12`，另一摄像头请求 `fps=15&frames=6`。离开地图、切回竖屏或断联时关闭第二路流；副摄像头串流失效时显示提示，地图导航在车端继续。竖屏地图保留单路预览与摄像头切换按钮。

## 2. 地图坐标与资产

App 内置从 `diagnostics/astra-room-final/floor-plan.png` 原图（1860×1520）裁切得到的地图区域（1445×1020），裁切框为左 170、上 265、右 1615、下 1285 像素。资源名为 `floor_plan.png`，物理地图坐标系及地图版本 `704sdi-final-v1` 保持一致。车端须部署同一坐标基准，地图 ID 不匹配时 App 不接受定位、不允许导航。

统一采用房间地图直角坐标系，单位米，x 向图右（东），y 向图上（北），yaw 单位弧度，零朝东，逆时针为正。像素坐标 u 向右、v 向下，App 中图片的绘制标定如下：

```text
u = 160 + 148 * x
v = 1014 - 148 * y
x = (u - 160) / 148
y = (1014 - v) / 148
```

此标定从 Final PNG 米制网格读取，属于当前展示图的像素标定。车端上线前须采用实际控制点核对图像与导航地图的坐标变换、朝向以及米制比例。展示图含结构补全，不应用作障碍物可通行判断。客户端按横竖屏视口等比适配裁切图像，屏幕坐标先还原为图像像素，再转换为米制坐标。地图固定展示，点击有效地图区域直接启动导航，重选目的地时先确认停止旧任务再启动新任务。

### 理论活动区域（2026-12-20）

用户在 704SDI 平面图上的红框是活动范围示意。当前 `entry/src/main/ets/services/room_activity.json` 使用一个连接的外轮廓 `outer` 和内障碍物多边形数组 `holes`，各顶点均为原米制坐标。外轮廓已依据最新红线微调，中央斜向凹口与外部不可通行区连通，因此当前 holes 为空。App 绘制连续半透明绿色区域，支持按需要显示内轮廓。地图点选必须位于外轮廓内且在所有内轮廓之外。点击其他位置只显示中文提示，正在执行的任务保持原状态。

独立车端仓库 `python/maps/room_activity.json` 使用相同的多边形数据。生产模拟模式以 0.05 m 栅格采样理论车体中心位置，内障碍物被排除，A* 可从右下起点规划至原 11 个标注区域的代表点。真实车端继续基于实测占据栅格、实际底盘半径和激光雷达判断通行条件，外轮廓及内障碍物的轮廓位置待现场核对。车端自动任务的 HTTP 错误代码以及终态可选 `code` 由 App 转为中文。

`map.pose` 为 null 表示未定位；非空必须包含有限的 x、y、yaw、age_ms。定位数据年龄大于 1500 ms 或超出图片范围时，App 隐藏车标并禁止开始新的导航，现有任务由车端安全停等、局部恢复定位。App 展示车端规划路线；车端负责判断目标和路径是否可通行。

「连接小车」页面并排监看双摄，下方地图显示当前定位及朝向。当 `map.localizationResetAvailable` 为 true、雷达就绪且底盘空闲时，可通过 `POST /api/v1/localization/reset` 发送 `bootId` 和 `controlEpoch` 触发全局重新定位。选择「地图选点」后点击地图，再确认选点，请求体额外包含米制 `positionHint: {x, y}`。车端在该点周围 1 米内搜索位置及完整朝向范围，按扫描匹配算法确认新位姿。响应 `reset: true` 和新的 `controlEpoch` 仅确认重置请求已执行，App 清除原车标并等待后续 `map.pose` 更新。选点仅用于定位先验，点击此地图不会发起导航。

## 3. 自动任务接口

地图导航和巡检共用以下 HTTP POST 接口（JSON 请求体/响应体）。每个任务绑定当次 `bootId` 和 App 生成的独立 `operationId`。两种任务互斥，手动、语音运动与车端自动任务也必须互斥。

| 路径 | 请求 | 成功响应 |
| --- | --- | --- |
| /api/v1/autonomy/start | bootId, controlEpoch, operationId, kind, mapId, goal、speed（仅 navigation） | operationId, kind, state:"running"（导航）或 "armed"（巡检） |
| /api/v1/autonomy/renew | bootId, controlEpoch, operationId, speed、seq（仅 navigation） | operationId, kind, state:"running" 或终态，可附 message |
| /api/v1/autonomy/stop | bootId, operationId, force、stopId（急停） | operationId, kind, state:"stopped", controlEpoch（急停） |

启动导航示例：

```json
{"bootId":"boot-unique-id","controlEpoch":0,"operationId":"1710000000000-1","kind":"navigation","mapId":"704sdi-final-v1","goal":{"x":5.4,"y":2.1},"speed":40}
```

导航速度 speed 为 0–100 的整数百分比。启动即进入 `running`，车端独立持续导航，包括 WLAN 断开及 App 退后台期间。每 600 ms renew 提交 `bootId`、`controlEpoch`、`operationId`、递增 `seq` 和当前速度；速度 0 暂停后允许显式恢复。重连时先查询状态，同一 boot 的运行任务通过原 ID 恢复监控，采用车端当前速度和序号。车端重新启动后解除旧任务身份。

巡检使用 `kind:"patrol"`，省略 goal 和 speed，维持 armed 状态和 1.2 s 租约，每 400 ms 续期。手动控制租约维持 600 ms。`arrived`、`failed`、`stopped` 是终态。

急停发送 `force:true` 和唯一 `stopId`，车端确认后更新 `controlEpoch`，阻止旧任务和会话再次驱动车辆。App 将未确认停车请求按车端地址保留，在网络恢复后优先重试相同 `stopId`，收到响应前显示「停车待确认」。新任务和手动会话采用最新控制代次。普通取消仍使用对应任务 ID。地图直接发起的导航在切换地图监看摄像头、退出地图或切换模式时请求取消。语音模式已提交的任务独立于麦克风及前台模式，暂停麦克风或切换模式不会取消任务；进入地图时继续显示该语音导航的目标、路径和速度，直到到达或明确停止。语音导航仍使用车端失联租约，后台或连接丢失时按原安全流程停车。失败的导航停车继续重试。WLAN 中断时手机不能立即传达停车命令，车端独立感知和碰撞防护持续运行。

地图接收 `map.pose`、`map.obstacles`、`map.localizationQuality`、`autonomy.goal`、`path`、`localPath`、`stateRevision`、`pathRevision`、`phase`、`targetSpeed` 和 `updateSequence`。蓝线展示全局路径，黄线展示当前候选运动轨迹，红框表示观测到的障碍物。离线时清除实时位姿、障碍物与局部轨迹，保留最后目标及全局路径以供参考。底盘故障、定位桥接限速和配置后的低电量状态可在地图界面提示。

## 4. 巡检通知

巡检复用地图模式布局。竖屏上方显示 Astra+，横屏左侧显示双摄，地图标出车位、当前巡检点和正在执行的规划路线。车端按 `patrol_points` 顺序规划并逐段行驶，`/api/v1/status` 的 `map.patrolRouteConfigured` 表示是否已配置巡检点，`autonomy.goal` 和 `autonomy.path` 表示当前段。巡检地图隐藏障碍物图层，车端继续依据现有雷达、占据图和底盘安全检查规划及避障。

巡检页以 250 ms 为周期请求 `GET /api/v1/detection`，使用 Astra+ 的归一化框绘制人员与置信度。仅在结果有效且新鲜时显示。`mapId` 与内置地图匹配时，有有效 `boxes[].position` 的人员会在地图上标记。坐标来自车端配对 RGB-D 和车体位姿投影，缺少有效测距时仍显示视频框。Orange Pi 辅助画面保持纯预览。

运行期间，`/api/v1/status` 的 `detection.operationId` 必须与当前巡检任务一致。App 按 `eventId` 去重，显示应用内通知并振动，地图面板保留最近一次告警。告警后继续执行巡检。退出模式、退后台或断联时停止续期，急停入口始终可用。

## 5. 本机模拟联调

模拟服务仅处理内存状态和合成 JPEG，不访问任何真实底盘、串口、相机或模型。需要 Python 3 与 Pillow，可使用工作区已有的 .venv-rgbd。

```bash
# 在 HarmonyOS 仓库运行
../.venv-rgbd/bin/python tools/mock-phone-api.py
# 在已连接手机和电脑之间建立反向端口
hdc rport tcp:18080 tcp:18080
# App 连接面板填写 http://127.0.0.1:18080
```

模拟服务展示不同颜色的视频源、两路摄像头及模型状态、模拟位置移动和一个巡检检测事件。停机和断开转发前，先在 App 停止自动任务并断开连接。实际路线规划、模型识别、传感器与底盘效果须在真实设备验证。

设备仓库也提供了使用正式 HTTP 服务代码的无车联调入口 `python3 main.py --mode=phone --simulate --phone-port 18080`，其中路径规划和自动任务状态机使用设备端实际实现。该模拟使用 11 个区域代表点，并提供合成检测框、置信度和地图坐标。启动及校准方式见设备仓库 `docs/PHONE_API.md`。

## 6. 官方 HDS 参考

- [HdsNavigation](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ui-design-hdsnavigation/) 的 titleBar menu maxCount 生成竖屏原生溢出菜单。
- [ArkUI Image](https://developer.huawei.com/consumer/en/doc/doccenter-references/api/ts-basic-components-image) 提供实际绘制范围，巡检检测框据此对齐等比视频区域。
- [hdsEffect](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ui-design-hdseffect/) 用于已有语音界面视效。


## 7. 既有可选语义解析接口

明确的语音指令继续由 App 本地语法处理。当前版本同时保留已有可选 `POST /api/v1/voice/parse` 客户端，实际模型部署及语义质量不属于本次手机联调。

请求为 `{requestId, text, context, currentSpeed}`。requestId 必须原样回传，text 最多 240 字符，context 最多 480 字符，currentSpeed 为 0–100 的整数。成功响应 `{ok: true, requestId, status, commands, question}`，status 为 ready 或 clarify。ready 的 commands 每步包含 kind、key、value、label；move 使用原有方向键及 500–10000 毫秒，speed 使用 0–100，speedStep 为 ±20，stop、capture、exit 的 value 为 0，非 move 的 key 为空。计划最多 8 步、总运动最多 30 秒。需要追问或能力不支持时均返回 clarify，使用空 commands，并通过 question 说明情况。未配置语义服务时返回非 2xx，例如 HTTP 503，App 继续支持本地指令。解析服务只生成计划，App 预览后必须经用户在 15 秒内确认才能执行。停车及取消优先在本地生效。
