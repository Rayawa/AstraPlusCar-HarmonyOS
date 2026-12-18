import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { curves, LengthMetrics, window } from '@kit.ArkUI';
import { HdsNavigation } from '@hms.hds.hdsBaseComponent';
import { hdsEffect, hdsMaterial, HdsNavigationTitleMode, ScrollEffectType } from '@kit.UIDesignKit';
import { CaptureStore, CaptureItem } from '../services/CaptureStore';
import { ConnectionIndicators } from '../components/ConnectionIndicators';
import { DriveControls } from '../components/DriveControls';
import { LandscapeControlPad } from '../components/LandscapeControlPad';
import { RadarWarningHud } from '../components/RadarWarningHud';
import { RadarPresentation, RadarReadings } from '../services/RadarPresentation';
import { CaptureGallery } from '../components/CaptureGallery';
import { PhoneApi, PhoneStatus, PhoneSession, PhoneResult, PhoneVoicePlan, PhoneAutonomy, MapPoint, MapPose } from '../services/PhoneApi';
import { LocalNetworkRoute } from '../services/LocalNetworkRoute';
import { Haptics } from '../services/Haptics';
import { RadarHaptics } from '../services/RadarHaptics';
import { image } from '@kit.ImageKit';
import { CameraStream } from '../services/CameraStream';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { VoiceRecognition } from '../services/VoiceRecognition';
import { VoiceCommands, VoiceCommand, VoicePlan } from '../services/VoiceCommands';
import { VoiceControlPanel } from '../components/VoiceControlPanel';
import { VoiceModeGlow } from '../components/VoiceModeGlow';
import { MapScreen } from '../components/MapScreen';
import { RoomMap } from '../services/RoomMap';
import { PatrolModeGlow } from '../components/PatrolModeGlow';

@Entry
@Component
struct Index {
  private readonly api: PhoneApi = new PhoneApi();
  private readonly cameraStream: CameraStream = new CameraStream();
  private readonly voiceRecognition: VoiceRecognition = new VoiceRecognition();
  private voiceGeneration: number = 0;
  private voiceCommandGeneration: number = 0;
  private voiceMotionTimer: number = -1;
  private voiceQueueRunning: boolean = false;
  private voiceQueueCommands: VoiceCommand[] = [];
  private voiceQueueIndex: number = 0;
  private voiceParseGeneration: number = 0;
  private voicePendingCommands: VoiceCommand[] = [];
  private voiceClarification: string = '';
  private voiceConfirmationTimer: number = -1;
  private readonly networkRoute: LocalNetworkRoute = new LocalNetworkRoute();
  private readonly pageStack: NavPathStack = new NavPathStack();
  private readonly connectionScroller: Scroller = new Scroller();
  private captureStore: CaptureStore | null = null;
  private statusTimer: number = -1;
  private renewTimer: number = -1;
  private speedTimer: number = -1;
  private controlGeneration: number = 0;
  private screenGeneration: number = 0;
  private serial: number = 0;
  private sessionId: string = '';
  private sessionOpening: Promise<string> | null = null;
  private sessionOpeningGeneration: number = -1;
  private commandId: string = '';
  private pressedKey: string = '';
  private renewing: boolean = false;
  private speedBusy: boolean = false;
  private speedDesired: number = 40;
  private speedPending: boolean = false;
  private failures: number = 0;
  private connectionGeneration: number = 0;
  private reconnectTimer: number = -1;
  private reconnectAttempt: number = 0;
  private readonly maxReconnectAttempts: number = 3;
  private connectionNotice: string = '连接小车';
  private startupConnectionAttempted: boolean = false;
  private connectionPreferences: preferences.Preferences | null = null;
  private connectionOpening: Promise<void> | null = null;
  private connectionCleanup: Promise<void> = Promise.resolve();
  private statusPollingGeneration: number = -1;
  private bootId: string = '';
  private previewReady: boolean = false;
  private lastUnavailableAt: number = 0;
  private lastLandscapeSliderVibration: number = 0;
  private disposed: boolean = false;
  private homeEntranceStarted: boolean = false;
  private homeTimers: number[] = [];
  private connectionTimers: number[] = [];

  @State endpoint: string = 'http://192.168.8.204:8080';
  @State connected: boolean = false;
  @State connecting: boolean = false;
  @State connectionWanted: boolean = false;
  @State message: string = '连接小车Wi-Fi后输入车端地址';
  @State cameraFrame: image.PixelMap | undefined = undefined;
  @State previewFps: number = 0;
  @State cameraStatus: string = 'waiting';
  @State lidarPoints: number = 0;
  @State radarFreshness: string = '等待扫描';
  @State frontMm: number | null = null;
  @State sector90Mm: number | null = null;
  @State sector270Mm: number | null = null;
  @State speed: number = 40;
  @State sliderSpeed: number = 40;
  @State activeKey: string = '';
  @State captureBusy: boolean = false;
  @State lidarReady: boolean = false;
  @State captures: CaptureItem[] = [];
  @State showConnection: boolean = false;
  @State homeAnimStep1: number = 0;
  @State homeAnimStep2: number = 0;
  @State homeAnimStep3: number = 0;
  @State connectionAnimStep1: number = 0;
  @State connectionAnimStep2: number = 0;
  @State connectionAnimStep3: number = 0;
  @State previewPressed: boolean = false;
  @State viewportWidth: number = 0;
  @State viewportHeight: number = 0;
  @State landscapeContentWidth: number = 0;
  @State landscapeContentHeight: number = 0;
  @State portraitPreviewWidth: number = 352;
  @State connectionPreviewWidth: number = 352;
  @State isLandscape: boolean = false;
  @State voiceMode: boolean = false;
  @State voiceListening: boolean = false;
  @State voiceTranscript: string = '';
  @State voiceCommandText: string = '';
  @State voicePlanText: string = '';
  @State voiceParsing: boolean = false;
  @State voiceNeedsConfirmation: boolean = false;
  @State cameraSource: string = 'astra';
  @State astraReady: boolean = false;
  @State orangePiReady: boolean = false;
  @State modelReady: boolean = false;
  @State mapPose: MapPose | null = null;
  @State mapGoal: MapPoint | null = null;
  @State mapSpeed: number = 40;
  private mapPageActive: boolean = false;
  private mapRequestGeneration: number = 0;
  @State patrolMode: boolean = false;
  @State navigationRunning: boolean = false;
  @State autonomyBusy: boolean = false;
  @State autonomyMessage: string = '';
  private dualCamera: boolean = false;
  private cameraGeneration: number = 0;
  private autonomyId: string = '';
  private autonomyKind: string = '';
  private autonomyTimer: number = -1;
  private autonomyRenewing: string = '';
  private autonomyStopping: Promise<boolean> | null = null;
  private lastDetectionId: string = '';
  private mapPoseReceivedAt: number = 0;

  private cameraLabel(): string {
    return this.cameraSource === 'astra' ? 'Astra Plus' : 'Orange Pi';
  }

  private async switchCamera(): Promise<void> {
    Haptics.hard();
    const next = this.cameraSource === 'astra' ? 'orange_pi' : 'astra';
    if (!this.connected) { this.cameraSource = next; return; }
    if (this.autonomyId || this.autonomyBusy) { this.showConnectionToast('请先停止当前自动任务'); return; }
    if (next === 'astra' ? !this.astraReady : !this.orangePiReady) {
      this.showConnectionToast('目标摄像头离线'); return;
    }
    this.exitVoiceMode(false);
    this.previewReady = false;
    this.cameraFrame = undefined;
    this.previewFps = 0;
    this.cameraStream.stop();
    ++this.cameraGeneration;
    ++this.controlGeneration;
    this.pressedKey = '';
    const current = this.connectionGeneration;
    const camera = this.cameraGeneration;
    await this.stopCurrent();
    if (!this.connected || current !== this.connectionGeneration || camera !== this.cameraGeneration) { return; }
    this.cameraSource = next;
    this.cameraStatus = 'live';
    this.message = '正在切换摄像头…';
    this.startCamera(current, true);
  }

  private startCamera(current: number, switching: boolean = false): void {
    const camera = ++this.cameraGeneration;
    this.cameraStream.start(this.api.streamUrl(30, 12, this.dualCamera ? this.cameraSource : ''),
      (frame: image.PixelMap) => {
        if (camera !== this.cameraGeneration || current !== this.connectionGeneration || !this.connected) { return; }
        this.cameraFrame = frame;
        if (!this.previewReady) {
          this.previewReady = true;
          this.reconnectAttempt = 0;
          this.message = switching ? '已切换至' + this.cameraLabel() : '已连接';
          if (!switching) {
            this.rememberConnection();
            this.showConnectionToast(this.connectionNotice + '成功');
          }
        }
      },
      (fps: number) => {
        if (camera === this.cameraGeneration && current === this.connectionGeneration) { this.previewFps = fps; }
      },
      (reason: string) => {
        if (camera === this.cameraGeneration && current === this.connectionGeneration) {
          this.connectionLost(reason + '，已停止控制');
        }
      }, true);
  }

  private async openMap(): Promise<void> {
    if (this.pageStack.size() > 0) { return; }
    Haptics.hard();
    this.exitVoiceMode(false);
    await this.stopAutonomy();
    ++this.controlGeneration;
    this.pressedKey = '';
    await this.stopCurrent();
    if (!this.disposed && this.pageStack.size() === 0) {
      this.autonomyMessage = '';
      this.mapGoal = null;
      this.mapSpeed = this.sliderSpeed;
      this.mapPageActive = true;
      ++this.mapRequestGeneration;
      this.pageStack.pushPathByName('Map', null);
    }
  }

  private async requestMapTarget(goal: MapPoint): Promise<void> {
    if (!this.mapPageActive || this.autonomyBusy) { return; }
    this.mapGoal = goal;
    if (!this.connected || !this.previewReady || !this.hasFreshMapPose()) {
      this.autonomyMessage = !this.connected ? '小车未连接' :
        (!this.previewReady ? '等待实时视频' : '等待定位');
      return;
    }
    const request = ++this.mapRequestGeneration;
    if (this.autonomyId && !await this.stopAutonomy()) { return; }
    if (!this.mapPageActive || request !== this.mapRequestGeneration) { return; }
    await this.startAutonomy('navigation', goal);
  }

