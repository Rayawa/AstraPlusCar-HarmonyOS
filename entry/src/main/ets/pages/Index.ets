import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { curves, LengthMetrics, window } from '@kit.ArkUI';
import { HdsNavigation } from '@hms.hds.hdsBaseComponent';
import { hdsEffect, hdsMaterial, HdsNavigationTitleMode, ScrollEffectType } from '@kit.UIDesignKit';
import { CaptureStore, CaptureItem } from '../services/CaptureStore';
import { ConnectionIndicators } from '../components/ConnectionIndicators';
import { DriveScreen } from '../components/DriveScreen';
import { CaptureGallery } from '../components/CaptureGallery';
import { PhoneApi, PhoneStatus, PhoneSession, PhoneResult, PhoneVoicePlan, PhoneAutonomy, PhonePersonBox, MapObstacle, MapPoint, MapPose } from '../services/PhoneApi';
import { LocalNetworkRoute } from '../services/LocalNetworkRoute';
import { Haptics } from '../services/Haptics';
import { RadarHaptics } from '../services/RadarHaptics';
import { image } from '@kit.ImageKit';
import { CameraStream } from '../services/CameraStream';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { VoiceRecognition } from '../services/VoiceRecognition';
import { VoiceCommands, VoiceCommand, VoicePlan } from '../services/VoiceCommands';
import { VoicePlaces } from '../services/VoicePlaces';
import { VoiceControlPanel } from '../components/VoiceControlPanel';
import { VoiceModeGlow } from '../components/VoiceModeGlow';
import { PatrolModeGlow } from '../components/PatrolModeGlow';
import { MapScreen } from '../components/MapScreen';
import { RoomMap } from '../services/RoomMap';
import { RadarPresentation, RadarReadings } from '../services/RadarPresentation';

@Entry
@Component
struct Index {
  private readonly api: PhoneApi = new PhoneApi();
  private readonly cameraStream: CameraStream = new CameraStream();
  private readonly mapSecondaryStream: CameraStream = new CameraStream();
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
  private voiceNavOperationId: string = '';
  private voiceMapGoal: boolean = false;
  private voiceNavigationLease: boolean = false;
  private readonly networkRoute: LocalNetworkRoute = new LocalNetworkRoute();
  private readonly pageStack: NavPathStack = new NavPathStack();
  private readonly connectionScroller: Scroller = new Scroller();
  private modeGeneration: number = 0;
  private mainWindow: window.Window | null = null;
  private readonly avoidAreaChanged = (_area: window.AvoidAreaOptions): void => this.updateSafeArea();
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
  @State mapSecondaryFrame: image.PixelMap | undefined = undefined;
  @State mapSecondaryFps: number = 0;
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
  @State pressedAction: string = '';
  @State viewportWidth: number = 0;
  @State viewportHeight: number = 0;
  @State landscapeContentWidth: number = 0;
  @State landscapeContentHeight: number = 0;
  @State isLandscape: boolean = false;
  @State driveOpen: boolean = false;
  @State voicePanelOpen: boolean = false;
  @State galleryOpen: boolean = false;
  @State safeTop: number = 0;
  @State safeBottom: number = 0;
  @State safeLeft: number = 0;
  @State safeRight: number = 0;
  @State lastDetectionText: string = '';
  @State patrolPeople: PhonePersonBox[] = [];
  @State patrolPositionedPeople: PhonePersonBox[] = [];
  @State patrolDetectionStatus: string = '';
  @State patrolRouteConfigured: boolean | undefined = undefined;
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
  @State localizationResetAvailable: boolean = false;
  @State localizationResetBusy: boolean = false;
  @State localizationResetMessage: string = '';
  @State localizationPicking: boolean = false;
  @State localizationHint: MapPoint | null = null;
  @State vehicleControlBusy: boolean = false;
  @State mapGoal: MapPoint | null = null;
  @State mapPath: MapPoint[] = [];
  @State mapLocalPath: MapPoint[] = [];
  @State mapSafetyWarning: string = '';
  @State motionFault: boolean = false;
  @State mapObstacles: MapObstacle[] = [];
  @State mapSpeed: number = 80;
  @State pendingNavStop: boolean = false;
  private pendingStopId: string = '';
  private pendingStopEndpoint: string = '';
  private controlEpoch: number = 0;
  private navSequence: number = 0;
  private navRevision: number = -1;
  private mapPageActive: boolean = true;
  private mapSecondarySource: string = '';
  private mapSecondaryGeneration: number = 0;
  private mapSecondaryRetryAt: number = 0;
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
  private lastAutonomyToastKey: string = '';
  private lastDetectionId: string = '';
  private patrolDetectionRequest: string = '';
  private patrolDetectionExpires: number = 0;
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
    this.stopMapSecondary();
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
          this.syncMapSecondary();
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

  private stopMapSecondary(): void {
    if (this.mapSecondarySource.length === 0) { return; }
    ++this.mapSecondaryGeneration;
    this.mapSecondaryStream.stop();
    this.mapSecondarySource = '';
    this.mapSecondaryFrame = undefined;
    this.mapSecondaryFps = 0;
  }

  private syncMapSecondary(): void {
    const needSecondary: boolean = this.showConnection || (!this.driveOpen && !this.galleryOpen);
    if (!needSecondary || !this.connected || !this.previewReady || !this.dualCamera) {
      this.stopMapSecondary();
      this.mapSecondaryRetryAt = 0;
      return;
    }
    const source = this.cameraSource === 'astra' ? 'orange_pi' : 'astra';
    const ready = source === 'astra' ? this.astraReady : this.orangePiReady;
    if (!ready) {
      const wasActive = this.mapSecondarySource === source;
      this.stopMapSecondary();
      this.mapSecondaryRetryAt = 0;
      if (wasActive && this.autonomyKind === 'navigation' && this.autonomyId) {
        this.showConnectionToast('地图副摄像头离线，导航继续执行');
      }
      return;
    }
    if (this.mapSecondarySource === source || Date.now() < this.mapSecondaryRetryAt) { return; }
    this.stopMapSecondary();
    this.mapSecondarySource = source;
    const generation = this.mapSecondaryGeneration;
    const connection = this.connectionGeneration;
    // Keep the driving preview at 30 fps and the secondary at 15 fps.
    // Both streams use a bounded, progress-aware segment handoff.
    this.mapSecondaryStream.start(this.api.streamUrl(15, 6, source),
      (frame: image.PixelMap) => {
        if (generation === this.mapSecondaryGeneration && connection === this.connectionGeneration) {
          this.mapSecondaryFrame = frame;
        }
      },
      (fps: number) => {
        if (generation === this.mapSecondaryGeneration && connection === this.connectionGeneration) {
          this.mapSecondaryFps = fps;
        }
      },
      (_reason: string) => {
        if (generation !== this.mapSecondaryGeneration || connection !== this.connectionGeneration) { return; }
        this.stopMapSecondary();
        this.mapSecondaryRetryAt = Date.now() + 1000;
        if (this.autonomyKind === 'navigation' && this.autonomyId) {
          this.showConnectionToast('地图副摄像头串流中断，导航继续执行');
        }
      }, true);
  }

  private openDrive(): void {
    if (this.driveOpen || this.galleryOpen) { return; }
    Haptics.hard();
    ++this.modeGeneration;
    this.voicePanelOpen = false;
    this.exitVoiceMode(false, false, false);
    this.stopAutonomy();
    this.stopMapSecondary();
    this.mapSecondaryRetryAt = 0;
    ++this.mapRequestGeneration;
    this.stopDriveControl();
    this.driveOpen = true;
    this.mapPageActive = false;
    this.pageStack.pushPathByName('Drive', null);
  }

  private stopDriveControl(): void {
    ++this.controlGeneration;
    this.pressedKey = '';
    this.stopCurrent();
  }

  private onDriveShown(): void {
    this.driveOpen = true;
    this.mapPageActive = false;
    this.syncMapSecondary();
  }

  private closeDrive(): void {
    this.stopDriveControl();
    if (!this.pageStack.getAllPathName().includes('Drive')) {
      this.driveOpen = false;
      this.mapPageActive = !this.galleryOpen;
      this.syncMapSecondary();
    }
  }

  private backFromDrive(): void {
    this.stopDriveControl();
    this.pageStack.pop();
  }

  private closeGallery(): void {
    if (!this.pageStack.getAllPathName().includes('Gallery')) {
      this.galleryOpen = false;
      this.mapPageActive = !this.driveOpen;
      this.syncMapSecondary();
    }
  }

  private patrolMapBlocked(): void {
    this.showConnectionToast('巡检中，请先停止巡检再选择目的地');
  }

  private async requestMapTarget(goal: MapPoint): Promise<void> {
    if (!this.mapPageActive || this.autonomyBusy || this.pendingNavStop) { return; }
    if (this.patrolMode) {
      this.patrolMapBlocked();
      return;
    }
    if (!RoomMap.isActivityPoint(goal)) { this.invalidMapTarget(); return; }
    this.voiceMapGoal = false;
    this.mapGoal = goal;
    if (!this.connected || !this.previewReady || !this.hasFreshMapPose()) {
      this.autonomyMessage = !this.connected ? '小车未连接' :
        (!this.previewReady ? '等待实时视频' : '等待定位');
      return;
    }
    const request = ++this.mapRequestGeneration;
    if (this.voiceQueueRunning) {
      this.cancelVoiceCommand();
      ++this.controlGeneration;
      this.pressedKey = '';
      this.resetVoiceSpeed();
      if (!await this.stopCurrent()) { return; }
    }
    if (this.autonomyId && !await this.stopAutonomy()) { return; }
    if (!this.mapPageActive || request !== this.mapRequestGeneration) { return; }
    await this.startAutonomy('navigation', goal);
  }

