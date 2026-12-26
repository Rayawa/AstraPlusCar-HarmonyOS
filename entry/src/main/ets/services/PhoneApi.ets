import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { VoiceCommand } from './VoiceCommands';

export interface PhoneVoicePlan {
  ok: boolean;
  requestId: string;
  status: string;
  commands: VoiceCommand[];
  question: string;
}

export interface PhoneCamera {
  status: string;
  frame_time: string | null;
  age_ms: number | null;
}

export interface PhoneLidar {
  status: string;
  health: string;
  points: number;
  nearest_mm: number | null;
  front_nearest_mm: number | null;
  sector_90_mm?: number | null;
  sector_180_mm?: number | null;
  sector_270_mm?: number | null;
  observed_at: string | null;
  age_seconds?: number;
  error?: string;
}

export interface PhoneCameras {
  astra: PhoneCamera;
  orange_pi: PhoneCamera;
}

export interface MapPoint {
  x: number;
  y: number;
}

export interface MapPose extends MapPoint {
  yaw: number;
  age_ms: number;
}

export interface MapObstacle {
  minX: number;
  minY: number;
  maxX: number;
  maxY: number;
}

export interface PhoneMap {
  mapId: string;
  pose: MapPose | null;
  obstacles?: MapObstacle[];
  localizationQuality?: string;
  localizationResetAvailable?: boolean;
  patrolRouteConfigured?: boolean;
}

export interface PhoneLocalizationReset {
  reset: boolean;
  controlEpoch: number;
}

export interface PhoneAutonomy {
  operationId: string;
  kind: string;
  state: string;
  goal?: MapPoint;
  voiceNavigation?: boolean;
  path?: MapPoint[];
  localPath?: MapPoint[];
  controlEpoch?: number;
  targetSpeed?: number;
  updateSequence?: number;
  stateRevision?: number;
  pathRevision?: number;
  phase?: string;
  code?: string;
  message?: string;
}

export interface PhoneDetection {
  eventId: string;
  operationId: string;
  label: string;
  message: string;
}

export interface PhonePersonBox {
  label: string;
  confidence: number;
  box: number[];
  position?: MapPoint;
}

export interface PhoneDetectionSnapshot {
  available: boolean;
  ready: boolean;
  age_ms: number | null;
  boxes: PhonePersonBox[];
  mapId?: string;
  position_age_ms?: number;
  positioned_boxes?: PhonePersonBox[];
}

export interface PhonePower {
  state: string;
  percent?: number;
}

export interface PhoneStatus {
  bootId: string;
  controlEpoch?: number;
  motionFault?: boolean;
  power?: PhonePower;
  mode: string;
  speed: number;
  moving: boolean;
  controlBusy: boolean;
  camera: PhoneCamera;
  lidar: PhoneLidar;
  cameras?: PhoneCameras;
  modelReady?: boolean;
  voiceNavigationLease?: boolean;
  map?: PhoneMap;
  autonomy?: PhoneAutonomy;
  detection?: PhoneDetection;
}

export interface PhoneSession {
  sessionId: string;
  bootId: string;
  leaseMs: number;
}

export interface PhoneResult {
  accepted: boolean;
  speed: number;
  commandId: string;
}

export interface PhoneCapture {
  captureId: string;
  url: string;
}

interface ServerError {
  code?: string;
  message?: string;
}

interface RequestBody {
  requestId?: string;
  text?: string;
  context?: string;
  currentSpeed?: number;
  sessionId?: string;
  seq?: number;
  commandId?: string;
  key?: string;
  speed?: number;
  source?: string;
  bootId?: string;
  operationId?: string;
  kind?: string;
  mapId?: string;
  goal?: MapPoint;
  positionHint?: MapPoint;
  force?: boolean;
  controlEpoch?: number;
  stopId?: string;
  voiceNavigation?: boolean;
}

export class PhoneApi {
  private baseUrl: string = 'http://192.168.8.204:8080';
  private voiceRequest: http.HttpRequest | null = null;
  private voiceReject: ((error: Error) => void) | null = null;

  cancelVoiceParse(): void {
    const pending = this.voiceRequest;
    const reject = this.voiceReject;
    this.voiceRequest = null;
    this.voiceReject = null;
    if (reject !== null) { reject(new Error('语义解析已取消')); }
    if (pending !== null) { pending.destroy(); }
  }

  async parseVoice(requestId: string, text: string, context: string, currentSpeed: number): Promise<PhoneVoicePlan> {
    return await this.request<PhoneVoicePlan>('/api/v1/voice/parse', http.RequestMethod.POST,
      { requestId: requestId, text: text, context: context, currentSpeed: currentSpeed }, true);
  }

  static normalizeEndpoint(value: string): string {
    let result = value.trim();
    if (result.length === 0) {
      return '';
    }
    if (!result.startsWith('http://') && !result.startsWith('https://')) {
      result = `http://${result}`;
    }
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    const authority = result.split('://')[1];
    if (!authority || authority.includes('/') || authority.includes(' ') ||
      authority.includes('?') || authority.includes('#')) {
      return '';
    }
    return result;
  }