  private changeMapSpeed(value: number): void {
    this.mapSpeed = Math.max(0, Math.min(100, Math.round(value)));
  }

  private async switchMapCamera(): Promise<void> {
    if (this.autonomyBusy || !this.mapPageActive) { return; }
    const request = ++this.mapRequestGeneration;
    if (this.connected && (this.cameraSource === 'astra' ? !this.orangePiReady : !this.astraReady)) {
      this.showConnectionToast('目标摄像头离线');
      return;
    }
    if (this.autonomyId && !await this.stopAutonomy()) { return; }
    if (!this.mapPageActive || request !== this.mapRequestGeneration) { return; }
    await this.switchCamera();
    if (this.connected) { this.autonomyMessage = '已停止 · 点击地图导航'; }
  }

  private leaveMap(): void {
    this.mapPageActive = false;
    ++this.mapRequestGeneration;
    this.stopAutonomy();
  }

  private stopMap(): void {
    ++this.mapRequestGeneration;
    this.emergencyStop();
    if (!this.autonomyBusy) { this.autonomyMessage = '已停止'; }
  }

  private async selectVoiceMode(): Promise<void> {
    if (await this.stopAutonomy()) { this.toggleVoiceMode(); }
  }

  private async togglePatrol(): Promise<void> {
    Haptics.hard();
    if (this.patrolMode || this.autonomyKind === 'patrol') {
      await this.stopAutonomy();
      return;
    }
    if (!this.connected) {
      this.patrolMode = true;
      this.message = '巡检模式预览 · 小车未连接';
      this.showConnectionToast(this.message);
      return;
    }
    await this.startAutonomy('patrol');
  }

  private hasFreshMapPose(): boolean {
    return this.mapPose !== null && Date.now() - this.mapPoseReceivedAt + this.mapPose.age_ms <= 1500;
  }

  private async startAutonomy(kind: string, goal?: MapPoint): Promise<void> {
    if (this.autonomyId || this.autonomyBusy || this.autonomyStopping !== null) { return; }
    if (!this.connected || !this.previewReady) { this.showUnavailable(); return; }
    if (kind === 'patrol' && !this.modelReady) { this.showConnectionToast('巡检模型离线'); return; }
    if (kind === 'navigation' && (!this.hasFreshMapPose() || goal === undefined)) { return; }
    this.exitVoiceMode(false);
    const id = this.nextId();
    const boot = this.bootId;
    const connection = this.connectionGeneration;
    this.autonomyId = id;
    this.autonomyKind = kind;
    this.autonomyBusy = true;
    this.autonomyMessage = '正在启动…';
    ++this.controlGeneration;
    this.pressedKey = '';
    this.speedPending = false;
    if (this.speedTimer >= 0) { clearTimeout(this.speedTimer); this.speedTimer = -1; }
    const stopped = await this.stopCurrent();
    if (this.autonomyId !== id || connection !== this.connectionGeneration) { return; }
    if (!stopped) { await this.stopAutonomy(); return; }
    try {
      const result = await this.api.startAutonomy(boot, id, kind, RoomMap.id, goal,
        kind === 'navigation' ? this.mapSpeed : undefined);
      if (this.autonomyId !== id || connection !== this.connectionGeneration) { return; }
      if (result.operationId !== id || result.kind !== kind || result.state !== 'armed') {
        throw new Error(result.message ?? '车端未接受自动任务');
      }
      this.autonomyBusy = false;
      this.patrolMode = kind === 'patrol';
      this.navigationRunning = kind === 'navigation';
      this.autonomyMessage = kind === 'patrol' ? '巡检模式已启动' : '正在前往目的地';
      this.message = this.autonomyMessage;
      this.showConnectionToast(this.message);
      this.autonomyTimer = setInterval(() => this.renewAutonomy(id, boot), 400);
      this.renewAutonomy(id, boot);
    } catch (error) {
      if (this.autonomyId !== id) { return; }
      await this.stopAutonomy();
      this.autonomyMessage = '启动失败：' + (error as Error).message;
      this.showConnectionToast(this.autonomyMessage);
    }
  }

  private async renewAutonomy(id: string, boot: string): Promise<void> {
    if (this.autonomyId !== id || this.autonomyRenewing === id || !this.connected) { return; }
    if (this.autonomyKind === 'navigation' && !this.hasFreshMapPose()) {
      await this.stopAutonomy();
      this.autonomyMessage = '定位已失效，导航已停止';
      return;
    }
    this.autonomyRenewing = id;
    try {
      const result = await this.api.renewAutonomy(boot, id, this.autonomyKind === 'navigation' ? this.mapSpeed : undefined);
      if (this.autonomyId !== id) { return; }
      if (result.operationId !== id || result.kind !== this.autonomyKind ||
        !['running', 'arrived', 'failed', 'stopped'].includes(result.state)) {
        throw new Error('自动任务状态无效');
      }
      if (result.state !== 'running') {
        await this.stopAutonomy();
        this.autonomyMessage = result.message ?? (result.state === 'arrived' ? '已到达目的地' : (result.state === 'stopped' ? '已停止' : '导航失败'));
        this.showConnectionToast(this.autonomyMessage);
      } else {
        this.autonomyMessage = result.message ?? (this.patrolMode ? '巡检中' : (this.mapSpeed === 0 ? '速度为 0 · 已暂停移动' : '正在前往目的地'));
      }
    } catch (error) {
      if (this.autonomyId === id) {
        await this.stopAutonomy();
        this.autonomyMessage = '自动任务连接失败，已停止续期';
        this.showConnectionToast(this.autonomyMessage);
      }
    } finally {
      if (this.autonomyRenewing === id) { this.autonomyRenewing = ''; }
    }
  }

  private async stopAutonomy(): Promise<boolean> {
    if (this.autonomyTimer >= 0) { clearInterval(this.autonomyTimer); this.autonomyTimer = -1; }
    const id = this.autonomyId;
    const boot = this.bootId;
    const wasPreview = this.patrolMode && !id;
    this.autonomyId = '';
    this.autonomyKind = '';
    this.patrolMode = false;
    this.navigationRunning = false;
    if (this.autonomyStopping !== null) { return await this.autonomyStopping; }
    if (!id) {
      this.autonomyBusy = false;
      if (wasPreview) { this.message = '已退出巡检预览'; }
      return true;
    }
    this.autonomyBusy = true;
    const stopping = this.api.stopAutonomy(boot, id).then(() => true).catch(() => false);
    this.autonomyStopping = stopping;
    const stopped = await stopping;
    this.autonomyStopping = null;
    this.autonomyBusy = false;
    this.autonomyMessage = stopped ? '已停止' : '停止响应失败，等待车端超时停车';
    this.message = this.autonomyMessage;
    if (!stopped && this.connected) { this.connectionLost(this.autonomyMessage); }
    return stopped;
  }

