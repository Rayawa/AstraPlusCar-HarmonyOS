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

export interface PhoneMap {
  mapId: string;
  pose: MapPose | null;
}

export interface PhoneAutonomy {
  operationId: string;
  kind: string;
  state: string;
  message?: string;
}

export interface PhoneDetection {
  eventId: string;
  operationId: string;
  label: string;
  message: string;
}

export interface PhoneStatus {
  bootId: string;
  mode: string;
  speed: number;
  moving: boolean;
  controlBusy: boolean;
  camera: PhoneCamera;
  lidar: PhoneLidar;
  cameras?: PhoneCameras;
  modelReady?: boolean;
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

  async startAutonomy(bootId: string, operationId: string, kind: string,
    mapId: string, goal?: MapPoint, speed?: number): Promise<PhoneAutonomy> {
    return await this.request<PhoneAutonomy>('/api/v1/autonomy/start', http.RequestMethod.POST,
      { bootId: bootId, operationId: operationId, kind: kind, mapId: mapId, goal: goal, speed: speed });
  }

  async renewAutonomy(bootId: string, operationId: string, speed?: number): Promise<PhoneAutonomy> {
    return await this.request<PhoneAutonomy>('/api/v1/autonomy/renew', http.RequestMethod.POST,
      { bootId: bootId, operationId: operationId, speed: speed });
  }

  async stopAutonomy(bootId: string, operationId: string): Promise<void> {
    const result = await this.request<PhoneAutonomy>('/api/v1/autonomy/stop', http.RequestMethod.POST,
      { bootId: bootId, operationId: operationId });
    if (result.operationId !== operationId || result.state !== 'stopped') { throw new Error('停车未确认'); }
  }

  async session(): Promise<PhoneSession> {
    return await this.request<PhoneSession>('/api/v1/control/session', http.RequestMethod.POST, {});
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