  setBaseUrl(value: string): boolean {
    const normalized = PhoneApi.normalizeEndpoint(value);
    if (normalized.length === 0) {
      return false;
    }
    this.baseUrl = normalized;
    return true;
  }

  streamUrl(fps: number = 30, frames: number = 0, source: string = ''): string {
    const limit = frames > 0 ? `&frames=${frames}` : '';
    return `${this.baseUrl}/api/v1/camera/stream.mjpg?fps=${fps}${limit}${source ? '&source=' + encodeURIComponent(source) : ''}`;
  }

  frameUrl(source: string = ''): string {
    const query = source ? '?source=' + encodeURIComponent(source) : '';
    return `${this.baseUrl}/api/v1/camera/frame.jpg${query}`;
  }

  async status(): Promise<PhoneStatus> {
    return await this.request<PhoneStatus>('/api/v1/status', http.RequestMethod.GET);
  }

  async patrolDetection(): Promise<PhoneDetectionSnapshot> {
    return await this.request<PhoneDetectionSnapshot>('/api/v1/detection', http.RequestMethod.GET);
  }

  async resetLocalization(bootId: string, controlEpoch: number, positionHint?: MapPoint): Promise<PhoneLocalizationReset> {
    const body: RequestBody = positionHint !== undefined ?
      { bootId: bootId, controlEpoch: controlEpoch, positionHint: positionHint } :
      { bootId: bootId, controlEpoch: controlEpoch };
    return await this.request<PhoneLocalizationReset>('/api/v1/localization/reset', http.RequestMethod.POST, body);
  }

  static autonomyMessage(code: string | undefined, message: string | undefined, fallback: string): string {
    switch (code) {
      case 'goal_unreachable': return '目的地不可达，请确认所在区域、通道和障碍物';
      case 'invalid_goal': return '目的地坐标无效，请重新选择';
      case 'map_mismatch': return '车端地图版本不一致';
      case 'unsafe_position': return '当前位置不在车端安全通行区域';
      case 'path_blocked':
        return message && /[\u4e00-\u9fff]/.test(message) ? message : '前方存在障碍或地图误差，徘徊超时已停止导航';
      case 'navigation_stuck':
        return message && /[\u4e00-\u9fff]/.test(message) ? message : '小车长时间徘徊无法脱困，已自动停止导航';
      case 'obstacle_or_sensor_unavailable': return '检测到障碍物或安全传感器不可用，已停止';
      case 'scan_unavailable': return '雷达扫描不可用';
      case 'localization_unavailable': return '定位不可用，请等待定位恢复';
      case 'navigation_unavailable': return '车端导航未就绪，请检查地图和底盘标定';
      case 'control_busy': return '小车正在执行其他运动任务';
      case 'operation_expired': return '自动任务已取消或过期';
      case 'lease_expired': return '自动任务连接超时，已停止';
      case 'battery_critical': return '电量过低，已安全停车';
      case 'battery_unavailable': return '电池监测失效，已安全停车';
      case 'control_epoch_expired': return '停车后控制状态已更新，请重新确认任务';
      case 'boot_expired': return '车端已重启，请重新连接';
      case 'model_unavailable': return '巡检模型不可用';
      case 'patrol_route_unavailable': return '车端尚未配置巡检路线';
      case 'invalid_speed': return '速度必须为 0 到 100 的整数';
      case 'invalid_operation':
      case 'invalid_kind':
      case 'invalid_patrol': return '自动任务参数无效';
      case 'invalid_pose': return '所选定位位置无效或超出地图范围';
      case 'stale_request': return '请求等待超时，请重试';
      case 'control_timeout': return '车端控制响应超时，请重试';
      default: return message && /[\u4e00-\u9fff]/.test(message) ? message : fallback;
    }
  }

  async startAutonomy(bootId: string, operationId: string, kind: string,
    mapId: string, goal?: MapPoint, speed?: number, controlEpoch?: number, voiceNavigation?: boolean): Promise<PhoneAutonomy> {
    return await this.request<PhoneAutonomy>('/api/v1/autonomy/start', http.RequestMethod.POST,
      { bootId: bootId, operationId: operationId, kind: kind, mapId: mapId, goal: goal, speed: speed, controlEpoch: controlEpoch, voiceNavigation: voiceNavigation });
  }

  async renewAutonomy(bootId: string, operationId: string, speed?: number, controlEpoch?: number,
    seq?: number): Promise<PhoneAutonomy> {
    return await this.request<PhoneAutonomy>('/api/v1/autonomy/renew', http.RequestMethod.POST,
      { bootId: bootId, operationId: operationId, speed: speed, controlEpoch: controlEpoch, seq: seq });
  }