  private updateViewport(width: number, height: number): void {
    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) { return; }
    const landscape: boolean = width > height;
    if (landscape !== this.isLandscape) {
      if (this.voiceMode && (this.voiceQueueRunning || this.pressedKey.length > 0 ||
        this.voiceParsing || this.voiceNeedsConfirmation || this.voiceClarification.length > 0)) {
        this.cancelVoiceCommand();
        ++this.controlGeneration;
        this.pressedKey = '';
        this.resetVoiceSpeed();
        this.stopCurrent();
        this.voiceRecognition.discardPending();
        this.voiceCommandText = '画面方向已切换，已发送停车指令';
      } else if (this.pressedKey.length > 0) {
        this.endAction(this.pressedKey);
      }
    }
    this.viewportWidth = width;
    this.viewportHeight = height;
    this.isLandscape = landscape;
  }

  // The landscape surface is the whole window: HdsNavigation's title bar is hidden in
  // landscape, so no empty band is reserved behind it. A fixed 16:9 feed is centred
  // inside that surface, which keeps symmetric bands instead of one bottom gap.
  private surfaceWidth(): number {
    return this.landscapeContentWidth || this.viewportWidth;
  }

  private surfaceHeight(): number {
    return this.landscapeContentHeight || this.viewportHeight;
  }

  private pictureWidth(): number {
    return Math.min(this.surfaceWidth(), this.surfaceHeight() * 16 / 9);
  }

  private pictureHeight(): number {
    return this.pictureWidth() * 9 / 16;
  }

  private padSize(): number {
    return Math.min(188, Math.max(132, this.pictureHeight() * 0.47));
  }

  private padInset(): number {
    return Math.min(28, Math.max(16, this.pictureHeight() * 0.045));
  }

  private messageWidth(): number {
    return Math.max(120,
      Math.min(280, this.pictureWidth() - 2 * (this.padSize() + this.padInset()) - 24));
  }

  aboutToAppear(): void {
    this.disposed = false;
    this.captureStore = new CaptureStore(this.getUIContext().getHostContext() as common.UIAbilityContext);
    this.refreshCaptures();
    this.startHomeEntrance();
    this.restoreLastConnection();
  }

  private restoreLastConnection(): void {
    if (this.startupConnectionAttempted) { return; }
    this.startupConnectionAttempted = true;
    try {
      this.connectionPreferences = preferences.getPreferencesSync(
        this.getUIContext().getHostContext() as common.UIAbilityContext, { name: 'car_connection' });
      const saved = this.connectionPreferences.getSync('last_endpoint', '');
      if (typeof saved !== 'string') { return; }
      const endpoint = PhoneApi.normalizeEndpoint(saved);
      if (endpoint.length === 0 || this.disposed || this.connectionWanted) { return; }
      this.endpoint = endpoint;
      this.connect(false, true);
    } catch (error) {
      hilog.warn(0xA57A, 'AstraConnection', 'Unable to load last endpoint: %{public}s', (error as Error).message);
    }
  }

  private rememberConnection(): void {
    if (this.endpoint.startsWith('http://127.0.0.1:')) { return; }
    if (this.connectionPreferences === null) { return; }
    try {
      this.connectionPreferences.putSync('last_endpoint', PhoneApi.normalizeEndpoint(this.endpoint));
      this.connectionPreferences.flush().catch((error: Error) => {
        hilog.warn(0xA57A, 'AstraConnection', 'Unable to save last endpoint: %{public}s', error.message);
      });
    } catch (error) {
      hilog.warn(0xA57A, 'AstraConnection', 'Unable to save last endpoint: %{public}s', (error as Error).message);
    }
  }

  private showConnectionToast(message: string): void {
    if (this.disposed) { return; }
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
    } catch (error) {
      // A disappearing window must not affect connection cleanup.
    }
  }

  aboutToDisappear(): void {
    this.clearEntranceTimers(this.homeTimers);
    this.clearEntranceTimers(this.connectionTimers);
    this.disposed = true;
    this.disconnect();
  }

  private clearEntranceTimers(timers: number[]): void {
    timers.forEach((timer: number) => clearTimeout(timer));
    timers.length = 0;
  }

  private startHomeEntrance(): void {
    if (this.homeEntranceStarted) { return; }
    this.homeEntranceStarted = true;
    const curve = curves.springMotion(0.35, 0.75);
    this.homeTimers.push(setTimeout(() => this.getUIContext().animateTo({ duration: 500, curve: curve },
      () => this.homeAnimStep1 = 1), 100));
    this.homeTimers.push(setTimeout(() => this.getUIContext().animateTo({ duration: 500, curve: curve },
      () => this.homeAnimStep2 = 1), 225));
    this.homeTimers.push(setTimeout(() => this.getUIContext().animateTo({ duration: 500, curve: curve },
      () => this.homeAnimStep3 = 1), 350));
  }

  private startConnectionEntrance(): void {
    this.clearEntranceTimers(this.connectionTimers);
    this.connectionAnimStep1 = 0;
    this.connectionAnimStep2 = 0;
    this.connectionAnimStep3 = 0;
    const curve = curves.springMotion(0.35, 0.75);
    this.connectionTimers.push(setTimeout(() => this.getUIContext().animateTo({ duration: 500, curve: curve },
      () => this.connectionAnimStep1 = 1), 80));
    this.connectionTimers.push(setTimeout(() => this.getUIContext().animateTo({ duration: 500, curve: curve },
      () => this.connectionAnimStep2 = 1), 205));
    this.connectionTimers.push(setTimeout(() => this.getUIContext().animateTo({ duration: 500, curve: curve },
      () => this.connectionAnimStep3 = 1), 330));
  }

  private stopConnectionEntrance(): void {
    this.clearEntranceTimers(this.connectionTimers);
    this.connectionAnimStep1 = 0;
    this.connectionAnimStep2 = 0;
    this.connectionAnimStep3 = 0;
  }

  private openGallery(): void {
    if (this.pageStack.size() > 0) { return; }
    this.exitVoiceMode(false);
    this.stopAutonomy();
    // The driving surface is hidden by a destination, so release any held command first.
    ++this.controlGeneration;
    this.pressedKey = '';
    this.stopCurrent();
    this.refreshCaptures();
    this.pageStack.pushPathByName('Gallery', null);
  }

  onPageHide(): void {
    this.disconnect();
  }

  onBackPress(): boolean {
    if (this.patrolMode && !this.showConnection && this.pageStack.size() === 0) {
      this.stopAutonomy(); return true;
    }
    if (this.voiceMode && !this.showConnection && this.pageStack.size() === 0) {
      this.exitVoiceMode();
      return true;
    }
    return false;
  }

  private openConnectionSheet(): void {
    this.exitVoiceMode(false);
    this.showConnection = true;
  }

  private clearVoiceMotion(): void {
    if (this.voiceMotionTimer >= 0) { clearTimeout(this.voiceMotionTimer); this.voiceMotionTimer = -1; }
  }

  private cancelVoiceCommand(): void {
    this.cancelVoiceParsing();
    ++this.voiceCommandGeneration;
    this.voiceQueueRunning = false;
    this.voiceQueueCommands = [];
    this.voiceQueueIndex = 0;
    this.clearVoiceMotion();
  }

  private cancelVoiceParsing(): void {
    ++this.voiceParseGeneration;
    this.api.cancelVoiceParse();
    this.voiceParsing = false;
    this.voiceNeedsConfirmation = false;
    this.voicePendingCommands = [];
    this.voiceClarification = '';
    if (this.voiceConfirmationTimer >= 0) {
      clearTimeout(this.voiceConfirmationTimer);
      this.voiceConfirmationTimer = -1;
    }
  }

  private resetVoiceSpeed(): void {
    this.speedPending = false;
    this.speedDesired = this.speed;
    this.sliderSpeed = this.speed;
    if (this.speedTimer >= 0) { clearTimeout(this.speedTimer); this.speedTimer = -1; }
  }

  private exitVoiceMode(feedback: boolean = true): void {
    if (!this.voiceMode) { return; }
    ++this.voiceGeneration;
    this.cancelVoiceCommand();
    this.voiceMode = false;
    this.voiceListening = false;
    this.voiceRecognition.stop();
    ++this.controlGeneration;
    this.pressedKey = '';
    this.speedPending = false;
    this.speedDesired = this.speed;
    this.sliderSpeed = this.speed;
    if (this.speedTimer >= 0) { clearTimeout(this.speedTimer); this.speedTimer = -1; }
    this.stopCurrent();
    if (feedback) { Haptics.hard(); }
    if (!this.disposed) { this.message = '已退出语音模式，已发送停车指令'; }
  }

  private async toggleVoiceMode(): Promise<void> {
    if (this.voiceMode) { this.exitVoiceMode(); return; }
    Haptics.hard();
    if (!this.connected || !this.previewReady) { this.showUnavailable(); return; }
    const current = ++this.voiceGeneration;
    this.cancelVoiceCommand();
    this.voiceMode = true;
    this.voiceListening = false;
    this.voiceTranscript = '';
    this.voicePlanText = '';
    this.voiceCommandText = '正在启动离线语音识别…';
    ++this.controlGeneration;
    this.pressedKey = '';
    this.speedPending = false;
    this.speedDesired = this.speed;
    this.sliderSpeed = this.speed;
    if (this.speedTimer >= 0) { clearTimeout(this.speedTimer); this.speedTimer = -1; }
    await this.stopCurrent();
    if (!this.voiceMode || current !== this.voiceGeneration || this.disposed) { return; }
    try {
      await this.voiceRecognition.start(this.getUIContext().getHostContext() as common.UIAbilityContext, {
        onListening: () => {
          if (!this.voiceMode || current !== this.voiceGeneration) { return; }
          this.voiceListening = true;
          if (this.voiceCommandText === '正在启动离线语音识别…') { this.voiceCommandText = '等待指令'; }
        },
        onText: (text: string, final: boolean) => {
          if (!this.voiceMode || current !== this.voiceGeneration) { return; }
          this.voiceTranscript = text;
          if (final) { this.executeVoiceCommand(text); }
        },
        onError: (reason: string) => {
          if (!this.voiceMode || current !== this.voiceGeneration) { return; }
          this.exitVoiceMode();
          this.message = reason;
          this.showConnectionToast(reason);
        }
      });
    } catch (error) {
      if (!this.voiceMode || current !== this.voiceGeneration) { return; }
      this.exitVoiceMode();
      this.message = (error as Error).message;
      this.showConnectionToast(this.message);
    }
  }

  private async executeVoiceCommand(text: string): Promise<void> {
    if (!this.voiceMode || !this.voiceListening) { return; }
    const confirmation: string = text.replace(/[\s，。！？、,!?；;]/g, '');
    if (/^(?:确认执行|执行以上步骤|确认|执行)$/.test(confirmation)) {
      if (!this.voiceNeedsConfirmation) { return; }
      const commands: VoiceCommand[] = this.voicePendingCommands;
      this.cancelVoiceParsing();
      await this.executeVoicePlan({ commands: commands, error: '' }, '');
      return;
    }
    if (/^(?:取消|不执行|取消执行|取消计划|取消任务|算了|不用了|别执行了)$/.test(confirmation) ||
      /急停|紧急停止|紧急停车/.test(text)) {
      Haptics.hard(); this.emergencyStop(); return;
    }
    const plan: VoicePlan = VoiceCommands.parsePlan(text);
    if (plan.error.length > 0) {
      // Conservative local stop detection never waits for a network/model response.
      if (/停车|停下|停止|停住|刹车|别动|不要动|别走|不要走/.test(text)) {
        Haptics.hard(); this.emergencyStop(); return;
      }
      await this.resolveVoicePlan(text);
      return;
    }
    this.cancelVoiceParsing();
    await this.executeVoicePlan(plan, text);
  }

  private async resolveVoicePlan(text: string): Promise<void> {
    const context: string = this.voiceClarification;
    this.cancelVoiceCommand();
    this.voicePlanText = '';
    // Even malformed/oversized speech must stop before clearing its motion
    // deadline; otherwise renewals could outlive the cancelled queue timer.
    ++this.controlGeneration;
    this.pressedKey = '';
    this.resetVoiceSpeed();
    const stopping: Promise<boolean> = this.stopCurrent();
    if (!this.connected || !this.previewReady) { this.voiceCommandText = '未执行：小车或画面未就绪'; return; }
    if (text.trim().length === 0 || text.length > 240) { this.voiceCommandText = '请分组说出简短指令'; return; }
    const mode: number = this.voiceGeneration;
    const current: number = this.voiceParseGeneration;
    const requestId: string = `voice-${mode}-${current}`;
    this.voiceParsing = true;
    this.voiceCommandText = '正在理解，已暂停当前计划…';
    const stopped: boolean = await stopping;
    if (!this.voiceParseValid(mode, current)) { return; }
    if (!stopped) { this.voiceParsing = false; this.voiceCommandText = '停车未确认，未提交语义解析'; return; }
    try {
      const response: PhoneVoicePlan = await this.api.parseVoice(requestId, text, context, this.speed);
      if (!this.voiceParseValid(mode, current)) { return; }
      if (response === null || response.ok !== true || response.requestId !== requestId ||
        !Array.isArray(response.commands) || typeof response.question !== 'string' || response.question.length > 160) {
        throw new Error('语义响应无效，未执行');
      }
      if (response.status === 'clarify' && response.commands.length === 0 && response.question.trim().length > 0) {
        this.voiceClarification = `${context.length > 0 ? context + '；' : ''}${text}`.slice(-480);
        this.voiceCommandText = response.question;
        return;
      }
      if (response.status !== 'ready' || response.question !== '') { throw new Error('语义状态无效，未执行'); }
      const checked: VoicePlan = VoiceCommands.semanticPlan(response.commands);
      if (checked.error.length > 0) { throw new Error(checked.error); }
      this.voicePendingCommands = checked.commands;
      this.voiceNeedsConfirmation = true;
      this.voicePlanText = checked.commands.map((step: VoiceCommand) => step.label).join(' → ');
      this.voiceCommandText = '请核对步骤，点击“执行以上步骤”或说“确认执行”';
      this.voiceConfirmationTimer = setTimeout(() => {
        if (!this.voiceParseValid(mode, current)) { return; }
        this.cancelVoiceParsing();
        this.voicePlanText = '';
        this.voiceCommandText = '计划已过期，请重新下达指令';
      }, 15000);
    } catch (error) {
      if (this.voiceParseValid(mode, current)) { this.voiceCommandText = `未执行：${(error as Error).message}`; }
    } finally {
      if (current === this.voiceParseGeneration) { this.voiceParsing = false; }
    }
  }

  private voiceParseValid(mode: number, current: number): boolean {
    return this.voiceMode && this.voiceListening && this.connected && this.previewReady && !this.disposed &&
      mode === this.voiceGeneration && current === this.voiceParseGeneration;
  }

  private async executeVoicePlan(plan: VoicePlan, text: string): Promise<void> {
    const command: VoiceCommand = plan.commands[0];
    if (plan.commands.length === 1 && command.kind === 'exit') { this.exitVoiceMode(); return; }
    if (plan.commands.length === 1 && command.kind === 'stop') { Haptics.hard(); this.emergencyStop(); return; }
    if (!this.connected || !this.previewReady) { this.voiceCommandText = '未执行：小车或画面未就绪'; return; }
    const mode = this.voiceGeneration;
    if (this.voiceQueueRunning && VoiceCommands.isContinuation(text) &&
      !plan.commands.some((step: VoiceCommand) => step.kind === 'stop' || step.kind === 'exit')) {
      const extended = VoiceCommands.parsePlan(`${this.voicePlanText}，${text}`.replace(/ → /g, '，'));
      if (extended.error.length > 0) { this.voiceCommandText = `未追加：${extended.error}`; return; }
      plan.commands.forEach((step: VoiceCommand) => this.voiceQueueCommands.push(step));
      this.voicePlanText = this.voiceQueueCommands.map((step: VoiceCommand) => step.label).join(' → ');
      this.voiceCommandText = `已追加 ${plan.commands.length} 步；${this.voiceQueueIndex + 1}/${this.voiceQueueCommands.length} · ` +
        this.voiceQueueCommands[this.voiceQueueIndex].label;
      return;
    }
    // A single speed/capture request may supplement an active motion without removing its deadline.
    if (plan.commands.length === 1 && this.voiceMotionTimer >= 0 &&
      (command.kind === 'capture' || command.kind === 'speed' || command.kind === 'speedStep')) {
      await this.performVoiceOperation(command, mode, this.voiceCommandGeneration, '');
      return;
    }
    this.cancelVoiceCommand();
    const current = this.voiceCommandGeneration;
    this.voiceQueueRunning = true;
    this.voiceQueueCommands = plan.commands;
    this.voicePlanText = plan.commands.map((step: VoiceCommand) => step.label).join(' → ');
    ++this.controlGeneration;
    this.pressedKey = '';
    this.resetVoiceSpeed();
    const stopped = await this.stopCurrent();
    if (!this.voicePlanValid(mode, current)) { return; }
    if (!stopped) { this.failVoicePlan(this.message, mode, current); return; }
    await this.runVoiceStep(plan.commands, 0, mode, current);
  }

  private voicePlanValid(mode: number, current: number): boolean {
    return this.voiceMode && this.voiceListening && this.connected && this.previewReady && !this.disposed &&
      mode === this.voiceGeneration && current === this.voiceCommandGeneration;
  }

  private failVoicePlan(reason: string, mode: number, current: number): void {
    if (!this.voicePlanValid(mode, current)) { return; }
    this.cancelVoiceCommand();
    ++this.controlGeneration;
    this.pressedKey = '';
    this.resetVoiceSpeed();
    this.stopCurrent();
    this.voiceCommandText = `${reason}；后续指令已取消`;
  }

  private async runVoiceStep(commands: VoiceCommand[], index: number, mode: number, current: number): Promise<void> {
    if (!this.voicePlanValid(mode, current)) { return; }
    if (index >= commands.length) {
      this.voiceQueueRunning = false;
      if (commands.length > 1) { this.voiceCommandText = `已完成全部 ${commands.length} 条指令`; }
      return;
    }
    const command = commands[index];
    this.voiceQueueIndex = index;
    const progress = commands.length > 1 ? `${index + 1}/${commands.length} · ` : '';
    if (command.kind === 'exit') { this.exitVoiceMode(); return; }
    if (command.kind === 'move') {
      this.voiceCommandText = `${progress}执行中：${command.label}`;
      await this.beginAction(command.key, true);
      if (!this.voicePlanValid(mode, current)) { return; }
      if (this.activeKey !== command.key) { this.failVoicePlan(this.message, mode, current); return; }
      Haptics.soft();
      this.voiceCommandText = `${progress}已执行：${command.label}`;
      this.voiceMotionTimer = setTimeout(() => {
        this.voiceMotionTimer = -1;
        this.finishVoiceMotion(commands, index, mode, current);
      }, command.value);
      return;
    }
    const accepted = await this.performVoiceOperation(command, mode, current, progress);
    if (!this.voicePlanValid(mode, current)) { return; }
    if (!accepted) { this.failVoicePlan(this.voiceCommandText, mode, current); return; }
    await this.runVoiceStep(commands, index + 1, mode, current);
  }

  private async finishVoiceMotion(commands: VoiceCommand[], index: number, mode: number, current: number): Promise<void> {
    if (!this.voicePlanValid(mode, current)) { return; }
    ++this.controlGeneration;
    this.pressedKey = '';
    this.resetVoiceSpeed();
    // Wait for the stop acknowledgement before starting any subsequent motion.
    const stopped = await this.stopCurrent();
    if (!this.voicePlanValid(mode, current)) { return; }
    if (!stopped) { this.failVoicePlan(this.message, mode, current); return; }
    this.voiceCommandText = `${commands[index].label} · 已停车`;
    Haptics.soft();
    await this.runVoiceStep(commands, index + 1, mode, current);
  }

  private async performVoiceOperation(command: VoiceCommand, mode: number, current: number,
    progress: string): Promise<boolean> {
    if (!this.voicePlanValid(mode, current)) { return false; }
    if (command.kind === 'stop') {
      this.voiceRecognition.discardPending();
      ++this.controlGeneration;
      this.pressedKey = '';
      this.resetVoiceSpeed();
      const stopped = await this.stopCurrent();
      if (!this.voicePlanValid(mode, current)) { return false; }
      this.voiceCommandText = stopped ? `${progress}已执行：停车` : this.message;
      if (stopped) { Haptics.hard(); }
      return stopped;
    }
    if (command.kind === 'capture') {
      if (this.captureBusy) { this.voiceCommandText = '截图保存中，请稍后重试'; return false; }
      this.voiceCommandText = `${progress}执行中：截图`;
      const saved = await this.capture();
      if (!this.voicePlanValid(mode, current)) { return false; }
      this.voiceCommandText = saved ? `${progress}已执行：截图已保存` : this.message;
      if (saved) { Haptics.soft(); }
      return saved;
    }
    if (this.speedBusy || (this.pressedKey.length > 0 && this.commandId.length === 0)) {
      this.voiceCommandText = '控制指令正在提交，请稍后调速'; return false;
    }
    const target = command.kind === 'speedStep' ?
      Math.max(0, Math.min(100, this.speed + command.value)) : command.value;
    this.speedDesired = target;
    this.sliderSpeed = target;
    this.speedPending = true;
    this.voiceCommandText = `${progress}执行中：速度 ${target}`;
    const accepted = await this.flushSpeed();
    if (!this.voicePlanValid(mode, current)) { return false; }
    this.voiceCommandText = accepted ? `${progress}已执行：速度 ${this.speed}` : this.message;
    if (accepted) { Haptics.soft(); }
    return accepted;
  }

  private nextId(): string {
    this.serial += 1;
    return `${Date.now()}-${this.serial}`;
  }

  private clearTimers(): void {
    if (this.statusTimer >= 0) { clearInterval(this.statusTimer); this.statusTimer = -1; }
    if (this.renewTimer >= 0) { clearInterval(this.renewTimer); this.renewTimer = -1; }
    if (this.speedTimer >= 0) { clearTimeout(this.speedTimer); this.speedTimer = -1; }
  }

  private async keepPreviewAwake(enabled: boolean): Promise<void> {
    const current = ++this.screenGeneration;
    try {
      const mainWindow = await window.getLastWindow(
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      if (current === this.screenGeneration) { await mainWindow.setWindowKeepScreenOn(enabled); }
    } catch (error) {
      // Window teardown must never delay disconnecting or stopping the car.
    }
  }

  private async connect(recovering: boolean = false, startup: boolean = false): Promise<void> {
    if (this.connecting || this.connected || this.disposed) { return; }
    if (recovering && (!this.connectionWanted || this.disposed)) { return; }
    this.connectionNotice = recovering ? '自动重连' : (startup ? '自动连接上次小车' : '连接小车');
    if (!this.api.setBaseUrl(this.endpoint)) {
      this.message = '车端地址无效';
      this.showConnectionToast(`${this.connectionNotice}失败：${this.message}`);
      return;
    }
    if (!recovering) { this.reconnectAttempt = 0; }
    if (!this.autonomyId) { this.patrolMode = false; }
    this.connectionWanted = true;
    if (this.reconnectTimer >= 0) { clearTimeout(this.reconnectTimer); this.reconnectTimer = -1; }
    const current = ++this.connectionGeneration;
    this.connecting = true;
    this.message = recovering ? '连接恢复中…' : '正在连接…';
    const opening = this.openConnection(current);
    this.connectionOpening = opening;
    try { await opening; }
    finally { if (this.connectionOpening === opening) { this.connectionOpening = null; } }
  }

  private async openConnection(current: number): Promise<void> {
    try {
      await this.connectionCleanup;
      if (current !== this.connectionGeneration || this.disposed) { return; }
      // Pin LAN traffic before opening the long-lived stream. A successful
      // first request does not prevent later Wi-Fi/cellular network handover.
      await this.networkRoute.bind();
      if (current !== this.connectionGeneration || this.disposed) { return; }
      const status: PhoneStatus = await this.api.status();
      if (current !== this.connectionGeneration || this.disposed) { return; }
      if (status.mode !== 'phone') { throw new Error('车端未进入phone模式'); }
      this.bootId = status.bootId;
      this.previewReady = false;
      this.failures = 0;
      this.connected = true;
      this.patrolMode = false;
      this.keepPreviewAwake(true);
      this.connecting = false;
      this.applyStatus(status);
      this.message = '已连接，等待实时画面…';
      this.statusTimer = setInterval(() => this.pollStatus(), 250);
      if (!this.dualCamera || (this.cameraSource === 'astra' ? !this.astraReady : !this.orangePiReady)) {
        this.cameraSource = this.astraReady || !this.orangePiReady ? 'astra' : 'orange_pi';
        this.cameraStatus = this.cameraSource === 'astra' ? (this.astraReady ? 'live' : 'waiting') :
          (this.orangePiReady ? 'live' : 'waiting');
      }
      this.startCamera(current);
    } catch (error) {
      if (current !== this.connectionGeneration || this.disposed) { return; }
      // Opening is about to finish; do not make its cleanup wait on itself.
      this.connectionOpening = null;
      this.connectionLost((error as Error).message);
    }
  }

  private async pollStatus(): Promise<void> {
    if (!this.connected) { return; }
    if (this.mapPose !== null && !this.hasFreshMapPose()) {
      this.mapPose = null;
      if (this.autonomyKind === 'navigation') { this.stopAutonomy(); }
    }
    const current = this.connectionGeneration;
    if (this.statusPollingGeneration === current) { return; }
    this.statusPollingGeneration = current;
    const serial = this.serial;
    try {
      const status = await this.api.status();
      if (!this.connected || current !== this.connectionGeneration) { return; }
      this.failures = 0;
      if (status.mode !== 'phone') { throw new Error('车端模式已改变'); }
      if (status.bootId !== this.bootId) { this.connectionLost('车端已重启，已停止控制'); return; }
      this.applyStatus(status, serial === this.serial);
      if (this.activeKey === 'z' && !status.moving) {
        ++this.controlGeneration;
        this.stopRenewTimer();
        this.activeKey = '';
        this.sessionId = '';
        this.commandId = '';
        this.message = '掉头已结束';
      }
    } catch (error) {
      if (!this.connected || current !== this.connectionGeneration) { return; }
      this.failures += 1;
      if (this.failures >= 2) { this.connectionLost('连接中断，车端将自动停车'); }
    } finally {
      if (this.statusPollingGeneration === current) { this.statusPollingGeneration = -1; }
    }
  }

  private applyStatus(status: PhoneStatus, syncSpeed: boolean = true): void {
    if (syncSpeed && !this.speedPending && this.speedTimer < 0 && !this.speedBusy) {
      this.speed = status.speed;
      this.speedDesired = status.speed;
      this.sliderSpeed = status.speed;
    }
    this.dualCamera = status.cameras !== undefined;
    this.astraReady = (status.cameras?.astra?.status ?? status.camera.status) === 'live';
    this.orangePiReady = status.cameras?.orange_pi?.status === 'live';
    this.cameraStatus = this.dualCamera ?
      (this.cameraSource === 'astra' ? status.cameras?.astra?.status : status.cameras?.orange_pi?.status) ?? 'unavailable' :
      status.camera.status;
    this.modelReady = status.modelReady === true;
    const pose = status.map?.pose;
    this.mapPose = status.map?.mapId === RoomMap.id && pose !== undefined && pose !== null &&
      RoomMap.validPose(pose) ? pose : null;
    this.mapPoseReceivedAt = Date.now();
    if (this.patrolMode && status.detection && status.detection.operationId === this.autonomyId &&
      status.detection.eventId !== this.lastDetectionId) {
      this.lastDetectionId = status.detection.eventId;
      this.showConnectionToast('巡检：' + status.detection.message);
    }
    if (this.autonomyId && ((this.autonomyKind === 'navigation' && this.mapPose === null) ||
      (this.autonomyKind === 'patrol' && !this.modelReady))) { this.stopAutonomy(); }
    const radar = RadarPresentation.read(status.lidar);
    this.radarFeedback(radar);
    this.lidarPoints = radar.points;
    this.frontMm = radar.frontMm;
    this.sector90Mm = radar.rightMm;
    this.sector270Mm = radar.leftMm;
    this.lidarReady = radar.ready;
    const age = status.lidar.age_seconds;
    this.radarFreshness = !radar.ready ? '暂无新鲜扫描' :
      (typeof age === 'number' && Number.isFinite(age) && age >= 0 ?
        `最近扫描 ${age.toFixed(1)} 秒前` : '扫描已更新');
  }

  private radarFeedback(radar: RadarReadings): void {
    if (!this.connected || this.disposed || !radar.ready) { return; }
    const previous: number[] = [
      RadarPresentation.level(this.frontMm, this.lidarReady),
      RadarPresentation.level(this.sector270Mm, this.lidarReady),
      RadarPresentation.level(this.sector90Mm, this.lidarReady)
    ];
    const next: number[] = [
      RadarPresentation.level(radar.frontMm, radar.ready),
      RadarPresentation.level(radar.leftMm, radar.ready),
      RadarPresentation.level(radar.rightMm, radar.ready)
    ];
    let feedback: number = 0;
    for (let index = 0; index < next.length; index++) {
      if (next[index] >= 2 && next[index] !== previous[index]) {
        feedback = Math.max(feedback, next[index]);
      }
    }
    // Merge simultaneous entries into one pulse, with red taking priority.
    if (feedback === 3) { RadarHaptics.danger(); }
    else if (feedback === 2) { RadarHaptics.warning(); }
  }

  private stopRenewTimer(): void {
    if (this.renewTimer >= 0) { clearInterval(this.renewTimer); this.renewTimer = -1; }
    this.renewing = false;
  }

  private async stopCurrent(): Promise<boolean> {
    this.stopRenewTimer();
    const oldSession = this.sessionId;
    this.sessionId = '';
    this.commandId = '';
    this.activeKey = '';
    if (oldSession.length > 0) {
      try {
        await this.api.stop(oldSession);
      } catch (error) {
        this.message = '停车响应失败，等待车端超时停车';
        return false;
      }
    }
    return true;
  }

  private disconnect(): void {
    ++this.mapRequestGeneration;
    this.exitVoiceMode(false);
    const autonomousStop = this.stopAutonomy();
    ++this.cameraGeneration;
    ++this.connectionGeneration;
    this.connectionWanted = false;
    this.previewReady = false;
    if (this.reconnectTimer >= 0) { clearTimeout(this.reconnectTimer); this.reconnectTimer = -1; }
    ++this.controlGeneration;
    this.pressedKey = '';
    this.clearTimers();
    this.connected = false;
    this.keepPreviewAwake(false);
    this.connecting = false;
    this.cameraStatus = 'unavailable';
    this.astraReady = false;
    this.orangePiReady = false;
    this.modelReady = false;
    this.mapPose = null;
    this.lastDetectionId = '';
    this.lidarReady = false;
    this.lidarPoints = 0;
    this.radarFreshness = '等待扫描';
    this.frontMm = null;
    this.sector90Mm = null;
    this.sector270Mm = null;
    this.cameraFrame = undefined;
    this.previewFps = 0;
    this.speedPending = false;
    this.cameraStream.stop();
    this.connectionCleanup = this.closeConnection(this.connectionOpening, this.connectionCleanup, autonomousStop);
    if (!this.disposed) { this.message = '已断开'; }
  }

  private async closeConnection(opening: Promise<void> | null, previous: Promise<void>, autonomousStop: Promise<boolean>): Promise<void> {
    const stopping = this.stopCurrent();
    await previous;
    await stopping;
    await autonomousStop;
    if (opening !== null) { try { await opening; } catch (error) { /* Already cancelled. */ } }
    await this.networkRoute.release();
  }

  private connectionLost(text: string): void {
    // Start recovery only after live video, then allow bounded retries while
    // the server restarts. Manual/startup failures still require user action.
    const recovering = this.connectionNotice === '自动重连' && this.reconnectAttempt > 0;
    const recover = this.connectionWanted && !this.disposed &&
      (this.previewReady || recovering) && this.reconnectAttempt < this.maxReconnectAttempts;
    const failedBeforeFrame = !this.previewReady;
    const notice = this.connectionNotice;
    hilog.warn(0xA57A, 'AstraConnection',
      'connection lost: %{public}s; ready=%{public}s attempt=%{public}s',
      text, this.previewReady.toString(), this.reconnectAttempt.toString());
    this.disconnect();
    this.connectionWanted = recover;
    this.message = recover ? `${text}，正在尝试恢复连接…` :
      (failedBeforeFrame ? `${notice}失败：${text}，请手动连接` : text);
    this.showConnectionToast(this.message);
    if (recover) {
      const current = this.connectionGeneration;
      this.reconnectAttempt++;
      const delayMs = this.reconnectAttempt === 1 ? 500 : (this.reconnectAttempt === 2 ? 2000 : 4000);
      hilog.info(0xA57A, 'AstraConnection', 'recovery attempt=%{public}s delayMs=%{public}s',
        this.reconnectAttempt.toString(), delayMs.toString());
      this.reconnectTimer = setTimeout(() => {
        this.reconnectTimer = -1;
        if (current === this.connectionGeneration && this.connectionWanted && !this.disposed) {
          this.connect(true);
        }
      }, delayMs);
    }
  }

  private async ensureSession(current: number): Promise<string> {
    // Share session creation between commands and speed changes. Serialize
    // across gesture generations so a late speed request cannot replace one.
    if (this.sessionOpening !== null) {
      if (this.sessionOpeningGeneration === current) { return await this.sessionOpening; }
      try { await this.sessionOpening; } catch (error) { /* Old gesture cancelled. */ }
    }
    if (!this.connected || current !== this.controlGeneration) { throw new Error('控制已取消'); }
    if (this.sessionId.length > 0) { return this.sessionId; }
    this.sessionOpeningGeneration = current;
    const opening = this.openSession(current);
    this.sessionOpening = opening;
    try { return await opening; }
    finally { if (this.sessionOpening === opening) { this.sessionOpening = null; } }
  }

  private async openSession(current: number): Promise<string> {
    const session: PhoneSession = await this.api.session();
    if (!this.connected || current !== this.controlGeneration) {
      await this.api.stop(session.sessionId);
      throw new Error('控制已取消');
    }
    this.sessionId = session.sessionId;
    return session.sessionId;
  }

  private async beginAction(key: string, held: boolean): Promise<void> {
    if (this.autonomyId || this.autonomyBusy || this.patrolMode) { return; }
    if (!this.connected || !this.previewReady) { this.showUnavailable(); return; }
    if (held && this.pressedKey.length > 0) { return; }
    const current = ++this.controlGeneration;
    this.pressedKey = held ? key : '';
    const stopped = await this.stopCurrent();
    if (!this.connected || current !== this.controlGeneration) { return; }
    if (this.voiceMode && !stopped) { this.pressedKey = ''; return; }
    try {
      const session = await this.ensureSession(current);
      if (!this.connected || current !== this.controlGeneration) {
        await this.api.stop(session);
        return;
      }
      const id = this.nextId();
      const result: PhoneResult = await this.api.command(session, ++this.serial, id, key);
      if (!this.connected || current !== this.controlGeneration) {
        await this.api.stop(session);
        return;
      }
      if (result.accepted === false) { throw new Error('车端未接受指令'); }
      this.speed = result.speed;
      this.activeKey = held || key === 'z' ? key : '';
      this.commandId = this.activeKey.length > 0 ? id : '';
      this.message = `已执行 ${key}`;
      if (this.activeKey.length > 0) {
        this.renewTimer = setInterval(() => this.renew(current), 150);
      }
      if (this.speedDesired !== this.speed) { this.flushSpeed(); }
    } catch (error) {
      if (current !== this.controlGeneration || !this.connected) { return; }
      this.message = `控制失败：${(error as Error).message}`;
      await this.stopCurrent();
    }
  }

  private async renew(current: number): Promise<void> {
    if (this.renewing || !this.connected || current !== this.controlGeneration || !this.commandId) { return; }
    this.renewing = true;
    try {
      await this.api.renew(this.sessionId, this.commandId);
    } catch (error) {
      if (current !== this.controlGeneration) { return; }
      if (this.activeKey === 'z') {
        try {
          const status = await this.api.status();
          if (this.connected && current === this.controlGeneration && status.mode === 'phone' && !status.moving) {
            ++this.controlGeneration;
            this.stopRenewTimer();
            this.sessionId = '';
            this.commandId = '';
            this.activeKey = '';
            this.applyStatus(status);
            this.message = '掉头已结束';
            return;
          }
        } catch (statusError) {
          // Fall through to the ordinary connection-loss stop.
        }
      }
      if (current === this.controlGeneration) { this.connectionLost('运动续期失败，已停止控制'); }
    } finally {
      this.renewing = false;
    }
  }

  private endAction(key: string): void {
    if (this.pressedKey !== key) { return; }
    this.pressedKey = '';
    ++this.controlGeneration;
    this.stopCurrent();
    this.message = '已停车';
  }

  private emergencyStop(): void {
    this.stopAutonomy();
    if (this.voiceMode) {
      this.cancelVoiceCommand();
      this.voiceRecognition.discardPending();
      this.speedPending = false;
      this.speedDesired = this.speed;
      this.sliderSpeed = this.speed;
      if (this.speedTimer >= 0) { clearTimeout(this.speedTimer); this.speedTimer = -1; }
      this.voiceCommandText = '已发送停车指令';
    }
    if (!this.connected) { this.showUnavailable(); return; }
    ++this.controlGeneration;
    this.pressedKey = '';
    this.stopCurrent();
    this.message = '已发送停车指令';
  }

  private async stepSpeed(key: string): Promise<void> {
    this.changeSpeed(Math.min(100, Math.max(0, this.sliderSpeed + (key === 'up' ? 20 : -20))));
  }

  private changeSpeed(value: number): void {
    if (this.autonomyId || this.autonomyBusy || this.patrolMode) { return; }
    if (!this.connected || !this.previewReady) { this.showUnavailable(); this.sliderSpeed = this.speed; return; }
    this.speedDesired = Math.round(value);
    this.speedPending = true;
    this.sliderSpeed = this.speedDesired;
    // Throttle while dragging; a debounce would wait until the finger stops.
    if (this.speedTimer < 0) {
      this.speedTimer = setTimeout(() => { this.speedTimer = -1; this.flushSpeed(); }, 120);
    }
  }

  private async flushSpeed(): Promise<boolean> {
    if (this.autonomyId || this.autonomyBusy || this.patrolMode) { return false; }
    if (!this.connected || this.speedBusy) { return false; }
    // Let the initial movement command establish its lease before adjusting it.
    if (this.pressedKey.length > 0 && this.commandId.length === 0) { return false; }
    this.speedBusy = true;
    const current = this.controlGeneration;
    const target = this.speedDesired;
    let accepted = false;
    try {
      const session = await this.ensureSession(current);
      if (!this.connected || current !== this.controlGeneration) { return false; }
      const result = await this.api.speed(session, ++this.serial, this.nextId(), target);
      if (!this.connected || current !== this.controlGeneration || session !== this.sessionId) { return false; }
      if (result.accepted === false) { throw new Error('车端未接受调速指令'); }
      this.speed = result.speed;
      accepted = true;
      this.speedPending = this.speedDesired !== target;
      if (this.speedDesired === target) { this.sliderSpeed = result.speed; }
      if (this.activeKey === 'z') {
        ++this.controlGeneration;
        this.stopRenewTimer();
        this.activeKey = '';
        this.commandId = '';
      }
    } catch (error) {
      if (current !== this.controlGeneration || !this.connected) { return false; }
      this.message = `调速失败：${(error as Error).message}`;
      this.speedDesired = this.speed;
      this.speedPending = false;
      this.sliderSpeed = this.speed;
    }
    finally {
      this.speedBusy = false;
      if (this.connected && this.speedDesired !== this.speed &&
        (accepted || current !== this.controlGeneration)) { this.flushSpeed(); }
    }
    return accepted;
  }

  private showUnavailable(): void {
    const now = Date.now();
    if (now - this.lastUnavailableAt < 1800) { return; }
    this.lastUnavailableAt = now;
    this.getUIContext().getPromptAction().showToast({ message: '小车未连接', duration: 2000 });
  }

  private refreshCaptures(): void {
    if (!this.captureStore) { return; }
    try { this.captures = this.captureStore.list(); }
    catch (error) { this.message = `读取图库失败：${(error as Error).message}`; }
  }

  private removeCapture(name: string): void {
    if (!this.captureStore) { return; }
    try {
      this.captureStore.remove(name);
      this.refreshCaptures();
      this.message = '截图已删除';
    } catch (error) { this.message = `删除失败：${(error as Error).message}`; }
  }

  private async downloadCapture(item: CaptureItem): Promise<void> {
    if (!this.captureStore) { return; }
    try {
      const saved = await this.captureStore.download(item);
      if (saved) { this.message = '已下载到系统相册'; }
    } catch (error) { this.message = `下载失败：${(error as Error).message}`; }
  }

  private async capture(): Promise<boolean> {
    if (!this.connected) { this.showUnavailable(); return false; }
    if (this.captureBusy || !this.captureStore) { return false; }
    this.captureBusy = true;
    try {
      const capture = await this.api.capture(this.dualCamera ? this.cameraSource : '');
      this.message = `车端已保存 ${capture.captureId}，正在下载…`;
      const jpeg = await this.api.downloadCapture(capture.captureId);
      this.captureStore.save(jpeg);
      this.refreshCaptures();
      this.message = '截图已保存到车端和应用图库';
      return true;
    } catch (error) { this.message = `截图保存失败：${(error as Error).message}`; return false; }
    finally { this.captureBusy = false; }
  }

  @Builder
  private ConnectionSheet() {
    Scroll(this.connectionScroller) {
      Column({ space: 10 }) {
        Column({ space: 8 }) {
          Text('车端地址').fontSize(13).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).width('100%')
          TextInput({ text: this.endpoint, placeholder: 'http://192.168.8.204:8080' })
            .width('100%').height(48).backgroundColor($r('app.color.input_background')).borderRadius(13)
            .fontColor($r('app.color.text_primary')).enabled(!this.connectionWanted)
            .onChange((value: string) => this.endpoint = value)
          Text('请连接小车Wi-Fi并填写车端IP和端口，默认http://192.168.8.204:8080')
            .fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
          Button(this.connectionWanted ? (this.connected ? '断开连接' : '取消连接') : '连接')
            .width('100%').height(48).fontColor($r('app.color.white'))
            .backgroundColor(this.connectionWanted ? $r('app.color.danger') : $r('app.color.accent_green'))
            .borderRadius(14)
            .onClick(() => { Haptics.hard(); if (this.connectionWanted) { this.disconnect(); } else { this.connect(); } })
          Text(this.message).fontSize(12).fontColor($r('app.color.text_secondary')).width('100%').maxLines(2)
        }.width('100%').alignItems(HorizontalAlign.Start)
          .opacity(this.connectionAnimStep1).translate({ y: this.connectionAnimStep1 ? 0 : 12 })
        ConnectionIndicators({ connected: this.connected, astraReady: this.astraReady, orangePiReady: this.orangePiReady,
          lidarReady: this.lidarReady, modelReady: this.modelReady })
          .opacity(this.connectionAnimStep2).translate({ y: this.connectionAnimStep2 ? 0 : 12 })
        Column({ space: 8 }) {
          Text('视频预览 · 16:9').fontSize(13).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_control')).width('100%')
          Stack({ alignContent: Alignment.Center }) {
            if (this.connected && this.cameraStatus === 'live' && this.cameraFrame !== undefined) {
              Image(this.cameraFrame).width('100%').height('100%').objectFit(ImageFit.Contain)
            } else {
              Text('暂无预览').fontSize(12).fontColor($r('app.color.camera_hint'))
            }
            RadarWarningHud({ scanning: this.lidarReady,
              frontMm: this.frontMm, leftMm: this.sector270Mm, rightMm: this.sector90Mm,
              pictureWidth: this.connectionPreviewWidth, pictureHeight: this.connectionPreviewWidth * 9 / 16,
              ringWidth: this.connectionPreviewWidth * 0.62 })
          }.width('100%').aspectRatio(16 / 9)
            .backgroundColor($r('app.color.camera_background')).borderRadius(14).clip(true)
            .onAreaChange((oldValue: Area, newValue: Area) => {
              const width: number = Number(newValue.width);
              if (Number.isFinite(width) && width > 0) { this.connectionPreviewWidth = width; }
            })
          Text(`雷达读数 左 ${RadarPresentation.rawText(this.sector270Mm)} / ` +
            `前 ${RadarPresentation.rawText(this.frontMm)} / 右 ${RadarPresentation.rawText(this.sector90Mm)}`)
            .fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
          Text(this.radarFreshness)
            .fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start)
          .opacity(this.connectionAnimStep3).translate({ y: this.connectionAnimStep3 ? 0 : 12 })
      }
      .width('100%').alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Start)
      .padding({ left: 16, right: 16, top: 14, bottom: 24 })
    }
    .width('100%').height('100%').align(Alignment.TopStart).scrollBar(BarState.On)
    .onAppear(() => this.connectionScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false }))
    .backgroundColor($r('app.color.page_background'))
  }

  @Builder
  private PageMap(name: string) {
    if (name === 'Gallery') {
      CaptureGallery({ items: this.captures, onRemove: (itemName: string) => this.removeCapture(itemName),
        onDownload: (item: CaptureItem) => this.downloadCapture(item) })
    } else if (name === 'Map') {
      MapScreen({ landscape: this.isLandscape, connected: this.connected, pose: this.mapPose,
        goal: this.mapGoal, speed: this.mapSpeed, cameraFrame: $cameraFrame,
        cameraLabel: this.cameraLabel(), cameraStatus: this.cameraStatus, previewFps: this.previewFps,
        running: this.navigationRunning, busy: this.autonomyBusy, status: this.autonomyMessage,
        onTarget: (goal: MapPoint) => this.requestMapTarget(goal),
        onSpeed: (value: number) => this.changeMapSpeed(value),
        onCameraSwitch: () => this.switchMapCamera(),
        onStop: () => this.stopMap(), onBack: () => { this.pageStack.pop(); },
        onLeave: () => this.leaveMap() })
    }
  }

  @Builder
  private SurfaceAction(icon: Resource, label: string, action: () => void, selected: boolean = false) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph(icon).fontSize(20).fontColor([Color.White])
    }
    .width(40).height(40).backgroundColor(selected ? '#B3268B65' : '#40000000')
    .accessibilityText(label)
    .onClick(action)
  }

  @Builder
  private LandscapeHome() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.connected && this.cameraStatus === 'live' && this.cameraFrame !== undefined) {
          // The 16:9 feed keeps its aspect; the surrounding surface stays centred so
          // the bands above/below or left/right are symmetric instead of one-sided.
          Image(this.cameraFrame).width('100%').height('100%').objectFit(ImageFit.Contain)
        } else {
          Column({ space: 5 }) {
            Text('监看画面').fontSize(19).fontWeight(FontWeight.Bold).fontColor(Color.White)
            Text(this.connected ? '摄像头暂不可用' : '连接小车后显示实时画面')
              .fontSize(12).fontColor('#B8C8D2')
          }
        }
        RadarWarningHud({ scanning: this.lidarReady,
          frontMm: this.frontMm, leftMm: this.sector270Mm, rightMm: this.sector90Mm,
          pictureWidth: this.pictureWidth(), pictureHeight: this.pictureHeight(),
          ringWidth: Math.min(560, this.pictureWidth() * 0.62) })
        Row({ space: 8 }) {
          this.SurfaceAction($r('sys.symbol.connection'), '连接', () => { Haptics.hard(); this.openConnectionSheet(); })
          this.SurfaceAction($r('sys.symbol.picture'), '图库', () => { Haptics.hard(); this.openGallery(); })
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.more')).fontSize(20).fontColor([Color.White])
          }.width(40).height(40).backgroundColor('#40000000').accessibilityText('更多模式')
            .bindMenu([
              { value: this.voiceMode ? '退出语音模式' : '语音模式', action: () => this.selectVoiceMode() },
              { value: '地图模式', action: () => this.openMap() },
              { value: this.patrolMode ? '停止巡检模式' : '巡检模式', action: () => this.togglePatrol() }
            ])
        }
        .position({ x: Math.max(12, this.pictureWidth() - 148), y: 10 })

        Row() {
          this.SurfaceAction($r('sys.symbol.arrow_triangle_2_circlepath_camera'), '切换摄像头', () => this.switchCamera())
        }.position({ x: 12, y: 8 })
        if (!this.voiceMode && !this.patrolMode) {
        Row({ space: 5 }) {
          Text(`速度 ${this.sliderSpeed}`)
            .width(54).fontSize(11).fontWeight(FontWeight.Bold).fontColor(Color.White)
          Slider({ value: this.sliderSpeed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
            .layoutWeight(1).height(32).trackThickness(3).blockSize({ width: 12, height: 12 })
            .selectedColor('#CC62E6A7').blockColor('#E6FFFFFF').trackColor('#55FFFFFF')
            .onChange((value: number) => {
              if (Date.now() - this.lastLandscapeSliderVibration > 80) {
                Haptics.soft();
                this.lastLandscapeSliderVibration = Date.now();
              }
              this.changeSpeed(value);
            })
        }
        .width(220).height(32).padding({ left: 8, right: 8 })
        .backgroundColor('#40000000').borderRadius(10)
        .position({ x: 58, y: 8 })
        }

        Text(`${this.cameraLabel()} · ${this.previewFps} FPS`)
          .fontSize(10).fontColor(Color.White)
          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .backgroundColor('#40000000').borderRadius(8)
          .position({ x: 12, y: 46 }).hitTestBehavior(HitTestMode.None)

        if (this.voiceMode) {
          Scroll() {
            VoiceControlPanel({ listening: this.voiceListening, transcript: this.voiceTranscript,
              command: this.voiceCommandText, plan: this.voicePlanText, compact: true, captureBusy: this.captureBusy,
              needsConfirmation: this.voiceNeedsConfirmation,
              parsing: this.voiceParsing,
              onConfirm: () => { this.executeVoiceCommand('确认执行'); },
              onCancel: () => { Haptics.hard(); this.emergencyStop(); },
              onCapture: () => { Haptics.hard(); this.capture(); } })
          }
          .width(Math.min(440, this.pictureWidth() - 48))
          .height(Math.max(0, Math.min(202, this.pictureHeight() - 126)))
          .scrollBar(BarState.Off)
          .position({ x: (this.pictureWidth() - Math.min(440, this.pictureWidth() - 48)) / 2,
            y: Math.max(58, this.pictureHeight() - 270) })
          Button('停车 · 急停').width(132).height(44).fontSize(14).fontWeight(FontWeight.Bold)
            .fontColor(Color.White).backgroundColor('#E6D94040').borderRadius(14)
            .position({ x: this.padInset(), y: this.pictureHeight() - 58 })
            .onClick(() => { Haptics.hard(); this.emergencyStop(); })
          Button(this.captureBusy ? '保存中…' : '截图').width(100).height(44).fontSize(14)
            .fontColor(Color.White).backgroundColor('#B30A84FF').borderRadius(14)
            .enabled(!this.captureBusy)
            .position({ x: this.pictureWidth() - 100 - this.padInset(), y: this.pictureHeight() - 58 })
            .onClick(() => { Haptics.hard(); this.capture(); })
        } else if (this.patrolMode) {
          Text(this.connected ? '巡检模式进行中' : '巡检模式预览 · 未连接')
            .fontSize(16).fontColor(Color.White).padding(10).backgroundColor('#99000000').borderRadius(12)
          Button('停车 · 急停').width(132).height(44).backgroundColor('#E6D94040')
            .position({ x: this.padInset(), y: this.pictureHeight() - 58 })
            .onClick(() => this.emergencyStop())
        } else {
        LandscapeControlPad({
          padDiameter: this.padSize(), drive: true, activeKey: this.activeKey,
          canStart: (key: string) => this.pressedKey.length === 0,
          onStart: (key: string) => { Haptics.soft(); this.beginAction(key, true); },
          onEnd: (key: string) => this.endAction(key),
          onStop: () => { Haptics.hard(); this.emergencyStop(); }
        })
          .position({ x: this.padInset(), y: this.pictureHeight() - this.padSize() - this.padInset() })

        LandscapeControlPad({
          padDiameter: this.padSize(), drive: false, activeKey: this.activeKey, captureBusy: this.captureBusy,
          canStart: (key: string) => this.pressedKey.length === 0,
          onStart: (key: string) => { Haptics.soft(); this.beginAction(key, true); },
          onEnd: (key: string) => this.endAction(key),
          onCapture: () => { Haptics.hard(); this.capture(); }
        })
          .position({ x: this.pictureWidth() - this.padSize() - this.padInset(),
            y: this.pictureHeight() - this.padSize() - this.padInset() })

        Row() {
          Text(this.message)
            .constraintSize({ maxWidth: this.messageWidth() }).textAlign(TextAlign.Center)
            .fontSize(10).fontColor(Color.White).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor('#66000000').borderRadius(8)
        }
        .width(this.pictureWidth()).height(26).justifyContent(FlexAlign.Center)
        .position({ x: 0, y: this.pictureHeight() - 30 }).hitTestBehavior(HitTestMode.None)
        }
      }
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
      .width(this.pictureWidth()).height(this.pictureHeight())
      .backgroundColor(Color.Black).clip(true)
    }
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
    .width('100%').height('100%').backgroundColor(Color.Black)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      const width: number = Number(newValue.width);
      const height: number = Number(newValue.height);
      if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) { return; }
      this.landscapeContentWidth = width;
      this.landscapeContentHeight = height;
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
    HdsNavigation(this.pageStack) {
      if (this.isLandscape) {
        this.LandscapeHome()
      } else {
      Column({ space: 4 }) {
        ConnectionIndicators({ connected: this.connected, astraReady: this.astraReady, orangePiReady: this.orangePiReady,
          lidarReady: this.lidarReady, modelReady: this.modelReady, onOpen: () => this.openConnectionSheet() })
          .opacity(this.homeAnimStep1).translate({ y: this.homeAnimStep1 ? 0 : 20 })
        Stack({ alignContent: Alignment.Center }) {
          if (this.connected && this.cameraStatus === 'live' && this.cameraFrame !== undefined) {
            Image(this.cameraFrame).width('100%').height('100%').objectFit(ImageFit.Contain)
          } else {
            Column({ space: 5 }) {
              Text('监看画面').fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.camera_text'))
              Text(this.connected ? '摄像头暂不可用' : '连接小车后显示实时画面')
                .fontSize(12).fontColor($r('app.color.camera_hint'))
            }
          }
          RadarWarningHud({ scanning: this.lidarReady,
            frontMm: this.frontMm, leftMm: this.sector270Mm, rightMm: this.sector90Mm,
            pictureWidth: this.portraitPreviewWidth, pictureHeight: this.portraitPreviewWidth * 9 / 16,
            ringWidth: this.portraitPreviewWidth * 0.62 })
          Text(this.captureBusy ? '保存中…' : `${this.cameraLabel()} · ${this.previewFps} FPS · 轻触截图`)
            .fontSize(10).fontColor($r('app.color.white')).padding(7).backgroundColor('#77000000')
            .borderRadius(10).position({ x: 10, y: 10 }).hitTestBehavior(HitTestMode.None)
          Row() {}.width('100%').height('100%').accessibilityText('截图')
            .onClick(() => { Haptics.hard(); this.capture(); })
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.arrow_triangle_2_circlepath_camera')).fontSize(20).fontColor([Color.White])
          }.width(40).height(40).backgroundColor('#66000000').accessibilityText('切换摄像头')
            .position({ x: this.portraitPreviewWidth - 50, y: 8 }).onClick(() => this.switchCamera())
        }
        .width('100%').aspectRatio(16 / 9).backgroundColor($r('app.color.camera_background')).borderRadius(18)
        .scale({ x: this.previewPressed ? 0.985 : 1, y: this.previewPressed ? 0.985 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .visualEffect(new hdsEffect.HdsEffectBuilder()
          .pressShadow(this.previewPressed ? hdsEffect.PressShadowType.BLEND_WHITE : hdsEffect.PressShadowType.NONE)
          .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
            options: { color: '#FFFFFF', intensity: this.previewPressed ? 7 : 0, height: 100 } }).buildEffect())
        .clip(true)
        .onAreaChange((oldValue: Area, newValue: Area) => {
          const width: number = Number(newValue.width);
          if (Number.isFinite(width) && width > 0) { this.portraitPreviewWidth = width; }
        })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.previewPressed = true; }
          if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.previewPressed = false; }
        })
        .opacity(this.homeAnimStep2).translate({ y: this.homeAnimStep2 ? 0 : 20 })
        if (this.voiceMode) {
          Scroll() {
            VoiceControlPanel({ listening: this.voiceListening, transcript: this.voiceTranscript,
              command: this.voiceCommandText, plan: this.voicePlanText, captureBusy: this.captureBusy,
              needsConfirmation: this.voiceNeedsConfirmation,
              parsing: this.voiceParsing,
              onConfirm: () => { this.executeVoiceCommand('确认执行'); },
              onCancel: () => { Haptics.hard(); this.emergencyStop(); },
              onCapture: () => { Haptics.hard(); this.capture(); } })
          }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
        } else if (this.patrolMode) {
          Text(this.connected ? '巡检模式进行中' : '巡检模式预览 · 未连接')
            .fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            .layoutWeight(1).width('100%').textAlign(TextAlign.Center)
        } else {
        DriveControls({ connected: this.connected, activeKey: this.activeKey, sliderSpeed: this.sliderSpeed,
          canStart: (key: string) => this.pressedKey.length === 0,
          onStart: (key: string) => this.beginAction(key, true),
          onEnd: (key: string) => this.endAction(key),
          onCapture: () => { Haptics.hard(); this.capture(); },
          onSpeedChange: (value: number) => this.changeSpeed(value),
          onUnavailable: () => this.showUnavailable() })
          .opacity(this.homeAnimStep3).translate({ y: this.homeAnimStep3 ? 0 : 20 })
        }
        Button('停车 · 急停')
          .width('100%').height(40).fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.white')).backgroundColor($r('app.color.danger')).borderRadius(13)
          .onClick(() => { Haptics.hard(); this.emergencyStop(); })
          .opacity(this.homeAnimStep3)
        Text(this.message).fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
          .textAlign(TextAlign.Center).padding({ top: 4, bottom: 4 })
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .opacity(this.homeAnimStep3).translate({ y: this.homeAnimStep3 ? 0 : 20 })
        Blank()
      }
      .width('100%').height('100%')
      .padding({ left: 14, right: 14, top: 4, bottom: 4 })
      .backgroundColor($r('app.color.page_background'))
      }
    }
    .mode(NavigationMode.Stack)
    .navDestination(this.PageMap)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideTitleBar(this.isLandscape)
    .hideBackButton(true)
    .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
    .background(this.isLandscape ? Color.Black : $r('app.color.page_background'))
    .onAreaChange((oldValue: Area, newValue: Area) => {
      this.updateViewport(Number(newValue.width), Number(newValue.height));
    })
    // Portrait keeps the system status/cutout area above the title bar. Only
    // landscape expands through the top edge for the immersive video surface.
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], this.isLandscape ?
      [LayoutSafeAreaEdge.ALL] : [LayoutSafeAreaEdge.BOTTOM])
    .titleBar({
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0), blurEffectiveEndOffset: LengthMetrics.vp(20) },
        systemMaterialEffect: { materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.EXQUISITE },
        originalStyle: { backgroundStyle: { backgroundColor: $r('app.color.page_background') },
          contentStyle: { titleStyle: { mainTitleColor: $r('app.color.text_primary') },
            menuStyle: { backgroundColor: $r('app.color.input_background'), iconColor: $r('app.color.text_primary') } } },
        scrollEffectStyle: { backgroundStyle: { backgroundColor: $r('app.color.page_background') },
          contentStyle: { titleStyle: { mainTitleColor: $r('app.color.text_primary') },
            menuStyle: { backgroundColor: $r('app.color.input_background'), iconColor: $r('app.color.text_primary') } } }
      },
      content: {
        title: { mainTitle: 'Astra Plus Drive' },
        menu: { maxCount: 3, value: [
          { content: { label: '连接', icon: $r('sys.symbol.connection'), isEnabled: true,
            action: () => { Haptics.hard(); this.openConnectionSheet(); } } },
          { content: { label: '图库', icon: $r('sys.symbol.picture'), isEnabled: true,
            action: () => { Haptics.hard(); this.openGallery(); } } },
          { content: { label: this.voiceMode ? '退出语音模式' : '语音模式', icon: $r('sys.symbol.mic'), isEnabled: true,
            action: () => this.selectVoiceMode() } },
          { content: { label: '地图模式', icon: $r('sys.symbol.map'), isEnabled: true,
            action: () => this.openMap() } },
          { content: { label: this.patrolMode ? '停止巡检模式' : '巡检模式', icon: $r('sys.symbol.magnifyingglass'), isEnabled: true,
            action: () => this.togglePatrol() } }
        ] }
      }
    })
    .bindSheet($$this.showConnection, this.ConnectionSheet(), {
      height: SheetSize.LARGE, showClose: true, title: { title: '连接小车' },
      backgroundColor: $r('app.color.page_background'),
      onAppear: () => this.startConnectionEntrance(),
      onWillDismiss: (action: DismissSheetAction) => { Haptics.hard(); action.dismiss(); },
      onDisappear: () => { this.stopConnectionEntrance(); this.showConnection = false; }
    })
    if (this.patrolMode) {
      PatrolModeGlow()
        .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
        .hitTestBehavior(HitTestMode.None)
    } else if (this.voiceMode) {
      VoiceModeGlow()
        .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
        .hitTestBehavior(HitTestMode.None)
    }
    }
    .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
    .backgroundColor(this.isLandscape ? Color.Black : $r('app.color.page_background'))
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], this.isLandscape ?
      [LayoutSafeAreaEdge.ALL] : [LayoutSafeAreaEdge.BOTTOM])
  }
}