  private invalidMapTarget(): void {
    this.showConnectionToast('请点击绿色理论可活动区域');
    if (!this.autonomyId) { this.autonomyMessage = '请选择绿色理论可活动区域'; }
  }

  private changeMapSpeed(value: number): void {
    if (this.pendingNavStop || (!this.connected && this.navigationRunning)) {
      this.showConnectionToast('等待连接恢复后调整速度');
      return;
    }
    this.mapSpeed = Math.max(0, Math.min(100, Math.round(value)));
  }

  private stopMap(): void {
    ++this.mapRequestGeneration;
    this.emergencyStop();
    // A stop is confirmed only by the vehicle response.
  }

  private async toggleVoiceOverlay(): Promise<void> {
    if (this.driveOpen) { return; }
    if (this.voicePanelOpen || this.voiceMode) {
      this.closeVoiceOverlay();
      return;
    }
    this.voicePanelOpen = true;
    if (this.connected && this.previewReady) {
      await this.toggleVoiceMode();
    } else if (!this.voiceQueueRunning) {
      this.voiceCommandText = !this.connected ? '小车未连接，连接后点击开启麦克风' : '等待实时视频画面就绪';
    }
  }

  private closeVoiceOverlay(): void {
    this.voicePanelOpen = false;
    this.exitVoiceMode(true, false, true);
  }

  private async startVoiceListening(): Promise<void> {
    if (!this.connected || !this.previewReady) { this.showUnavailable(); return; }
    if (this.voiceMode) { return; }
    await this.toggleVoiceMode();
  }

  private async toggleVoiceListening(): Promise<void> {
    if (this.voiceMode || this.voiceListening) {
      this.exitVoiceMode(true, false, true);
      if (!this.voiceQueueRunning) { this.voiceCommandText = '麦克风已暂停，点击开启麦克风继续'; }
      return;
    }
    if (!this.connected || !this.previewReady) {
      this.showUnavailable();
      return;
    }
    await this.toggleVoiceMode();
  }

  private async togglePatrol(): Promise<void> {
    Haptics.hard();
    if (this.patrolMode || this.autonomyKind === 'patrol') {
      await this.stopAutonomy();
      return;
    }
    if (this.voiceQueueRunning || this.voiceNavOperationId) {
      this.showConnectionToast('请先停止当前语音任务');
      return;
    }
    if (!this.connected) {
      this.showUnavailable();
      return;
    }
    if (!this.hasPatrolPreview()) {
      this.showConnectionToast('等待 Astra+ 实时画面');
      return;
    }
    if (this.patrolRouteConfigured === false) {
      this.showConnectionToast('车端尚未配置巡检路线');
      return;
    }
    if (!this.hasFreshMapPose()) { this.showConnectionToast('等待小车定位'); return; }
    this.lastDetectionId = '';
    this.lastDetectionText = '';
    this.mapGoal = null;
    await this.startAutonomy('patrol');
  }

  private canStartPatrol(): boolean {
    return this.connected && this.modelReady && this.hasPatrolPreview() && this.mapPose !== null &&
      this.patrolRouteConfigured !== false && !this.navigationRunning && !this.localizationResetBusy &&
      !this.pendingNavStop && !this.motionFault;
  }

  private hasPatrolPreview(): boolean {
    return this.astraReady && this.previewReady && (this.cameraSource === 'astra' || this.mapSecondaryFrame !== undefined);
  }

  private patrolStatusText(): string {
    if (this.pendingNavStop || this.autonomyBusy || this.patrolMode) { return this.autonomyMessage; }
    if (!this.connected) { return '小车未连接'; }
    if (this.patrolRouteConfigured === false) { return '车端尚未配置巡检路线'; }
    if (!this.hasPatrolPreview()) { return '等待 Astra+ 实时画面'; }
    if (!this.modelReady) { return '巡检模型未就绪'; }
    if (this.mapPose === null) { return '等待小车定位'; }
    if (this.navigationRunning) { return '小车正在导航'; }
    return this.autonomyMessage || '等待开始巡检';
  }

  private clearPatrolDetection(status: string = ''): void {
    this.patrolDetectionExpires = 0;
    if (this.patrolPeople.length > 0) { this.patrolPeople = []; }
    if (this.patrolPositionedPeople.length > 0) { this.patrolPositionedPeople = []; }
    this.patrolDetectionStatus = status;
  }

  private async pollPatrolDetection(): Promise<void> {
    if (!this.connected || !this.astraReady || this.galleryOpen) {
      this.clearPatrolDetection();
      return;
    }
    const started = Date.now();
    if (this.patrolDetectionExpires > 0 && started >= this.patrolDetectionExpires) {
      this.clearPatrolDetection('等待最新人员检测');
    }
    const key = `${this.connectionGeneration}:${this.modeGeneration}`;
    if (this.patrolDetectionRequest === key) { return; }
    this.patrolDetectionRequest = key;
    try {
      const data = await this.api.patrolDetection();
      if (!this.connected || !this.astraReady || this.galleryOpen ||
        key !== `${this.connectionGeneration}:${this.modeGeneration}`) { return; }
      if (!data.available) { this.clearPatrolDetection('车端未提供实时人员检测'); return; }
      if (!data.ready || data.age_ms === null || !Number.isFinite(data.age_ms) || data.age_ms < 0 ||
        Date.now() >= started + 2000 - data.age_ms || !Array.isArray(data.boxes)) {
        this.clearPatrolDetection('等待最新人员检测');
        return;
      }
      this.patrolDetectionExpires = started + 2000 - data.age_ms;
      const mapMatches = data.mapId === RoomMap.id;
      this.patrolPeople = this.validPatrolBoxes(data.boxes, mapMatches);
      const positionAge = data.position_age_ms;
      const mapBoxes = Array.isArray(data.positioned_boxes) && typeof positionAge === 'number' &&
        Number.isFinite(positionAge) && positionAge >= 0 && Date.now() < started + 1400 - positionAge ?
        this.validPatrolBoxes(data.positioned_boxes, mapMatches) : this.patrolPeople;
      this.patrolPositionedPeople = mapBoxes.filter((person: PhonePersonBox) => person.position !== undefined);
      const count = this.patrolPeople.length;
      const located = this.patrolPositionedPeople.length;
      this.patrolDetectionStatus = count === 0 ? (located > 0 ? `地图最近定位 ${located} 人` : '未检测到人员') :
        `检测到 ${count} 人 · ${located > 0 ? `地图定位 ${located} 人` : '人员位置待测距'}`;
    } catch (error) {
      if (this.connected && !this.galleryOpen && key === `${this.connectionGeneration}:${this.modeGeneration}`) {
        this.clearPatrolDetection('实时检测暂不可用');
      }
    } finally {
      if (this.patrolDetectionRequest === key) { this.patrolDetectionRequest = ''; }
    }
  }

  private validPatrolBoxes(boxes: PhonePersonBox[], mapMatches: boolean): PhonePersonBox[] {
    const people: PhonePersonBox[] = [];
    boxes.forEach((person: PhonePersonBox) => {
      if (!person || person.label !== 'person' || !Number.isFinite(person.confidence) ||
        person.confidence < 0 || person.confidence > 1 || !Array.isArray(person.box) || person.box.length !== 4 ||
        !person.box.every((v: number) => Number.isFinite(v) && v >= 0 && v <= 1) ||
        person.box[0] >= person.box[2] || person.box[1] >= person.box[3]) { return; }
      const point = person.position;
      if (mapMatches && point && Number.isFinite(point.x) && Number.isFinite(point.y)) {
        const uv = RoomMap.toImage(point);
        if (uv.x >= 0 && uv.x <= 1 && uv.y >= 0 && uv.y <= 1) {
          people.push(person);
          return;
        }
      }
      people.push({ label: person.label, confidence: person.confidence, box: person.box });
    });
    return people;
  }

  private hasFreshMapPose(): boolean {
    return this.mapPose !== null && Date.now() - this.mapPoseReceivedAt + this.mapPose.age_ms <= 1500;
  }

