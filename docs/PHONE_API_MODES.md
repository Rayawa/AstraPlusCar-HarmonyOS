# Astra Plus Drive · 双摄、地图与巡检对接契约

日期：2026-12-19。本文由鸿蒙端实现和本机模拟服务共同验证。车端生产接口尚待实现和实车联调。继续使用 `python3 main.py --mode=phone`，与车端原有 `/api/v1` HTTP API 共存。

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
  "autonomy": {"operationId":"1710000000000-1","kind":"patrol","state":"running"},
  "detection": {"eventId":"evt-1","operationId":"1710000000000-1","label":"demo","message":"检测到巡检目标"}
}
```

- `cameras.astra` 为 Astra Plus 前向摄像头，`cameras.orange_pi` 为香橙派摄像头。两个状态独立，`live` 表示可读取新鲜视频，其他值均显示离线。旧服务只有 camera 时，按原 phone 模式 Astra Plus 单摄显示；模型及第二摄像头显示离线。
- `modelReady` 仅在检测模型已经加载并可处理帧时为 true。
- `GET /api/v1/camera/stream.mjpg?fps=30&frames=12&source=astra` 或 `source=orange_pi`。每个请求按指定视频源返回 MJPEG，沿用现有帧序号、短段和超时合同。帧序号在各自视频源内单调递增。未知 source 返回 400，视频源无法提供新鲜帧返回 503。单帧通过 GET /api/v1/camera/frame.jpg?source=astra 或 orange_pi 获取。
- `POST /api/v1/camera/captures` 接受 `{"source":"orange_pi"}` 或 `{"source":"astra"}`，响应保持 `{"captureId":"...jpg","url":"/api/v1/camera/captures/...jpg"}`。既有下载接口无需变化。未传 source 时沿用旧默认源。
- 视频切换请求只影响指定客户端的取流和截图，无需修改全局车端摄像头。切换时 App 主动结束手动控制及旧视频流，清空旧画面和帧序号，首帧恢复后才能移动。自动任务进行中须先停止任务再换摄像头。视频 2 秒看门狗保持原有行为。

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

`map.pose` 为 null 表示未定位；非空必须包含有限的 x、y、yaw、age_ms。定位数据年龄大于 1500 ms 或超出图片范围时，App 隐藏车标、禁止开始导航并取消正在运行的导航。不能到达的目标点由车端依据真实占据地图拒绝，App 不进行路径规划或显示规划路径。

## 3. 自动任务接口

地图导航和巡检共用以下 HTTP POST 接口（JSON 请求体/响应体）。每个任务绑定当次 `bootId` 和 App 生成的独立 `operationId`。两种任务互斥，手动、语音运动与车端自动任务也必须互斥。

| 路径 | 请求 | 成功响应 |
| --- | --- | --- |
| /api/v1/autonomy/start | bootId, operationId, kind, mapId, goal、speed（仅 navigation） | operationId, kind, state:"armed" |
| /api/v1/autonomy/renew | bootId, operationId, speed（仅 navigation） | operationId, kind, state:"running" 或终态，可附 message |
| /api/v1/autonomy/stop | bootId, operationId | operationId, kind, state:"stopped" |

启动导航示例：

```json
{"bootId":"boot-unique-id","operationId":"1710000000000-1","kind":"navigation","mapId":"704sdi-final-v1","goal":{"x":5.4,"y":2.1},"speed":40}
```

导航速度 speed 为整数 0–100，语义与手动模式速度量程一致。开始导航时随 start 提交，运行时随每 400 ms renew 提交当前设置，车端仅对对应活动任务应用该速度；speed 为 0 时保持停车并允许后续续期更改速度。未提供 speed 时兼容既有约定，保留当前速度；值非法返回 400。切换地图监看摄像头会先停止正在进行的导航，获得新的视频帧后可再次点选目的地。

启动巡检使用 `kind:"patrol"`，省略 goal 和 speed，由车端选定实际巡检策略及模型，不在 App 设置路线或检测类别。

状态说明：

- armed：车端检查地图、定位、模型、目标和控制权，接受任务但尚未开始运动。
- running：首次有效续期后执行运动，随后持续续期。
- arrived：导航到达目的地并已停车。
- failed：执行失败并已停车；可返回人可读 message。
- stopped：已停车且任务终止。

App 每 400 ms 发送续期（同一任务最多一个在途请求）。建议车端独立失联期限不超过 1500 ms，从首次 armed 及每次有效续期计时，期限到立即停车，旧任务不得再激活。停止接口要求幂等：即使 start 尚未到达，stop 也需记住已取消的 operationId，随后拒绝该 id 的迟到启动或续期。bootId 不一致、重复终态 id、非法 goal、模型或定位失效、自动任务占用控制权等均返回非 2xx，例如：

```json
{"code":"goal_unreachable","message":"目的地不可达"}
```

现有 600 ms 手动控制租约不能更改。自动任务停止失败时 App 立即停止续期并断开，等待车端独立超时停车。进入图库/地图、退出地图、退出巡检、切换语音、断联、退后台、急停均会取消当前自动任务。App 不会在自动重连时恢复上一任务。

## 4. 巡检通知

运行巡检期间，车端状态响应可附带 `detection`，operationId 必须与当前巡检任务一致，eventId 以车端启动周期为范围唯一，label 表示类别，message 为展示给用户的提示。相同事件可连续多次返回，App 依据 eventId 去重，并显示应用内通知。检测类别及模型由车端交付后确定；后台不继续巡检。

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

## 6. 官方 HDS 参考

- [HdsNavigation](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ui-design-hdsnavigation/) 的 titleBar menu maxCount 生成竖屏原生溢出菜单。
- [HdsVisualComponent](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ui-design-hds-visual-component/) 的双边流光场景用于全局巡检提示。
- [hdsEffect](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ui-design-hdseffect/) 用于已有语音界面视效。


## 7. 既有可选语义解析接口

明确的语音指令继续由 App 本地语法处理。当前版本同时保留已有可选 `POST /api/v1/voice/parse` 客户端，实际模型部署及语义质量不属于本次手机联调。

请求为 `{requestId, text, context, currentSpeed}`。requestId 必须原样回传，text 最多 240 字符，context 最多 480 字符，currentSpeed 为 0–100 的整数。成功响应 `{ok: true, requestId, status, commands, question}`，status 为 ready 或 clarify。ready 的 commands 每步包含 kind、key、value、label；move 使用原有方向键及 500–10000 毫秒，speed 使用 0–100，speedStep 为 ±20，stop、capture、exit 的 value 为 0，非 move 的 key 为空。计划最多 8 步、总运动最多 30 秒。需要追问或能力不支持时均返回 clarify，使用空 commands，并通过 question 说明情况。未配置语义服务时返回非 2xx，例如 HTTP 503，App 继续支持本地指令。解析服务只生成计划，App 预览后必须经用户在 15 秒内确认才能执行。停车及取消优先在本地生效。