  async stopAutonomy(bootId: string, operationId: string, force: boolean = false,
    stopId?: string): Promise<PhoneAutonomy> {
    const body: RequestBody = force ?
      { bootId: bootId || '*', operationId: operationId || '*', force: true, stopId: stopId } :
      { bootId: bootId, operationId: operationId };
    const result = await this.request<PhoneAutonomy>('/api/v1/autonomy/stop', http.RequestMethod.POST, body);
    if (result.state !== 'stopped' || (!force && result.operationId !== operationId)) {
      throw new Error('停车未确认');
    }
    return result;
  }

  async session(controlEpoch?: number): Promise<PhoneSession> {
    return await this.request<PhoneSession>('/api/v1/control/session', http.RequestMethod.POST, { controlEpoch: controlEpoch });
  }

  async command(sessionId: string, seq: number, commandId: string, key: string): Promise<PhoneResult> {
    return await this.request<PhoneResult>('/api/v1/control/command', http.RequestMethod.POST,
      { sessionId: sessionId, seq: seq, commandId: commandId, key: key });
  }

  async renew(sessionId: string, commandId: string): Promise<PhoneResult> {
    return await this.request<PhoneResult>('/api/v1/control/renew', http.RequestMethod.POST,
      { sessionId: sessionId, commandId: commandId });
  }

  async stop(sessionId: string): Promise<PhoneResult> {
    return await this.request<PhoneResult>('/api/v1/control/stop', http.RequestMethod.POST,
      { sessionId: sessionId });
  }

  async speed(sessionId: string, seq: number, commandId: string, speed: number): Promise<PhoneResult> {
    return await this.request<PhoneResult>('/api/v1/control/speed', http.RequestMethod.POST,
      { sessionId: sessionId, seq: seq, commandId: commandId, speed: speed });
  }

  async capture(source: string = ''): Promise<PhoneCapture> {
    return await this.request<PhoneCapture>('/api/v1/camera/captures', http.RequestMethod.POST, source ? { source: source } : {});
  }

  async downloadCapture(captureId: string): Promise<ArrayBuffer> {
    if (!/^[a-zA-Z0-9-]+\.jpg$/.test(captureId)) {
      throw new Error('截图编号无效');
    }
    const task = http.createHttp();
    try {
      const response = await task.request(
        `${this.baseUrl}/api/v1/camera/captures/${encodeURIComponent(captureId)}`,
        { method: http.RequestMethod.GET, expectDataType: http.HttpDataType.ARRAY_BUFFER,
          connectTimeout: 2000, readTimeout: 8000, usingCache: false, usingProxy: false });
      if (response.responseCode !== 200 || !(response.result instanceof ArrayBuffer)) {
        throw new Error(`截图下载失败（HTTP ${response.responseCode}）`);
      }
      return response.result as ArrayBuffer;
    } finally {
      task.destroy();
    }
  }

  private async request<T>(path: string, method: http.RequestMethod, body?: RequestBody,
    voice: boolean = false): Promise<T> {
    const task = http.createHttp();
    let deadline: number = -1;
    if (voice) { this.cancelVoiceParse(); this.voiceRequest = task; }
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        header: { 'Content-Type': 'application/json' },
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 2000,
        readTimeout: voice ? 8000 : 2000,
        usingProxy: false,
        usingCache: false
      };
      if (body !== undefined) {
        options.extraData = JSON.stringify(body);
      }
      const response: http.HttpResponse = voice ? await new Promise<http.HttpResponse>((resolve, reject) => {
        this.voiceReject = reject;
        deadline = setTimeout(() => { reject(new Error('语义理解超时，未执行')); task.destroy(); }, 9000);
        task.request(`${this.baseUrl}${path}`, options).then(resolve).catch(reject);
      }) : await task.request(`${this.baseUrl}${path}`, options);
      if (voice && response.result.toString().length > 16384) { throw new Error('语义响应过大，未执行'); }
      const value = JSON.parse(response.result.toString()) as T;
      if (response.responseCode < 200 || response.responseCode >= 300) {
        const serverError = JSON.parse(response.result.toString()) as ServerError;
        if (path.startsWith('/api/v1/autonomy/')) {
          throw new Error(PhoneApi.autonomyMessage(serverError.code, serverError.message, '车端自动任务请求失败'));
        }
        if (path.startsWith('/api/v1/localization/')) {
          throw new Error(PhoneApi.autonomyMessage(serverError.code, serverError.message, '重新定位请求失败'));
        }
        throw new Error(serverError.message ?? serverError.code ?? `HTTP ${response.responseCode}`);
      }
      return value;
    } catch (error) {
      const failure = error as BusinessError;
      throw new Error(failure.message ?? '网络连接失败');
    } finally {
      if (deadline >= 0) { clearTimeout(deadline); }
      if (voice && this.voiceRequest === task) { this.voiceRequest = null; this.voiceReject = null; }
      task.destroy();
    }
  }
}