  private async startAutonomy(kind: string, goal?: MapPoint, voiceNavigation: boolean = false): Promise<void> {
    if (this.localizationResetBusy || this.autonomyId || this.autonomyBusy || this.autonomyStopping !== null || this.pendingNavStop || this.motionFault) { return; }
    if (!this.connected || !this.previewReady) { this.showUnavailable(); return; }
    if (kind === 'patrol' && !this.modelReady) { this.showConnectionToast('巡检模型离线'); return; }
    if (kind === 'navigation' && (!this.hasFreshMapPose() || goal === undefined)) { return; }
    this.navSequence = 0;
    this.navRevision = -1;
    this.lastAutonomyToastKey = '';
    if (!voiceNavigation) { this.exitVoiceMode(false); }
    const id = this.nextId();
    if (voiceNavigation) { this.voiceNavOperationId = id; }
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
        kind === 'navigation' ? this.mapSpeed : undefined, this.controlEpoch, voiceNavigation ? true : undefined);
      if (this.autonomyId !== id || connection !== this.connectionGeneration) { return; }
      if (voiceNavigation && result.voiceNavigation !== true) { throw new Error('车端语音导航版本不匹配'); }
      if (voiceNavigation && result.operationId === id && result.kind === kind && result.state === 'arrived') {
        this.autonomyId = '';
        this.autonomyKind = '';
        this.autonomyBusy = false;
        this.navigationRunning = false;
        this.finishVoiceNavigation(id, result);
        return;
      }
      const acceptedState = kind === 'navigation' ?
        (result.state === 'armed' || result.state === 'running') :
        (result.state === 'armed');
      if (result.operationId !== id || result.kind !== kind || !acceptedState) {
        throw new Error(PhoneApi.autonomyMessage(result.code, result.message, '车端未接受自动任务'));
      }
      this.autonomyBusy = false;
      this.patrolMode = kind === 'patrol';
      this.navigationRunning = kind === 'navigation';
      this.applyNavigationSnapshot(result);
      this.autonomyMessage = kind === 'patrol' ? '巡检模式已启动' :
        PhoneApi.autonomyMessage(result.code, result.message, '正在前往目的地');
      this.message = this.autonomyMessage;
      this.showConnectionToast(this.message);
      if (this.autonomyTimer >= 0) { clearInterval(this.autonomyTimer); }
      const interval = kind === 'navigation' ? 600 : 400;
      this.autonomyTimer = setInterval(() => this.renewAutonomy(id, boot), interval);
      this.renewAutonomy(id, boot);
    } catch (error) {
      if (this.autonomyId !== id) { return; }
      if (kind === 'navigation' && !voiceNavigation) {
        try {
          const status = await this.api.status();
          if (this.autonomyId !== id || this.pendingNavStop) { return; }
          if (status.bootId === boot && status.autonomy?.operationId === id && status.autonomy?.state === 'running') {
            this.autonomyBusy = false;
            this.applyStatus(status);
            return;
          }
        } catch (statusError) {
          if (this.autonomyId !== id || this.pendingNavStop) { return; }
          this.autonomyBusy = false;
          this.navigationRunning = true;
          this.connectionLost('导航启动结果待确认');
          return;
        }
      }
      await this.stopAutonomy(voiceNavigation);
      this.autonomyMessage = '启动失败：' + PhoneApi.autonomyMessage(undefined, (error as Error).message, '导航或巡检请求失败');
      this.showConnectionToast(this.autonomyMessage);
    }
  }

  private async renewAutonomy(id: string, boot: string): Promise<void> {
    if (this.autonomyId !== id || this.autonomyRenewing === id || !this.connected) { return; }
    const isNav = this.autonomyKind === 'navigation';
    this.autonomyRenewing = id;
    try {
      const result = await this.api.renewAutonomy(boot, id, isNav ? this.mapSpeed : undefined,
        this.controlEpoch, isNav ? ++this.navSequence : undefined);
      if (this.autonomyId !== id) { return; }
      if (result.operationId !== id || result.kind !== this.autonomyKind ||
        !['running', 'arrived', 'failed', 'stopped'].includes(result.state)) {
        throw new Error('自动任务状态无效');
      }
      if (!this.applyNavigationSnapshot(result)) { return; }
      if (result.state !== 'running') {
        if (this.autonomyTimer >= 0) { clearInterval(this.autonomyTimer); this.autonomyTimer = -1; }
        this.autonomyId = '';
        this.autonomyKind = '';
        this.navigationRunning = false;
        this.patrolMode = false;
        this.mapPath = [];
        this.mapLocalPath = [];
        if (!isNav) { this.mapGoal = null; }
        this.autonomyMessage = PhoneApi.autonomyMessage(result.code, result.message,
          result.state === 'arrived' ? '已到达目的地' :
            (result.state === 'stopped' ? '已停止' : (isNav ? '导航失败' : '巡检失败')));
        this.notifyAutonomyStatus(id, result.state, result.code, this.autonomyMessage);
        this.finishVoiceNavigation(id, result);
      } else {
        this.autonomyMessage = PhoneApi.autonomyMessage(result.code, result.message,
          this.patrolMode ? '巡检中' : (this.mapSpeed === 0 ? '速度为 0 · 已暂停移动' : '正在前往目的地'));
        this.notifyAutonomyStatus(id, result.state, result.code, this.autonomyMessage);
        this.updateVoiceNavigationProgress();
      }
    } catch (error) {
      if (this.autonomyId !== id) { return; }
      if (id === this.voiceNavOperationId) {
        this.cancelVoiceCommand();
        await this.stopAutonomy(true);
        this.voiceCommandText = '语音导航连接中断，已停止续期';
      } else if (isNav) {
        // Persistent navigation continues on the car across WLAN hiccups.
        this.autonomyMessage = '网络波动中 · 小车继续前往目标点';
      } else {
        await this.stopAutonomy();
        this.autonomyMessage = '自动任务连接失败，已停止续期';
        this.showConnectionToast(this.autonomyMessage);
      }
    } finally {
      if (this.autonomyRenewing === id) { this.autonomyRenewing = ''; }
    }
  }

  private sameMapPoints(before: MapPoint[], after: MapPoint[]): boolean {
    return before.length === after.length && before.every((point: MapPoint, index: number) =>
      point.x === after[index].x && point.y === after[index].y);
  }

  private sameMapObstacles(before: MapObstacle[], after: MapObstacle[]): boolean {
    return before.length === after.length && before.every((box: MapObstacle, index: number) =>
      box.minX === after[index].minX && box.minY === after[index].minY &&
      box.maxX === after[index].maxX && box.maxY === after[index].maxY);
  }

  private applyNavigationSnapshot(auto: PhoneAutonomy): boolean {
    if (typeof auto.stateRevision === 'number') {
      if (auto.stateRevision < this.navRevision) { return false; }
      this.navRevision = auto.stateRevision;
    }
    // The first global-path point is the live pose, even if pathRevision
    // did not change. Compare coordinates so that updates are never lost.
    if (Array.isArray(auto.path) && !this.sameMapPoints(this.mapPath, auto.path)) { this.mapPath = auto.path; }
    const localPath = Array.isArray(auto.localPath) ? auto.localPath : [];
    if (!this.sameMapPoints(this.mapLocalPath, localPath)) { this.mapLocalPath = localPath; }
    const goal = auto.goal;
    if (goal !== undefined && (goal === null || this.mapGoal === null ||
      this.mapGoal.x !== goal.x || this.mapGoal.y !== goal.y)) {
      this.mapGoal = goal;
    }
    return true;
  }

  private rememberPendingStop(): void {
    if (this.connectionPreferences === null) { return; }
    try {
      this.connectionPreferences.putSync('pending_stop_endpoint', this.pendingNavStop ? this.pendingStopEndpoint : '');
      this.connectionPreferences.putSync('pending_stop_id', this.pendingNavStop ? this.pendingStopId : '');
      this.connectionPreferences.flush().catch(() => {});
    } catch (error) { /* In-memory intent is retained. */ }
  }

  private markPendingStop(): void {
    if (!this.pendingNavStop || !this.pendingStopId) {
      this.pendingStopId = this.nextId();
      this.pendingStopEndpoint = PhoneApi.normalizeEndpoint(this.endpoint);
    }
    this.pendingNavStop = true;
    this.rememberPendingStop();
  }

  private async stopAutonomy(force: boolean = false): Promise<boolean> {
    if (this.autonomyTimer >= 0) { clearInterval(this.autonomyTimer); this.autonomyTimer = -1; }
    const id = this.autonomyId;
    this.voiceNavOperationId = '';
    const boot = this.bootId;
    const wasPreview = this.patrolMode && !id;
    const wasNav = this.autonomyKind === 'navigation' || this.navigationRunning;
    if (this.autonomyKind === 'patrol') { this.mapGoal = null; }
    this.autonomyId = '';
    this.autonomyKind = '';
    this.patrolMode = false;
    this.navigationRunning = false;
    this.lastAutonomyToastKey = '';
    this.mapPath = [];
    this.mapLocalPath = [];
    if (force) { this.markPendingStop(); }
    if (this.autonomyStopping !== null) {
      const previous = await this.autonomyStopping;
      if (!force || !this.pendingNavStop) { return previous; }
      return await this.stopAutonomy(true);
    }
    if (!id && !force) {
      this.autonomyBusy = false;
      if (wasPreview) { this.message = '已退出巡检预览'; }
      return true;
    }
    if (!this.connected && force) {
      this.autonomyBusy = false;
      this.autonomyMessage = '停车待确认 · 等待重连发送指令';
      this.message = this.autonomyMessage;
      if (wasNav && !this.connectionWanted && !this.disposed) { this.connect(); }
      return false;
    }
    this.autonomyBusy = true;
    if (force && this.pendingStopEndpoint !== PhoneApi.normalizeEndpoint(this.endpoint)) {
      this.autonomyBusy = false;
      return false;
    }
    const stopping = this.api.stopAutonomy(boot, id, force, force ? this.pendingStopId : undefined).then((result) => {
      if (result !== undefined && typeof result.controlEpoch === 'number') { this.controlEpoch = Math.max(this.controlEpoch, result.controlEpoch); }
      return true;
    }).catch(() => false);
    this.autonomyStopping = stopping;
    const stopped = await stopping;
    this.autonomyStopping = null;
    this.autonomyBusy = false;
    if (stopped) {
      if (force || !this.pendingNavStop) {
        this.pendingNavStop = false;
        this.pendingStopId = '';
        this.pendingStopEndpoint = '';
        this.rememberPendingStop();
        this.autonomyMessage = '已停止';
      }
    } else if (force || wasNav) {
      this.markPendingStop();
      this.autonomyMessage = '停止响应失败，重连后将自动补发停车';
    } else {
      this.autonomyMessage = '停止响应失败，等待车端超时停车';
    }
    this.message = this.autonomyMessage;
    if (!stopped && !force && !wasNav && this.connected) { this.connectionLost(this.autonomyMessage); }
    return stopped;
  }

  private updateViewport(width: number, height: number): void {
    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) { return; }
    const landscape: boolean = width > height;
    if (landscape !== this.isLandscape) {
      if (this.voiceNavOperationId) {
        this.cancelVoiceParsing();
        if (this.voiceMode) { this.voiceRecognition.discardPending(); }
      } else if (this.voiceMode && (this.voiceQueueRunning || this.pressedKey.length > 0 ||
        this.voiceParsing || this.voiceNeedsConfirmation || this.voiceClarification.length > 0)) {
        this.cancelVoiceCommand();
        ++this.controlGeneration;
        this.pressedKey = '';
        this.resetVoiceSpeed();
        this.stopCurrent();
        this.voiceRecognition.discardPending();
        this.voiceCommandText = '画面方向已切换，已发送停车指令';
      } else if (this.pressedKey.length > 0 && !this.voiceQueueRunning) {
        this.endAction(this.pressedKey);
      }
    }
    this.viewportWidth = width;
    this.viewportHeight = height;
    this.isLandscape = landscape;
    this.updateSafeArea();
    this.syncMapSecondary();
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

  private updateSafeArea(): void {
    if (this.mainWindow === null) { return; }
    try {
      const areas: window.AvoidArea[] = [
        this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM),
        this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT),
        this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR)
      ];
      let top: number = 0;
      let bottom: number = 0;
      let left: number = 0;
      let right: number = 0;
      for (const area of areas) {
        top = Math.max(top, area.topRect.height);
        bottom = Math.max(bottom, area.bottomRect.height);
        left = Math.max(left, area.leftRect.width);
        right = Math.max(right, area.rightRect.width);
      }
      this.safeTop = this.getUIContext().px2vp(top);
      this.safeBottom = this.getUIContext().px2vp(bottom);
      this.safeLeft = this.getUIContext().px2vp(left);
      this.safeRight = this.getUIContext().px2vp(right);
    } catch (error) { /* Rotation or window teardown can temporarily invalidate avoid areas. */ }
  }

  aboutToAppear(): void {
    this.disposed = false;
    this.captureStore = new CaptureStore(this.getUIContext().getHostContext() as common.UIAbilityContext);
    this.refreshCaptures();
    this.startHomeEntrance();
    this.restoreLastConnection();
    try {
      window.getLastWindow(this.getUIContext().getHostContext() as common.UIAbilityContext)
        .then((main: window.Window) => {
          if (this.disposed) { return; }
          this.mainWindow = main;
          main.on('avoidAreaChange', this.avoidAreaChanged);
          this.updateSafeArea();
        }).catch(() => {});
    } catch (error) { /* Ignore when window API is unavailable. */ }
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
      const stopEndpoint = this.connectionPreferences.getSync('pending_stop_endpoint', '');
      const stopId = this.connectionPreferences.getSync('pending_stop_id', '');
      if (typeof stopEndpoint === 'string' && stopEndpoint === endpoint && typeof stopId === 'string' && stopId.length > 0) {
        this.pendingNavStop = true;
        this.pendingStopId = stopId;
        this.pendingStopEndpoint = stopEndpoint;
      }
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

  private showConnectionToast(message: string, duration: number = 2000): void {
    if (this.disposed) { return; }
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: duration });
    } catch (error) {
      // A disappearing window must not affect connection cleanup.
    }
  }

  private notifyAutonomyStatus(operationId: string, state: string, code: string | undefined, message: string): void {
    if (state !== 'running') {
      const key = `${operationId}:${state}:${code ?? ''}:${message}`;
      if (this.lastAutonomyToastKey === key) { return; }
      this.lastAutonomyToastKey = key;
      this.showConnectionToast(message, state === 'failed' ? 3500 : 2000);
      return;
    }
    if (message === '正在前往目的地') {
      this.lastAutonomyToastKey = '';
      return;
    }
    if (message.includes('局部受阻') || message.includes('持续受阻') || message.includes('徘徊')) {
      const key = `${operationId}:warn:${message}`;
      if (this.lastAutonomyToastKey === key) { return; }
      this.lastAutonomyToastKey = key;
      this.showConnectionToast(message, 2500);
    }
  }

  aboutToDisappear(): void {
    this.clearEntranceTimers(this.homeTimers);
    this.clearEntranceTimers(this.connectionTimers);
    if (this.mainWindow !== null) {
      try { this.mainWindow.off('avoidAreaChange', this.avoidAreaChanged); } catch (error) { /* Window closed. */ }
      this.mainWindow = null;
    }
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
    if (this.galleryOpen) { return; }
    this.voicePanelOpen = false;
    this.exitVoiceMode(false, false, false);
    this.stopAutonomy();
    // The control surface is hidden by a destination, so release any held command first.
    this.stopDriveControl();
    this.galleryOpen = true;
    this.mapPageActive = false;
    this.stopMapSecondary();
    this.refreshCaptures();
    this.pageStack.pushPathByName('Gallery', null);
  }

  onPageShow(): void {
    if (!this.connected && !this.connecting && !this.disposed && (this.navigationRunning || this.pendingNavStop)) {
      this.connect();
    }
  }

  onPageHide(): void {
    const keepNav = !this.voiceNavOperationId && (this.autonomyKind === 'navigation' || this.navigationRunning);
    this.disconnect(!keepNav);
  }

  onBackPress(): boolean {
    if (this.showConnection || this.galleryOpen || this.driveOpen || this.pageStack.size() > 0) { return false; }
    if (this.voicePanelOpen || this.voiceMode) {
      this.closeVoiceOverlay();
      return true;
    }
    return false;
  }

  private openConnectionSheet(): void {
    this.exitVoiceMode(false, false);
    this.showConnection = true;
    this.syncMapSecondary();
  }

  private canResetLocalization(): boolean {
    return this.connected && this.localizationResetAvailable && this.lidarReady &&
      !this.localizationResetBusy && !this.vehicleControlBusy && !this.autonomyBusy &&
      !this.pendingNavStop && this.activeKey.length === 0 && this.pressedKey.length === 0;
  }

  private localizationStatus(): string {
    if (!this.connected) { return '连接小车后查看实时位置'; }
    if (!this.localizationResetAvailable) { return '车端重新定位功能不可用'; }
    if (this.vehicleControlBusy || this.autonomyBusy || this.pendingNavStop) { return '请停车后重新定位'; }
    if (!this.lidarReady) { return '等待雷达就绪'; }
    if (this.localizationPicking) {
      return this.localizationHint === null ? '请在地图上选择距小车约 1 米内的位置' :
        '已选大致位置，请确认。车端将匹配实际位置与朝向';
    }
    if (this.localizationResetMessage.length > 0) { return this.localizationResetMessage; }
    return this.mapPose === null ? '等待定位，请保持小车静止' :
      `已定位 · X ${this.mapPose.x.toFixed(2)} m / Y ${this.mapPose.y.toFixed(2)} m`;
  }

  private selectLocalizationHint(): void {
    if (!this.canResetLocalization()) { return; }
    if (this.localizationPicking) {
      if (this.localizationHint !== null) { this.resetLocalization(this.localizationHint); }
    } else {
      Haptics.hard();
      this.localizationResetMessage = '';
      this.localizationHint = null;
      this.localizationPicking = true;
    }
  }

  private async resetLocalization(positionHint?: MapPoint): Promise<void> {
    if (!this.canResetLocalization()) { return; }
    Haptics.hard();
    const connection = this.connectionGeneration;
    this.localizationPicking = false;
    this.localizationHint = null;
    this.localizationResetBusy = true;
    this.localizationResetMessage = '正在重新定位，请保持小车静止';
    this.mapPose = null;
    this.mapObstacles = [];
    ++this.controlGeneration;
    this.speedPending = false;
    this.speedDesired = this.speed;
    this.sliderSpeed = this.speed;
    if (this.speedTimer >= 0) { clearTimeout(this.speedTimer); this.speedTimer = -1; }
    await this.stopCurrent();
    if (!this.connected || connection !== this.connectionGeneration) { return; }
    const boot = this.bootId;
    const epoch = this.controlEpoch;
    try {
      const result = await this.api.resetLocalization(boot, epoch, positionHint);
      if (!this.connected || connection !== this.connectionGeneration) { return; }
      if (!result.reset || !Number.isFinite(result.controlEpoch)) { throw new Error('车端未确认重新定位'); }
      this.controlEpoch = Math.max(this.controlEpoch, result.controlEpoch);
      this.mapGoal = null;
      this.mapPath = [];
      this.mapLocalPath = [];
    } catch (error) {
      if (connection === this.connectionGeneration) {
        const detail = (error as Error).message;
        this.localizationResetMessage = detail && detail.length > 0 ? detail : '重新定位请求未确认，请重试';
      }
    } finally {
      if (connection === this.connectionGeneration) {
        this.localizationResetBusy = false;
        this.pollStatus();
      }
    }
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

  private exitVoiceMode(feedback: boolean = true, closePanel: boolean = false,
    preserveAcceptedPlan: boolean = false): void {
    const keepPlan = preserveAcceptedPlan && (this.voiceQueueRunning || this.voiceNavOperationId.length > 0);
    const wasListening = this.voiceMode;
    if (wasListening || (!keepPlan && (this.voiceQueueRunning || this.voiceNavOperationId))) {
      ++this.voiceGeneration;
      if (keepPlan) {
        // ASR is independent of an accepted task. Discard only unconfirmed speech.
        this.cancelVoiceParsing();
      } else {
        this.cancelVoiceCommand();
        if (this.voiceNavOperationId) { this.stopAutonomy(true); }
        ++this.controlGeneration;
        this.pressedKey = '';
        this.resetVoiceSpeed();
        this.stopCurrent();
      }
      this.voiceMode = false;
      this.voiceListening = false;
      if (wasListening) { this.voiceRecognition.stop(); }
    }
    if (closePanel) {
      this.voicePanelOpen = false;
    }
    if (wasListening && feedback) { Haptics.hard(); }
    if (!this.disposed && wasListening) {
      this.message = keepPlan ? '麦克风已关闭，已提交的语音任务继续执行' : '已退出语音模式，已发送停车指令';
    }
  }

  private async toggleVoiceMode(): Promise<void> {
    if (this.voiceMode) { this.exitVoiceMode(true, false, true); return; }
    Haptics.hard();
    if (!this.connected || !this.previewReady) { this.showUnavailable(); return; }
    const current = ++this.voiceGeneration;
    const keepPlan = this.voiceQueueRunning || this.voiceNavOperationId.length > 0;
    this.voiceMode = true;
    this.voiceListening = false;
    this.voiceTranscript = '';
    if (keepPlan) {
      this.cancelVoiceParsing();
    } else {
      this.cancelVoiceCommand();
      this.voicePlanText = '';
      this.voiceCommandText = '正在启动离线语音识别…';
      ++this.controlGeneration;
      this.pressedKey = '';
      this.resetVoiceSpeed();
      await this.stopCurrent();
    }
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
    if (/^(?:取消|不执行|取消执行|取消计划|取消任务|取消导航|算了|不用了|别执行了)$/.test(confirmation) ||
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
    const autoStopping: Promise<boolean> = this.voiceNavOperationId ? this.stopAutonomy(true) : Promise.resolve(true);
    const stopping: Promise<boolean> = this.stopCurrent();
    if (!this.connected || !this.previewReady) { this.voiceCommandText = '未执行：小车或画面未就绪'; return; }
    if (text.trim().length === 0 || text.length > 240) { this.voiceCommandText = '请分组说出简短指令'; return; }
    const mode: number = this.voiceGeneration;
    const current: number = this.voiceParseGeneration;
    const requestId: string = `voice-${mode}-${current}`;
    this.voiceParsing = true;
    this.voiceCommandText = '正在理解，已暂停当前计划…';
    const stopped: boolean = await stopping;
    const autoStopped: boolean = await autoStopping;
    if (!this.voiceParseValid(mode, current)) { return; }
    if (!stopped || !autoStopped) { this.voiceParsing = false; this.voiceCommandText = '停车未确认，未提交语义解析'; return; }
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
    if (plan.commands.length === 1 && command.kind === 'exit') { this.exitVoiceMode(true, true, true); return; }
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
    if (plan.commands.length === 1 && this.voiceNavOperationId &&
      (command.kind === 'speed' || command.kind === 'speedStep')) {
      this.changeMapSpeed(command.kind === 'speed' ? command.value : this.mapSpeed + command.value);
      this.voiceCommandText = `导航速度 ${this.mapSpeed}`;
      return;
    }
    if (plan.commands.length === 1 && (this.voiceMotionTimer >= 0 || this.voiceNavOperationId.length > 0) &&
      (command.kind === 'capture' || command.kind === 'speed' || command.kind === 'speedStep')) {
      await this.performVoiceOperation(command, mode, this.voiceCommandGeneration, '');
      return;
    }
    this.cancelVoiceCommand();
    const current = this.voiceCommandGeneration;
    if (this.voiceNavOperationId && !await this.stopAutonomy(true)) {
      this.voiceCommandText = '停车未确认，未执行新指令';
      return;
    }
    if (!this.voicePlanValid(mode, current)) { return; }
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
    return this.connected && this.previewReady && !this.disposed && current === this.voiceCommandGeneration &&
      (this.voiceQueueRunning || (this.voiceMode && this.voiceListening && mode === this.voiceGeneration));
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
    if (command.kind === 'navigate') {
      await this.runVoiceNavigation(command, mode, current, index);
      return;
    }
    if (command.kind === 'move') {
      this.voiceCommandText = `${progress}执行中：${command.label}`;
      await this.beginAction(command.key, true, true);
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

  private async runVoiceNavigation(command: VoiceCommand, mode: number, current: number, index: number): Promise<void> {
    const place = VoicePlaces.find(command.key);
    if (place === undefined || VoicePlaces.mapId !== RoomMap.id || !RoomMap.isActivityPoint(VoicePlaces.point(place))) {
      this.failVoicePlan('导航地点与当前地图不匹配', mode, current);
      return;
    }
    if (!this.voiceNavigationLease || !this.hasFreshMapPose()) {
      this.failVoicePlan(this.voiceNavigationLease ? '等待地图定位' : '车端语音导航未就绪', mode, current);
      return;
    }
    this.voiceMapGoal = true;
    this.mapGoal = VoicePlaces.point(place);
    this.mapSpeed = this.speed;
    this.voiceCommandText = `正在${command.label}`;
    await this.startAutonomy('navigation', this.mapGoal, true);
    if (this.voicePlanValid(mode, current) && this.voiceQueueRunning && this.voiceQueueIndex === index &&
      this.voiceNavOperationId.length === 0) {
      this.failVoicePlan(this.autonomyMessage || '导航启动失败', mode, current);
    }
  }

  private updateVoiceNavigationProgress(): void {
    if (this.voiceNavOperationId && this.voiceQueueRunning) {
      this.voiceCommandText = `${this.voiceQueueCommands[this.voiceQueueIndex].label} · ${this.autonomyMessage}`;
    }
  }

  private finishVoiceNavigation(id: string, result: PhoneAutonomy): void {
    if (id !== this.voiceNavOperationId) { return; }
    this.voiceNavOperationId = '';
    const mode = this.voiceGeneration;
    const current = this.voiceCommandGeneration;
    if (!this.voiceQueueRunning || !this.voicePlanValid(mode, current)) { return; }
    if (result.state !== 'arrived') {
      this.failVoicePlan(PhoneApi.autonomyMessage(result.code, result.message, '导航已停止'), mode, current);
      return;
    }
    const index = this.voiceQueueIndex;
    this.voiceCommandText = `已完成：${this.voiceQueueCommands[index].label} · 已到达`;
    this.runVoiceStep(this.voiceQueueCommands, index + 1, mode, current);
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
      if (this.bootId && this.bootId !== status.bootId) {
        this.autonomyId = '';
        this.autonomyKind = '';
        this.navigationRunning = false;
        this.autonomyBusy = false;
        this.mapPath = [];
        this.mapLocalPath = [];
        this.navRevision = -1;
        this.controlEpoch = 0;
      }
      this.bootId = status.bootId;
      this.previewReady = false;
      this.failures = 0;
      this.connected = true;
      this.patrolMode = false;
      this.keepPreviewAwake(true);
      this.connecting = false;
      this.applyStatus(status);
      if (!this.pendingNavStop) { this.message = '已连接，等待实时画面…'; }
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
    this.pollPatrolDetection();
    if (this.mapPose !== null && !this.hasFreshMapPose()) {
      this.mapPose = null;
      if (this.autonomyKind === 'navigation' && this.navigationRunning) {
        this.autonomyMessage = '定位恢复中…';
      }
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
    if (typeof status.controlEpoch === 'number') {
      if (status.controlEpoch < this.controlEpoch) { return; }
      this.controlEpoch = status.controlEpoch;
    }
    this.vehicleControlBusy = status.controlBusy === true || status.moving === true;
    this.localizationResetAvailable = status.map?.mapId === RoomMap.id && status.map?.localizationResetAvailable === true;
    this.patrolRouteConfigured = status.map?.mapId === RoomMap.id ? status.map?.patrolRouteConfigured : undefined;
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
    this.syncMapSecondary();
    this.modelReady = status.modelReady === true;
    this.voiceNavigationLease = status.voiceNavigationLease === true;
    this.motionFault = status.motionFault === true;
    this.mapSafetyWarning = this.motionFault ? '底盘保护锁定' :
      (status.power?.state === 'critical' ? '电量过低' :
        (status.power?.state === 'low' ? '低电量限速' :
          (status.map?.localizationQuality === 'bridged' ? 'ICP 定位桥接 · 限速' : '')));
    const pose = status.map?.pose;
    this.mapPose = !this.localizationResetBusy && status.map?.mapId === RoomMap.id && pose !== undefined && pose !== null &&
      RoomMap.validPose(pose) ? pose : null;
    if (this.mapPose !== null && this.localizationResetMessage === '正在重新定位，请保持小车静止') {
      this.localizationResetMessage = '';
    }
    this.mapPoseReceivedAt = Date.now();
    const rawObstacles = status.map?.obstacles;
    if (!this.localizationResetBusy && status.map?.mapId === RoomMap.id && Array.isArray(rawObstacles)) {
      const obstacles = rawObstacles.filter((box: MapObstacle) =>
        Number.isFinite(box.minX) && Number.isFinite(box.minY) &&
        Number.isFinite(box.maxX) && Number.isFinite(box.maxY) &&
        box.minX <= box.maxX && box.minY <= box.maxY);
      if (!this.sameMapObstacles(this.mapObstacles, obstacles)) { this.mapObstacles = obstacles; }
    } else if (this.mapObstacles.length > 0) {
      this.mapObstacles = [];
    }
    const auto = status.autonomy;
    if (this.pendingNavStop && this.pendingStopEndpoint === PhoneApi.normalizeEndpoint(this.endpoint)) {
      if (this.autonomyStopping === null && this.connected) { this.stopAutonomy(true); }
      this.autonomyMessage = '停车待确认 · 正在向车端发送指令';
    } else if (auto !== undefined && auto.kind === 'navigation' &&
      (auto.voiceNavigation !== true || auto.operationId === this.voiceNavOperationId)) {
      const autoActive = auto.state === 'running' || auto.state === 'armed';
      if (autoActive) {
        const reattaching = this.autonomyId !== auto.operationId || this.autonomyTimer < 0;
        if (reattaching) {
          this.navRevision = -1;
          this.navSequence = Math.max(0, auto.updateSequence ?? 0);
          this.mapSpeed = auto.targetSpeed ?? status.speed;
        }
        this.navSequence = Math.max(this.navSequence, auto.updateSequence ?? 0);
        this.autonomyId = auto.operationId;
        this.autonomyKind = 'navigation';
        this.navigationRunning = true;
        if (!this.applyNavigationSnapshot(auto)) { return; }
        this.autonomyMessage = PhoneApi.autonomyMessage(auto.code, auto.message,
          this.mapSpeed === 0 ? '速度为 0 · 已暂停移动' : '正在前往目的地');
        this.notifyAutonomyStatus(auto.operationId, auto.state, auto.code, this.autonomyMessage);
        this.updateVoiceNavigationProgress();
        if (reattaching && this.connected) {
          if (this.autonomyTimer >= 0) { clearInterval(this.autonomyTimer); }
          const activeId = auto.operationId;
          const activeBoot = this.bootId;
          this.autonomyTimer = setInterval(() => this.renewAutonomy(activeId, activeBoot), 600);
        }
      } else if (!autoActive &&
        (this.navigationRunning || (this.autonomyKind === 'navigation' && this.autonomyId === auto.operationId))) {
        if (auto.voiceNavigation === true && !this.applyNavigationSnapshot(auto)) { return; }
        if (this.autonomyTimer >= 0) { clearInterval(this.autonomyTimer); this.autonomyTimer = -1; }
        this.autonomyId = '';
        this.autonomyKind = '';
        this.navigationRunning = false;
        this.autonomyBusy = false;
        this.mapPath = [];
        this.mapLocalPath = [];
        this.autonomyMessage = PhoneApi.autonomyMessage(auto.code, auto.message,
          auto.state === 'arrived' ? '已到达目的地' : (auto.state === 'stopped' ? '已停止' : '导航失败'));
        this.notifyAutonomyStatus(auto.operationId, auto.state, auto.code, this.autonomyMessage);
        this.finishVoiceNavigation(auto.operationId, auto);
      }
    }
    if (!this.pendingNavStop && this.autonomyKind === 'navigation' && auto === undefined && !status.controlBusy && !this.autonomyBusy) {
      if (this.autonomyTimer >= 0) { clearInterval(this.autonomyTimer); this.autonomyTimer = -1; }
      this.autonomyId = '';
      this.autonomyKind = '';
      this.navigationRunning = false;
      this.mapPath = [];
      this.mapLocalPath = [];
      this.autonomyMessage = '车端当前无导航任务';
      if (this.voiceNavOperationId) {
        this.voiceNavOperationId = '';
        this.cancelVoiceCommand();
        this.voiceCommandText = '车端当前无导航任务，后续指令已取消';
      }
    }
    if (this.patrolMode && auto?.kind === 'patrol' && auto?.operationId === this.autonomyId &&
      (auto.state === 'armed' || auto.state === 'running')) {
      this.applyNavigationSnapshot(auto);
    }
    if (this.patrolMode && status.detection && status.detection.operationId === this.autonomyId &&
      status.detection.eventId !== this.lastDetectionId) {
      this.lastDetectionId = status.detection.eventId;
      this.lastDetectionText = status.detection.message.replace('发现疑似陌生人员', '巡检发现人员');
      Haptics.hard();
      this.showConnectionToast(this.lastDetectionText, 2500);
    }
    if (this.autonomyId && this.autonomyKind === 'patrol' && !this.modelReady) { this.stopAutonomy(); }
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

  private disconnect(stopAuto: boolean = true): void {
    ++this.mapRequestGeneration;
    this.exitVoiceMode(false);
    const autonomousStop = stopAuto ? this.stopAutonomy() : Promise.resolve(true);
    if (!stopAuto && this.autonomyTimer >= 0) {
      clearInterval(this.autonomyTimer);
      this.autonomyTimer = -1;
    }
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
    this.localizationResetAvailable = false;
    this.localizationResetBusy = false;
    this.localizationResetMessage = '';
    this.localizationPicking = false;
    this.localizationHint = null;
    this.vehicleControlBusy = false;
    this.mapSafetyWarning = '';
    this.mapLocalPath = [];
    this.mapObstacles = [];
    this.lastDetectionId = '';
    this.lastAutonomyToastKey = '';
    this.lastDetectionText = '';
    this.patrolRouteConfigured = undefined;
    this.clearPatrolDetection();
    this.lidarReady = false;
    this.lidarPoints = 0;
    this.radarFreshness = '等待扫描';
    this.frontMm = null;
    this.sector90Mm = null;
    this.sector270Mm = null;
    this.cameraFrame = undefined;
    this.previewFps = 0;
    this.speedPending = false;
    this.stopMapSecondary();
    this.mapSecondaryRetryAt = 0;
    this.cameraStream.stop();
    this.connectionCleanup = this.closeConnection(this.connectionOpening, this.connectionCleanup, autonomousStop);
    if (!this.disposed) { this.message = stopAuto ? '已断开' : '网络重连中 · 小车继续前往目标点'; }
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
    // Persistent navigation continues on the vehicle across WLAN drops.
    const keepNav = !this.voiceNavOperationId && (this.autonomyKind === 'navigation' || this.navigationRunning || this.pendingNavStop);
    // Start recovery only after live video, then allow bounded retries while
    // the server restarts. While navigation is active, retry indefinitely.
    const recovering = this.connectionNotice === '自动重连' && this.reconnectAttempt > 0;
    const recover = this.connectionWanted && !this.disposed &&
      (this.previewReady || recovering || keepNav) && (keepNav || this.reconnectAttempt < this.maxReconnectAttempts);
    const failedBeforeFrame = !this.previewReady;
    const notice = this.connectionNotice;
    hilog.warn(0xA57A, 'AstraConnection',
      'connection lost: %{public}s; ready=%{public}s attempt=%{public}s keepNav=%{public}s',
      text, this.previewReady.toString(), this.reconnectAttempt.toString(), keepNav.toString());
    this.disconnect(!keepNav);
    this.connectionWanted = recover;
    if (keepNav) {
      this.autonomyMessage = this.pendingNavStop ? '停车待确认 · 正在重连' : '网络重连中 · 小车自主导航';
      this.message = this.autonomyMessage;
    } else {
      this.message = recover ? `${text}，正在尝试恢复连接…` :
        (failedBeforeFrame ? `${notice}失败：${text}，请手动连接` : text);
    }
    this.showConnectionToast(this.message);
    if (recover) {
      const current = this.connectionGeneration;
      this.reconnectAttempt++;
      const delayMs = this.reconnectAttempt === 1 ? 500 : (this.reconnectAttempt === 2 ? 2000 : (keepNav ? 2000 : 4000));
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
    const session: PhoneSession = await this.api.session(this.controlEpoch);
    if (!this.connected || current !== this.controlGeneration) {
      await this.api.stop(session.sessionId);
      throw new Error('控制已取消');
    }
    this.sessionId = session.sessionId;
    return session.sessionId;
  }

  private async beginAction(key: string, held: boolean, fromVoice: boolean = false): Promise<void> {
    if (!fromVoice && this.voiceQueueRunning) {
      this.showConnectionToast('请先停止当前语音任务');
      return;
    }
    if (this.localizationResetBusy || this.autonomyId || this.autonomyBusy || this.patrolMode || this.pendingNavStop || this.motionFault) { return; }
    if (!this.connected || !this.previewReady) { this.showUnavailable(); return; }
    if (held && this.pressedKey.length > 0) { return; }
    const current = ++this.controlGeneration;
    this.pressedKey = held ? key : '';
    const stopped = await this.stopCurrent();
    if (!this.connected || current !== this.controlGeneration) { return; }
    if ((this.voiceMode || fromVoice) && !stopped) { this.pressedKey = ''; return; }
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
    if (this.voiceQueueRunning || this.pressedKey !== key) { return; }
    this.pressedKey = '';
    ++this.controlGeneration;
    this.stopCurrent();
    this.message = '已停车';
  }

  private emergencyStop(): void {
    this.stopAutonomy(true);
    if (this.voiceMode || this.voiceQueueRunning) {
      this.cancelVoiceCommand();
      if (this.voiceMode) { this.voiceRecognition.discardPending(); }
      this.speedPending = false;
      this.speedDesired = this.speed;
      this.sliderSpeed = this.speed;
      if (this.speedTimer >= 0) { clearTimeout(this.speedTimer); this.speedTimer = -1; }
      this.voiceCommandText = '已发送停车指令';
    }
    if (!this.connected) { this.showConnectionToast('停车待确认 · 等待重连'); return; }
    ++this.controlGeneration;
    this.pressedKey = '';
    this.stopCurrent();
    this.message = '正在发送停车指令';
  }

  private async stepSpeed(key: string): Promise<void> {
    this.changeSpeed(Math.min(100, Math.max(0, this.sliderSpeed + (key === 'up' ? 20 : -20))));
  }

  private changeSpeed(value: number): void {
    if (this.localizationResetBusy || this.autonomyId || this.autonomyBusy || this.patrolMode || this.pendingNavStop || this.motionFault) { return; }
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
    if (this.localizationResetBusy || this.autonomyId || this.autonomyBusy || this.patrolMode || this.pendingNavStop || this.motionFault) { return false; }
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

  private async capture(source: string = this.cameraSource): Promise<boolean> {
    if (!this.connected) { this.showUnavailable(); return false; }
    if (this.captureBusy || !this.captureStore) { return false; }
    this.captureBusy = true;
    try {
      const capture = await this.api.capture(this.dualCamera ? source : '');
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
  private ConnectionCameraCard(source: string, title: string) {
    Column({ space: 6 }) {
      Text(`${title} · 16:9`).fontSize(12).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_control')).width('100%')
      Stack({ alignContent: Alignment.Center }) {
        if (this.connected && source === this.cameraSource &&
          this.cameraStatus === 'live' && this.cameraFrame !== undefined) {
          Image(this.cameraFrame).width('100%').height('100%').objectFit(ImageFit.Contain).draggable(false)
        } else if (this.connected && source !== this.cameraSource &&
          (source === 'astra' ? this.astraReady : this.orangePiReady) &&
          this.mapSecondaryFrame !== undefined) {
          Image(this.mapSecondaryFrame).width('100%').height('100%').objectFit(ImageFit.Contain).draggable(false)
        } else {
          Text(!this.connected ? '未连接' :
            ((source === 'astra' ? this.astraReady : this.orangePiReady) ? '等待实时画面…' : '摄像头离线'))
            .fontSize(12).fontColor($r('app.color.camera_hint'))
        }
        Text(`${title} · ${(source === this.cameraSource ? this.previewFps : this.mapSecondaryFps).toFixed(0)} FPS`)
          .fontSize(10).fontColor(Color.White)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor('#880B1622').borderRadius(9)
          .position({ x: 8, y: 8 }).hitTestBehavior(HitTestMode.None)
      }.width('100%').aspectRatio(16 / 9)
        .backgroundColor($r('app.color.camera_background')).borderRadius(14).clip(true)
        .accessibilityGroup(true)
        .accessibilityText(`${title} 连接预览画面`)
    }.width('100%').alignItems(HorizontalAlign.Start)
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
            .scale({ x: this.pressedAction === 'connect' ? 0.97 : 1, y: this.pressedAction === 'connect' ? 0.97 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .visualEffect(this.actionEffect('connect').buildEffect())
            .accessibilityText(this.connectionWanted ? (this.connected ? '断开小车连接' : '取消连接') : '连接小车')
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.pressedAction = 'connect'; }
              if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedAction = ''; }
            })
            .onClick(() => { Haptics.hard(); if (this.connectionWanted) { this.disconnect(); } else { this.connect(); } })
          Text(this.message).fontSize(12).fontColor($r('app.color.text_secondary')).width('100%').maxLines(2)
        }.width('100%').alignItems(HorizontalAlign.Start)
          .opacity(this.connectionAnimStep1).translate({ y: this.connectionAnimStep1 ? 0 : 12 })
        ConnectionIndicators({ connected: this.connected, astraReady: this.astraReady, orangePiReady: this.orangePiReady,
          lidarReady: this.lidarReady, modelReady: this.modelReady })
          .opacity(this.connectionAnimStep2).translate({ y: this.connectionAnimStep2 ? 0 : 12 })
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Stack() { this.ConnectionCameraCard('astra', 'Astra Plus') }
              .layoutWeight(1)
            Stack() { this.ConnectionCameraCard('orange_pi', 'Orange Pi') }
              .layoutWeight(1)
          }.width('100%').alignItems(VerticalAlign.Top)
          Text('小车定位').fontSize(14).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).width('100%')
          Stack() {
            MapScreen({ readOnly: true, connected: this.connected, pose: this.mapPose,
              goal: this.localizationHint, pickingLocation: this.localizationPicking,
              obstacles: this.mapObstacles, cameraFrame: $cameraFrame, secondaryCameraFrame: $mapSecondaryFrame,
              onTarget: (point: MapPoint) => {
                if (this.localizationPicking && this.canResetLocalization()) {
                  Haptics.soft();
                  this.localizationHint = point;
                }
              } })
          }.width('100%').aspectRatio(RoomMap.width / RoomMap.height)
            .borderRadius(14).clip(true)
          Row({ space: 8 }) {
            Text(this.localizationStatus()).fontSize(12)
              .fontColor($r('app.color.text_secondary')).layoutWeight(1)
            if (this.localizationPicking) {
              Button('取消').height(32).fontSize(12)
                .onClick(() => {
                  this.localizationPicking = false;
                  this.localizationHint = null;
                  this.localizationResetMessage = '';
                })
            }
          }.width('100%')
          Row({ space: 8 }) {
            Button(this.localizationResetBusy ? '请求中…' : '重新定位')
              .layoutWeight(1).height(44).borderRadius(14)
              .backgroundColor($r('app.color.accent_green')).fontColor(Color.White)
              .enabled(this.canResetLocalization())
              .accessibilityText('重新定位')
              .onClick(() => { this.resetLocalization(); })
            Button(this.localizationPicking ? '确认选点' : '地图选点')
              .layoutWeight(1).height(44).borderRadius(14)
              .enabled(this.canResetLocalization() && (!this.localizationPicking || this.localizationHint !== null))
              .onClick(() => { this.selectLocalizationHint(); })
          }.width('100%')
          Text(`雷达读数 左 ${RadarPresentation.rawText(this.sector270Mm)} / ` +
            `前 ${RadarPresentation.rawText(this.frontMm)} / 右 ${RadarPresentation.rawText(this.sector90Mm)}`)
            .fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
          Text(this.radarFreshness)
            .fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start)
          .opacity(this.connectionAnimStep3).translate({ y: this.connectionAnimStep3 ? 0 : 12 })
      }
      .width('100%').alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Start)
      .padding({ left: 16, right: 16, top: 14, bottom: 24 + this.safeBottom })
    }
    .width('100%').height('100%').align(Alignment.TopStart).scrollBar(BarState.On)
    .onAppear(() => this.connectionScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false }))
    .backgroundColor($r('app.color.page_background'))
  }

  private actionEffect(key: string): hdsEffect.HdsEffectBuilder {
    return new hdsEffect.HdsEffectBuilder()
      .pressShadow(this.pressedAction === key ? hdsEffect.PressShadowType.BLEND_WHITE :
        hdsEffect.PressShadowType.NONE)
      .pointLight({
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: { color: '#FFFFFF', intensity: this.pressedAction === key ? 7 : 0, height: 100 }
      });
  }

  private landscapeControlWidth(): number {
    return Math.min(440, Math.max(240, this.surfaceWidth() - Math.max(12, this.safeLeft) -
      Math.max(12, this.safeRight) - 240));
  }

  @Builder
  private PageMap(name: string) {
    if (name === 'Gallery') {
      CaptureGallery({
        items: this.captures,
        isLandscape: this.isLandscape,
        safeLeft: this.safeLeft,
        safeRight: this.safeRight,
        safeBottom: this.safeBottom,
        onRemove: (itemName: string) => this.removeCapture(itemName),
        onDownload: (item: CaptureItem) => this.downloadCapture(item),
        onClose: () => this.closeGallery()
      })
    } else if (name === 'Drive') {
      DriveScreen({
        cameraFrame: $cameraFrame,
        isLandscape: this.isLandscape,
        connected: this.connected,
        cameraStatus: this.cameraStatus,
        cameraSource: this.cameraSource,
        cameraLabel: this.cameraLabel(),
        previewFps: this.previewFps,
        lidarReady: this.lidarReady,
        frontMm: this.frontMm,
        leftMm: this.sector270Mm,
        rightMm: this.sector90Mm,
        people: this.patrolPeople,
        activeKey: this.activeKey,
        sliderSpeed: this.sliderSpeed,
        captureBusy: this.captureBusy,
        message: this.message,
        safeTop: this.safeTop,
        safeBottom: this.safeBottom,
        safeLeft: this.safeLeft,
        safeRight: this.safeRight,
        surfaceWidth: this.surfaceWidth(),
        surfaceHeight: this.surfaceHeight(),
        pictureWidth: this.pictureWidth(),
        pictureHeight: this.pictureHeight(),
        padSize: this.padSize(),
        canStart: (key: string) => this.pressedKey.length === 0,
        onStart: (key: string) => this.beginAction(key, true),
        onEnd: (key: string) => this.endAction(key),
        onStop: () => { Haptics.hard(); this.emergencyStop(); },
        onSpeedChange: (value: number) => this.changeSpeed(value),
        onCapture: () => { Haptics.hard(); this.capture(); },
        onSwitchCamera: () => this.switchCamera(),
        onOpenConnection: () => this.openConnectionSheet(),
        onOpenGallery: () => this.openGallery(),
        onUnavailable: () => this.showUnavailable(),
        onBack: () => this.backFromDrive(),
        onShown: () => this.onDriveShown(),
        onWillDisappear: () => this.stopDriveControl(),
        onClose: () => this.closeDrive()
      })
    }
  }

  @Builder
  private MapWorkspace(landscape: boolean) {
    MapScreen({
      landscape: landscape,
      patrolRunning: this.patrolMode,
      canStartPatrol: this.canStartPatrol(),
      voiceActive: this.voicePanelOpen || this.voiceMode,
      voiceListening: this.voiceListening,
      people: this.patrolPeople,
      positionedPeople: this.patrolPositionedPeople,
      detectionStatus: this.patrolDetectionStatus,
      lastDetection: this.lastDetectionText,
      onTogglePatrol: () => this.togglePatrol(),
      connected: this.connected,
      pose: this.mapPose,
      goal: this.mapGoal,
      path: this.mapPath,
      localPath: this.mapLocalPath,
      safetyWarning: this.mapSafetyWarning,
      obstacles: this.mapObstacles,
      speed: this.mapSpeed,
      cameraFrame: $cameraFrame,
      secondaryCameraFrame: $mapSecondaryFrame,
      secondaryPreviewFps: this.mapSecondaryFps,
      cameraSource: this.cameraSource,
      astraReady: this.astraReady,
      orangePiReady: this.orangePiReady,
      cameraStatus: this.cameraStatus,
      previewFps: this.previewFps,
      lidarReady: this.lidarReady,
      frontMm: this.frontMm,
      leftMm: this.sector270Mm,
      rightMm: this.sector90Mm,
      captureBusy: this.captureBusy,
      running: this.patrolMode || this.navigationRunning,
      busy: this.autonomyBusy,
      status: this.patrolMode ? this.patrolStatusText() :
        (this.navigationRunning || this.pendingNavStop || this.autonomyMessage.length > 0 ?
          this.autonomyMessage : this.patrolStatusText()),
      onTarget: (goal: MapPoint) => this.requestMapTarget(goal),
      onInvalidTarget: () => this.invalidMapTarget(),
      onPatrolMapBlocked: () => this.patrolMapBlocked(),
      onSpeed: (value: number) => this.changeMapSpeed(value),
      onStop: () => this.stopMap(),
      onToggleVoice: () => { this.toggleVoiceOverlay(); },
      onOpenDrive: () => this.openDrive(),
      onOpenConnection: () => this.openConnectionSheet(),
      onOpenGallery: () => this.openGallery(),
      onCapture: (source: string) => { this.capture(source); }
    })
  }

  @Builder
  private VoiceOverlay(compact: boolean) {
    Scroll() {
      VoiceControlPanel({
        listening: this.voiceListening,
        connected: this.connected,
        previewReady: this.previewReady,
        transcript: this.voiceTranscript,
        command: this.voiceCommandText,
        plan: this.voicePlanText,
        compact: compact,
        showClose: true,
        captureBusy: this.captureBusy,
        needsConfirmation: this.voiceNeedsConfirmation,
        parsing: this.voiceParsing,
        onConfirm: () => { this.executeVoiceCommand('确认执行'); },
        onCancel: () => { Haptics.hard(); this.emergencyStop(); },
        onCapture: () => { Haptics.hard(); this.capture(); },
        onToggleListening: () => this.toggleVoiceListening(),
        onOpenConnection: () => this.openConnectionSheet(),
        onClose: () => this.closeVoiceOverlay()
      })
    }
    .scrollBar(BarState.Off)
    .width(compact ? Math.min(420, Math.max(280, this.surfaceWidth() * 0.36)) : '100%')
    .constraintSize({ maxHeight: compact ? Math.max(120, this.surfaceHeight() - Math.max(8, this.safeTop) - 72) : 280 })
    .borderRadius(18)
    .shadow({ radius: 18, color: '#40000000', offsetY: 6 })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
    HdsNavigation(this.pageStack) {
      if (this.isLandscape) {
        Stack({ alignContent: Alignment.BottomStart }) {
          Column() {
            this.MapWorkspace(true)
          }
          .width('100%').height('100%')
          .padding({
            top: Math.max(8, this.safeTop),
            bottom: Math.max(10, this.safeBottom),
            left: Math.max(12, this.safeLeft),
            right: Math.max(12, this.safeRight)
          })
          .backgroundColor(Color.Black)

          if (this.voicePanelOpen && !this.driveOpen && !this.galleryOpen && !this.showConnection) {
            Column() {
              this.VoiceOverlay(true)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({
              left: Math.max(12, this.safeLeft),
              right: Math.max(12, this.safeRight),
              bottom: Math.max(12, this.safeBottom)
            })
            .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], this.galleryOpen ? [] : [LayoutSafeAreaEdge.ALL])
        .width('100%').height('100%').backgroundColor(Color.Black)
        .onAreaChange((_oldValue: Area, newValue: Area) => {
          const width: number = Number(newValue.width);
          const height: number = Number(newValue.height);
          if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) { return; }
          this.landscapeContentWidth = width;
          this.landscapeContentHeight = height;
        })
      } else {
        Stack({ alignContent: Alignment.Bottom }) {
          Column({ space: 8 }) {
            ConnectionIndicators({
              connected: this.connected,
              astraReady: this.astraReady,
              orangePiReady: this.orangePiReady,
              lidarReady: this.lidarReady,
              modelReady: this.modelReady,
              onOpen: () => this.openConnectionSheet()
            })
            Column() {
              this.MapWorkspace(false)
            }.width('100%').layoutWeight(1)
          }
          .width('100%').height('100%')
          .padding({ left: 14, right: 14, top: 6, bottom: 12 + this.safeBottom })
          .backgroundColor($r('app.color.page_background'))

          if (this.voicePanelOpen && !this.driveOpen && !this.galleryOpen && !this.showConnection) {
            Column() {
              this.VoiceOverlay(false)
            }
            .width('100%')
            .padding({ left: 14, right: 14, bottom: 64 + this.safeBottom })
            .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.page_background'))
      }
    }
    .mode(NavigationMode.Stack)
    .navDestination(this.PageMap)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideTitleBar(this.isLandscape)
    .hideBackButton(true)
    .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
    .backgroundColor(this.isLandscape ? (this.galleryOpen ? $r('app.color.gallery_background') : Color.Black) : $r('app.color.page_background'))
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      this.updateViewport(Number(newValue.width), Number(newValue.height));
    })
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], this.isLandscape && !this.galleryOpen ?
      [LayoutSafeAreaEdge.ALL] : [])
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
        title: { mainTitle: 'Astra Plus' },
        menu: { maxCount: 2, value: [
          { content: { label: '连接', icon: $r('sys.symbol.connection'), isEnabled: true,
            action: () => { Haptics.hard(); this.openConnectionSheet(); } } },
          { content: { label: '图库', icon: $r('sys.symbol.picture'), isEnabled: true,
            action: () => { Haptics.hard(); this.openGallery(); } } }
        ] }
      }
    })
    .bindSheet($$this.showConnection, this.ConnectionSheet(), {
      height: SheetSize.LARGE, showClose: true, title: { title: '连接小车' },
      backgroundColor: $r('app.color.page_background'),
      onAppear: () => this.startConnectionEntrance(),
      onWillDismiss: (action: DismissSheetAction) => { Haptics.hard(); action.dismiss(); },
      onDisappear: () => {
        this.stopConnectionEntrance(); this.showConnection = false;
        this.localizationPicking = false; this.localizationHint = null; this.syncMapSecondary();
      }
    })
    if ((this.voicePanelOpen || this.voiceMode || this.voiceListening) &&
      !this.driveOpen && !this.galleryOpen && !this.showConnection) {
      VoiceModeGlow()
        .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
        .hitTestBehavior(HitTestMode.None)
    } else if (this.patrolMode && !this.driveOpen && !this.galleryOpen && !this.showConnection) {
      PatrolModeGlow()
        .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
        .hitTestBehavior(HitTestMode.None)
    }
    }
    .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
    .backgroundColor(this.isLandscape ? (this.galleryOpen ? $r('app.color.gallery_background') : Color.Black) : $r('app.color.page_background'))
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], this.isLandscape && !this.galleryOpen ?
      [LayoutSafeAreaEdge.ALL] : [LayoutSafeAreaEdge.BOTTOM])
  }
}
