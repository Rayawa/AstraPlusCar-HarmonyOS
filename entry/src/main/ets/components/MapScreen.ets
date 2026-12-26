import { image } from '@kit.ImageKit';
import { hdsEffect } from '@kit.UIDesignKit';
import { MapObstacle, MapPoint, MapPose, PhonePersonBox } from '../services/PhoneApi';
import { MapLayout, MapLayoutResult } from '../services/MapLayout';
import { RoomMap } from '../services/RoomMap';
import { Haptics } from '../services/Haptics';
import { RadarWarningHud } from './RadarWarningHud';
import { PatrolCameraPreview } from './PatrolCameraPreview';

interface ObstacleRect {
  key: string;
  left: number;
  top: number;
  width: number;
  height: number;
}

/** One tile observes only its own live image and HUD state. */
@Component
struct MapCameraPreview {
  @Link frame: image.PixelMap | undefined;
  @Prop source: string = 'astra';
  @Prop connected: boolean = false;
  @Prop live: boolean = false;
  @Prop fps: number = 0;
  @Prop lidarReady: boolean = false;
  @Prop frontMm: number | null = null;
  @Prop leftMm: number | null = null;
  @Prop rightMm: number | null = null;
  @Prop people: PhonePersonBox[] = [];
  @Prop captureBusy: boolean = false;
  onCapture: (source: string) => void = () => {};
  @State private camWidth: number = 320;
  @State private camHeight: number = 180;

  private label(): string { return this.source === 'astra' ? 'Astra Plus' : 'Orange Pi'; }

  private isCompact(): boolean { return this.camHeight < 120 || this.camWidth < 190; }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.frame !== undefined && this.live) {
        if (this.source === 'astra') {
          PatrolCameraPreview({ frame: $frame, boxes: this.people })
        } else {
          Image(this.frame).width('100%').height('100%').objectFit(ImageFit.Contain)
            .draggable(false).hitTestBehavior(HitTestMode.None)
        }
      } else {
        Column({ space: this.isCompact() ? 3 : 6 }) {
          SymbolGlyph($r('sys.symbol.camera_slash'))
            .fontSize(this.isCompact() ? 18 : 26)
            .fontColor(['#8C9CA8'])
          Text(!this.connected ? (this.isCompact() ? '未连接' : '连接小车后显示画面') :
            (this.live ? (this.isCompact() ? '等待画面' : '等待实时画面') : '摄像头暂不可用'))
            .fontSize(this.isCompact() ? 10 : 11)
            .fontColor('#A5B4C1')
            .maxLines(1)
        }
        .width('100%').height('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: this.isCompact() ? 14 : 0 })
      }
      RadarWarningHud({
        scanning: this.lidarReady,
        frontMm: this.frontMm,
        leftMm: this.leftMm,
        rightMm: this.rightMm,
        pictureWidth: this.camWidth,
        pictureHeight: this.camHeight,
        ringWidth: Math.min(360, this.camWidth * 0.50)
      })
        .position({ x: 0, y: 0 })
      Row({ space: 4 }) {
        Text('●')
          .fontSize(7)
          .fontColor(this.connected && this.live ? '#48EAB0' : '#FF6259')
        Text(this.captureBusy ? '保存中…' : `${this.label()} · ${this.fps.toFixed(0)} FPS`)
          .fontSize(9).fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(1)
      }
        .padding({ left: 6, right: 6, top: 3, bottom: 3 }).backgroundColor('#990B1622')
        .borderRadius(8).border({ width: 0.5, color: '#33FFFFFF' })
        .margin({ left: 6, top: 6 })
        .alignItems(VerticalAlign.Center)
        .hitTestBehavior(HitTestMode.None)
      Row() {}.width('100%').height('100%')
        .accessibilityText(`截图 ${this.label()}`)
        .accessibilityDescription(`轻触拍摄 ${this.label()} 当前画面并保存到图库`)
        .onClick(() => {
          Haptics.hard();
          this.onCapture(this.source);
        })
    }.width('100%').height('100%').backgroundColor('#060B11').clip(true)
      .onAreaChange((_old: Area, area: Area) => {
        const w: number = Number(area.width);
        const h: number = Number(area.height);
        if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0 &&
          (Math.abs(w - this.camWidth) > 0.5 || Math.abs(h - this.camHeight) > 0.5)) {
          this.camWidth = w;
          this.camHeight = h;
        }
      })
      .accessibilityGroup(true)
      .accessibilityText(`${this.label()} 实时摄像头画面`)
  }
}

/** Unified overview workspace: dual cameras, full-size unobstructed map with in-map legend, patrol, voice, drive and emergency stop. */
@Component
export struct MapScreen {
  @Prop landscape: boolean = false;
  @Prop readOnly: boolean = false;
  @Prop patrolRunning: boolean = false;
  @Prop canStartPatrol: boolean = false;
  @Prop voiceActive: boolean = false;
  @Prop voiceListening: boolean = false;
  @Prop people: PhonePersonBox[] = [];
  @Prop positionedPeople: PhonePersonBox[] = [];
  @Prop detectionStatus: string = '';
  @Prop lastDetection: string = '';
  @Prop pickingLocation: boolean = false;
  @Prop connected: boolean = false;
  @Prop pose: MapPose | null = null;
  @Prop goal: MapPoint | null = null;
  @Prop @Watch('updateRouteGeometry') path: MapPoint[] = [];
  @Prop localPath: MapPoint[] = [];
  @Prop safetyWarning: string = '';
  @Prop @Watch('updateObstacleGeometry') obstacles: MapObstacle[] = [];
  @Prop running: boolean = false;
  @Prop busy: boolean = false;
  @Prop status: string = '';
  @Prop speed: number = 40;
  @Prop cameraStatus: string = 'waiting';
  @Prop previewFps: number = 0;
  @Prop cameraSource: string = 'astra';
  @Prop astraReady: boolean = false;
  @Prop orangePiReady: boolean = false;
  @Prop secondaryPreviewFps: number = 0;
  @Prop lidarReady: boolean = false;
  @Prop frontMm: number | null = null;
  @Prop leftMm: number | null = null;
  @Prop rightMm: number | null = null;
  @Prop captureBusy: boolean = false;
  @Link cameraFrame: image.PixelMap | undefined;
  @Link secondaryCameraFrame: image.PixelMap | undefined;
  onTarget: (goal: MapPoint) => void = () => {};
  onInvalidTarget: () => void = () => {};
  onPatrolMapBlocked: () => void = () => {};
  onSpeed: (speed: number) => void = () => {};
  onStop: () => void = () => {};
  onTogglePatrol: () => void = () => {};
  onToggleVoice: () => void = () => {};
  onOpenDrive: () => void = () => {};
  onOpenConnection: () => void = () => {};
  onOpenGallery: () => void = () => {};
  onCapture: (source: string) => void = () => {};
  @State private viewWidth: number = 0;
  @State private viewHeight: number = 0;
  @State private portraitWidth: number = 352;
  @State private landscapeWidth: number = 0;
  @State private landscapeHeight: number = 0;
  @State private stopPressed: boolean = false;
  @State private patrolPressed: boolean = false;
  @State private voicePressed: boolean = false;
  @State private drivePressed: boolean = false;
  @State private connPressed: boolean = false;
  @State private galleryPressed: boolean = false;
  @State private layout: MapLayoutResult = MapLayout.empty();
  @State private activityCommands: string = '';
  @State private routeCommands: string = '';
  @State private obstacleRects: ObstacleRect[] = [];
  private lastSliderVibration: number = 0;

  private isShortLandscape(): boolean {
    return this.landscapeHeight > 0 && this.landscapeHeight < 460;
  }

  private landscapeLeftWidth(): number {
    if (this.landscapeWidth <= 0) { return 296; }
    if (this.isShortLandscape()) {
      return Math.round(Math.min(this.landscapeWidth * 0.38, Math.max(240, this.landscapeWidth * 0.34)));
    }
    return Math.round(Math.min(350, Math.max(240, this.landscapeWidth * 0.31)));
  }

  private landscapeTileHeight(): number {
    const leftW = this.landscapeLeftWidth();
    if (this.isShortLandscape()) {
      return Math.round(((leftW - 6) / 2) * 9 / 16);
    }
    const ideal = Math.round(leftW * 9 / 16);
    if (this.landscapeHeight <= 0) { return ideal; }
    const maxTile = Math.max(96, Math.floor((this.landscapeHeight - 210) / 2));
    return Math.min(ideal, maxTile);
  }

  private portraitCameraHeight(): number {
    const tileW = (Math.max(240, this.portraitWidth) - 8) / 2;
    return Math.round(Math.min(210, Math.max(88, tileW * 9 / 16)));
  }

  private isCompactLegend(): boolean {
    return this.imageWidth() < 440;
  }

  private recomputeLayout(): void {
    if (this.viewWidth <= 0 || this.viewHeight <= 0) {
      this.layout = MapLayout.empty();
      this.activityCommands = this.routeCommands = '';
      this.obstacleRects = [];
      return;
    }
    const oldWidth = this.imageWidth();
    const oldHeight = this.imageHeight();
    // Full-area fit: the legend lives inside the map's dead top-right corner.
    this.layout = MapLayout.solvePortrait(this.viewWidth, this.viewHeight);
    if (oldWidth !== this.imageWidth() || oldHeight !== this.imageHeight()) {
      this.activityCommands = this.activityPath();
      this.updateRouteGeometry();
      this.updateObstacleGeometry();
    }
  }

  private updateRouteGeometry(): void {
    this.routeCommands = this.routePath();
  }

  private updateObstacleGeometry(): void {
    this.obstacleRects = this.imageWidth() > 0 && this.imageHeight() > 0 ?
      this.obstacles.map((box: MapObstacle, index: number) => this.obstacleRect(box, index)) : [];
  }

  private imageWidth(): number { return this.layout.map.width; }
  private imageHeight(): number { return this.layout.map.height; }
  private left(): number { return this.layout.map.left; }
  private top(): number { return this.layout.map.top; }

  private select(x: number, y: number): void {
    if (this.readOnly && !this.pickingLocation) { return; }
    if (this.patrolRunning) {
      this.onPatrolMapBlocked();
      return;
    }
    if (this.busy || this.imageWidth() <= 0 || this.imageHeight() <= 0) { return; }
    const u = (x - this.left()) / this.imageWidth();
    const v = (y - this.top()) / this.imageHeight();
    if (u >= 0 && u <= 1 && v >= 0 && v <= 1) {
      const goal = RoomMap.fromImage(u, v);
      if (this.pickingLocation || RoomMap.isActivityPoint(goal)) { this.onTarget(goal); }
      else { this.onInvalidTarget(); }
    }
  }

  private stateText(): string {
    if (this.status.startsWith('停车待确认')) { return this.status; }
    if (this.safetyWarning.length > 0) { return `${this.safetyWarning} ${this.status}`; }
    if (this.status.length > 0) { return this.status; }
    if (!this.connected) { return '小车未连接'; }
    if (this.pose === null) { return '等待定位'; }
    return '已定位 · 点击绿色区域导航或开始巡检';
  }

  private showPortraitStatusBanner(): boolean {
    if (this.status.startsWith('停车待确认')) { return true; }
    if (this.safetyWarning.length > 0) { return true; }
    if (this.running || this.busy) { return true; }
    if (this.lastDetection.length > 0 || this.detectionStatus.length > 0) { return true; }
    return this.connected && this.status.length > 0 &&
      this.status !== '小车未连接' &&
      this.status !== '等待开始巡检' &&
      this.status !== '已定位 · 点击绿色区域导航或开始巡检';
  }

  private pressEffect(pressed: boolean): hdsEffect.HdsEffectBuilder {
    return new hdsEffect.HdsEffectBuilder()
      .pressShadow(pressed ? hdsEffect.PressShadowType.BLEND_WHITE : hdsEffect.PressShadowType.NONE)
      .pointLight({
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: { color: '#FFFFFF', intensity: pressed ? 7 : 0, height: 100 }
      });
  }

  @Builder
  private CameraPreview(source: string) {
    if (source === this.cameraSource) {
      MapCameraPreview({ source: source, frame: $cameraFrame, connected: this.connected,
        live: this.connected && this.cameraStatus === 'live', fps: this.previewFps,
        lidarReady: this.lidarReady, frontMm: this.frontMm, leftMm: this.leftMm, rightMm: this.rightMm,
        people: this.people, captureBusy: this.captureBusy, onCapture: this.onCapture })
    } else {
      MapCameraPreview({ source: source, frame: $secondaryCameraFrame, connected: this.connected,
        live: this.connected && (source === 'astra' ? this.astraReady : this.orangePiReady),
        fps: this.secondaryPreviewFps, lidarReady: this.lidarReady,
        frontMm: this.frontMm, leftMm: this.leftMm, rightMm: this.rightMm,
        people: this.people, captureBusy: this.captureBusy, onCapture: this.onCapture })
    }
  }

  private activityPath(): string {
    const ringPath = (ring: MapPoint[]): string => {
      return ring.map((point: MapPoint, index: number) => {
        const imagePoint = RoomMap.toImage(point);
        const x = this.getUIContext().vp2px(imagePoint.x * this.imageWidth());
        const y = this.getUIContext().vp2px(imagePoint.y * this.imageHeight());
        return (index === 0 ? 'M ' : 'L ') + x.toFixed(2) + ' ' + y.toFixed(2);
      }).join(' ') + ' Z';
    };
    return [ringPath(RoomMap.outer)].concat(RoomMap.holes.map(ringPath)).join(' ');
  }

  private routePath(points: MapPoint[] = this.path): string {
    if (points.length < 2 || this.imageWidth() <= 0) { return ''; }
    return points.map((point: MapPoint, index: number) => {
      const imagePoint = RoomMap.toImage(point);
      const x = this.getUIContext().vp2px(imagePoint.x * this.imageWidth());
      const y = this.getUIContext().vp2px(imagePoint.y * this.imageHeight());
      return (index === 0 ? 'M ' : 'L ') + x.toFixed(2) + ' ' + y.toFixed(2);
    }).join(' ');
  }

  private obstacleRect(box: MapObstacle, index: number): ObstacleRect {
    const imgW = this.imageWidth();
    const imgH = this.imageHeight();
    const topLeft = RoomMap.toImage({ x: box.minX, y: box.maxY });
    const bottomRight = RoomMap.toImage({ x: box.maxX, y: box.minY });
    const rawW = (bottomRight.x - topLeft.x) * imgW;
    const rawH = (bottomRight.y - topLeft.y) * imgH;
    const centerX = (topLeft.x + bottomRight.x) / 2 * imgW;
    const centerY = (topLeft.y + bottomRight.y) / 2 * imgH;
    const width = Math.max(10, Math.min(imgW, rawW));
    const height = Math.max(10, Math.min(imgH, rawH));
    const left = Math.max(0, Math.min(imgW - width, centerX - width / 2));
    const top = Math.max(0, Math.min(imgH - height, centerY - height / 2));
    return { key: `${index}-${box.minX}-${box.minY}-${box.maxX}-${box.maxY}-${imgW}-${imgH}`,
      left: left, top: top, width: width, height: height };
  }

  private carArrowPath(): string {
    const p = (value: number): string => this.getUIContext().vp2px(value).toFixed(2);
    return `M ${p(9)} ${p(1.5)} L ${p(15.5)} ${p(15.5)} L ${p(9)} ${p(12)} L ${p(2.5)} ${p(15.5)} Z`;
  }

  private miniCarArrowPath(): string {
    const p = (value: number): string => this.getUIContext().vp2px(value).toFixed(2);
    return `M ${p(7.5)} ${p(1.2)} L ${p(13)} ${p(13)} L ${p(7.5)} ${p(10)} L ${p(2)} ${p(13)} Z`;
  }

  @Builder
  private MapView() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.imageWidth() > 0 && this.imageHeight() > 0) {
        Image($r('app.media.floor_plan')).objectFit(ImageFit.Fill).draggable(false)
          .width(this.imageWidth()).height(this.imageHeight())
          .position({ x: this.left(), y: this.top() }).hitTestBehavior(HitTestMode.None)
        Path({ width: this.imageWidth(), height: this.imageHeight(), commands: this.activityCommands })
          .fill('#3748EAB0').stroke('#64F2BB').strokeWidth(1.5)
          .position({ x: this.left(), y: this.top() }).hitTestBehavior(HitTestMode.None)
      }
      if (this.imageWidth() > 0 && this.imageHeight() > 0 && this.path.length >= 2) {
        Path({ width: this.imageWidth(), height: this.imageHeight(), commands: this.routeCommands })
          .fill(Color.Transparent)
          .stroke('#5538BDF8')
          .strokeWidth(6)
          .strokeLineCap(LineCapStyle.Round)
          .strokeLineJoin(LineJoinStyle.Round)
          .position({ x: this.left(), y: this.top() })
          .hitTestBehavior(HitTestMode.None)
        Path({ width: this.imageWidth(), height: this.imageHeight(), commands: this.routeCommands })
          .fill(Color.Transparent)
          .stroke('#38BDF8')
          .strokeWidth(2.6)
          .strokeLineCap(LineCapStyle.Round)
          .strokeLineJoin(LineJoinStyle.Round)
          .position({ x: this.left(), y: this.top() })
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.imageWidth() > 0 && this.imageHeight() > 0 && this.obstacleRects.length > 0) {
        ForEach(this.obstacleRects, (rect: ObstacleRect) => {
          Stack() {}
            .width(rect.width)
            .height(rect.height)
            .backgroundColor('#4DFF3B30')
            .border({ width: 1.8, color: '#FF3B30' })
            .borderRadius(3)
            .position({
              x: this.left() + rect.left,
              y: this.top() + rect.top
            })
            .hitTestBehavior(HitTestMode.None)
        }, (rect: ObstacleRect) => rect.key)
      }
      if (this.imageWidth() > 0 && this.imageHeight() > 0 && this.goal !== null) {
        Stack({ alignContent: Alignment.Center }) {
          Stack() {}
            .width(6).height(6).borderRadius(3)
            .backgroundColor('#FFB22E')
            .border({ width: 1, color: Color.White })
        }
        .width(14).height(14).borderRadius(7)
        .backgroundColor('#44FFB22E')
        .border({ width: 1.5, color: '#FFB22E' })
        .position({ x: this.left() + RoomMap.toImage(this.goal).x * this.imageWidth() - 7,
          y: this.top() + RoomMap.toImage(this.goal).y * this.imageHeight() - 7 })
        .hitTestBehavior(HitTestMode.None)
      }
      if (this.imageWidth() > 0 && this.imageHeight() > 0 && this.pose !== null) {
        Stack({ alignContent: Alignment.Center }) {
          Path({ width: 18, height: 18, commands: this.carArrowPath() })
            .fill('#1677FF')
            .stroke(Color.White)
            .strokeWidth(1.6)
            .strokeLineJoin(LineJoinStyle.Round)
            .width(18).height(18)
        }
        .width(18).height(18)
        .rotate({ angle: 90 - this.pose.yaw * 180 / Math.PI })
        .position({ x: this.left() + RoomMap.toImage(this.pose).x * this.imageWidth() - 9,
          y: this.top() + RoomMap.toImage(this.pose).y * this.imageHeight() - 9 })
        .hitTestBehavior(HitTestMode.None)
      }
      if (this.imageWidth() > 0 && this.imageHeight() > 0) {
        ForEach(this.positionedPeople, (person: PhonePersonBox) => {
          if (person.position !== undefined) {
            this.PersonMarker(person.position, person.confidence)
          }
        }, (person: PhonePersonBox, index: number) =>
          `${index}:${person.position?.x}:${person.position?.y}:${person.confidence}`)
      }
    }
    .width('100%').height('100%').backgroundColor('#141E25').clip(true)
    .onAreaChange((_old: Area, area: Area) => {
      const w: number = Number(area.width);
      const h: number = Number(area.height);
      if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0 &&
        (Math.abs(w - this.viewWidth) > 0.5 || Math.abs(h - this.viewHeight) > 0.5)) {
        this.viewWidth = w;
        this.viewHeight = h;
        this.recomputeLayout();
      }
    })
    .gesture(TapGesture().onAction((event: GestureEvent) => {
      if (event.fingerList.length > 0) { this.select(event.fingerList[0].localX, event.fingerList[0].localY); }
    }))
    .accessibilityText(this.readOnly ? '小车定位地图' : '室内总控地图')
    .accessibilityDescription(this.pickingLocation ? '点击地图选择小车的大致位置' :
      (this.readOnly ? '蓝色箭头表示当前定位及朝向' :
        '显示小车位置、障碍物、路线与人员估计位置，点击绿色理论可活动区域发起导航'))
  }

  @Builder
  private PersonMarker(point: MapPoint, confidence: number) {
    Row({ space: 4 }) {
      Stack() {}.width(9).height(9).borderRadius(5).backgroundColor('#FFB22E')
        .border({ width: 1, color: Color.White })
      Text(`人员 ${Math.round(confidence * 100)}%`).fontSize(10).fontColor(Color.White).maxLines(1)
    }
    .height(19).padding({ left: 2, right: 6 }).backgroundColor('#E60B1622').borderRadius(8)
    .position({ x: this.left() + RoomMap.toImage(point).x * this.imageWidth() - 6,
      y: this.top() + RoomMap.toImage(point).y * this.imageHeight() - 9.5 })
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private LegendPoseItem(compact: boolean) {
    Row({ space: compact ? 4 : 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Path({ width: 15, height: 15, commands: this.miniCarArrowPath() })
          .fill('#1677FF')
          .stroke(Color.White)
          .strokeWidth(1.3)
          .strokeLineJoin(LineJoinStyle.Round)
          .width(15).height(15)
      }.width(compact ? 13 : 16).height(compact ? 13 : 16)
      Text('当前位置')
        .fontSize(compact ? 10.5 : 13).fontWeight(FontWeight.Medium).fontColor('#E6F0F8').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LegendGoalItem(compact: boolean) {
    Row({ space: compact ? 4 : 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack({ alignContent: Alignment.Center }) {
          Stack() {}
            .width(compact ? 4 : 5).height(compact ? 4 : 5).borderRadius(compact ? 2 : 2.5)
            .backgroundColor('#FFB22E')
            .border({ width: 0.9, color: Color.White })
        }
        .width(compact ? 11 : 13).height(compact ? 11 : 13).borderRadius(compact ? 5.5 : 6.5)
        .backgroundColor('#44FFB22E')
        .border({ width: 1.4, color: '#FFB22E' })
      }.width(compact ? 13 : 16).height(compact ? 13 : 16)
      Text(compact ? '目标' : '目标/巡检点')
        .fontSize(compact ? 10.5 : 13).fontWeight(FontWeight.Medium).fontColor('#E6F0F8').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LegendActivityItem(compact: boolean) {
    Row({ space: compact ? 4 : 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack() {}.width(compact ? 10 : 12).height(compact ? 10 : 12).backgroundColor('#3748EAB0')
          .border({ width: 1.4, color: '#64F2BB' }).borderRadius(2.5)
      }.width(compact ? 13 : 16).height(compact ? 13 : 16)
      Text(compact ? '活动区' : '可活动区域')
        .fontSize(compact ? 10.5 : 13).fontWeight(FontWeight.Medium).fontColor('#E6F0F8').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LegendObstacleItem(compact: boolean) {
    Row({ space: compact ? 4 : 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack() {}.width(compact ? 10 : 12).height(compact ? 10 : 12).backgroundColor('#4DFF3B30')
          .border({ width: 1.4, color: '#FF3B30' }).borderRadius(2.5)
      }.width(compact ? 13 : 16).height(compact ? 13 : 16)
      Text('障碍物')
        .fontSize(compact ? 10.5 : 13).fontWeight(FontWeight.Medium).fontColor('#E6F0F8').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LegendRouteItem(compact: boolean) {
    Row({ space: compact ? 4 : 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack() {}.width(compact ? 12 : 14).height(compact ? 3 : 4).backgroundColor('#38BDF8').borderRadius(2)
      }.width(compact ? 13 : 16).height(compact ? 13 : 16)
      Text('路线')
        .fontSize(compact ? 10.5 : 13).fontWeight(FontWeight.Medium).fontColor('#E6F0F8').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  /** Sits inside the map's dead top-right dark quadrant so zero room/activity area is covered. */
  @Builder
  private InMapLegend() {
    Column({ space: this.isCompactLegend() ? 5 : 8 }) {
      if (!this.isCompactLegend()) {
        Text('图例')
          .fontSize(12).fontWeight(FontWeight.Bold).fontColor('#94A9B8')
      }
      Row({ space: this.isCompactLegend() ? 10 : 14 }) {
        this.LegendPoseItem(this.isCompactLegend())
        this.LegendGoalItem(this.isCompactLegend())
      }
      Row({ space: this.isCompactLegend() ? 10 : 14 }) {
        this.LegendActivityItem(this.isCompactLegend())
        this.LegendObstacleItem(this.isCompactLegend())
      }
      this.LegendRouteItem(this.isCompactLegend())
    }
    .alignItems(HorizontalAlign.Start)
    .padding(this.isCompactLegend() ? { left: 9, right: 9, top: 7, bottom: 7 } : { left: 14, right: 14, top: 11, bottom: 11 })
    .backgroundColor('#CC0B1622')
    .borderRadius(this.isCompactLegend() ? 12 : 14)
    .border({ width: 0.8, color: '#38FFFFFF' })
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private LandscapeTopActions() {
    Row({ space: 6 }) {
      Row({ space: 5 }) {
        Text('●').fontSize(8).fontColor(this.connected ? '#48EAB0' : '#FF6259')
        if (!this.isShortLandscape()) {
          Text(this.connected ? '已连接' : '未连接')
            .fontSize(11).fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(1)
        }
        SymbolGlyph($r('sys.symbol.connection')).fontSize(15).fontColor([Color.White])
      }
      .height(36).padding({ left: 11, right: 11 })
      .backgroundColor(this.connected ? '#99123B29' : '#99471E20').borderRadius(18)
      .border({ width: 0.8, color: this.connected ? '#6648EAB0' : '#66FF6259' })
      .scale({ x: this.connPressed ? 0.95 : 1, y: this.connPressed ? 0.95 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .visualEffect(this.pressEffect(this.connPressed).buildEffect())
      .accessibilityGroup(true)
      .accessibilityText(this.connected ? '小车已连接，点击打开连接设置' : '小车未连接，点击打开连接设置')
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) { this.connPressed = true; }
        if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.connPressed = false; }
      })
      .onClick(() => { Haptics.hard(); this.onOpenConnection(); })

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.picture')).fontSize(17).fontColor([Color.White])
      }
      .width(36).height(36)
      .backgroundColor('#CC0B1622')
      .border({ width: 0.8, color: '#38FFFFFF' })
      .scale({ x: this.galleryPressed ? 0.94 : 1, y: this.galleryPressed ? 0.94 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .visualEffect(this.pressEffect(this.galleryPressed).buildEffect())
      .accessibilityText('打开图库')
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) { this.galleryPressed = true; }
        if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.galleryPressed = false; }
      })
      .onClick(() => { Haptics.hard(); this.onOpenGallery(); })
    }
    .alignItems(VerticalAlign.Center)
    .hitTestBehavior(HitTestMode.Block)
  }

  private idleActionBg(): ResourceColor {
    return this.landscape ? '#24FFFFFF' : $r('app.color.input_background');
  }

  private idleActionBorder(): ResourceColor {
    return this.landscape ? '#38FFFFFF' : $r('app.color.control_border');
  }

  private idleActionFg(): ResourceColor {
    return this.landscape ? Color.White : $r('app.color.text_primary');
  }

  @Builder
  private PatrolToggleButton(label: string, height: number, fontSize: number) {
    Button() {
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(14)
          .fontColor([this.patrolRunning ? Color.White : this.idleActionFg()])
        Text(label)
          .fontSize(fontSize).fontWeight(FontWeight.Medium).maxLines(1)
          .fontColor(this.patrolRunning ? Color.White : this.idleActionFg())
      }.justifyContent(FlexAlign.Center)
    }
    .width('100%').height(height).padding({ left: 8, right: 8 }).borderRadius(11)
    .backgroundColor(this.patrolRunning ? '#D9C47F0E' : this.idleActionBg())
    .border({ width: this.patrolRunning ? 1 : (this.landscape ? 0.8 : 1),
      color: this.patrolRunning ? '#FFFFB22E' : this.idleActionBorder() })
    .enabled(!this.busy && (this.patrolRunning || this.canStartPatrol))
    .opacity(!this.patrolRunning && (this.busy || !this.canStartPatrol) ? 0.45 : 1)
    .scale({ x: this.patrolPressed ? 0.96 : 1, y: this.patrolPressed ? 0.96 : 1 })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .visualEffect(this.pressEffect(this.patrolPressed).buildEffect())
    .accessibilityText(this.patrolRunning ? '停止巡检' : '开始巡检')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.patrolPressed = true; }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.patrolPressed = false; }
    })
    .onClick(() => this.onTogglePatrol())
  }

  @Builder
  private VoiceToggleButton(label: string, height: number, fontSize: number) {
    Button() {
      Row({ space: 5 }) {
        SymbolGlyph(this.voiceActive && !this.voiceListening ? $r('sys.symbol.mic_slash') : $r('sys.symbol.mic'))
          .fontSize(14)
          .fontColor([this.voiceActive || this.voiceListening ? Color.White : this.idleActionFg()])
        Text(label)
          .fontSize(fontSize).fontWeight(FontWeight.Medium).maxLines(1)
          .fontColor(this.voiceActive || this.voiceListening ? Color.White : this.idleActionFg())
      }.justifyContent(FlexAlign.Center)
    }
    .width('100%').height(height).padding({ left: 8, right: 8 }).borderRadius(11)
    .backgroundColor(this.voiceActive || this.voiceListening ? '#CC0E7E96' : this.idleActionBg())
    .border({ width: this.voiceActive || this.voiceListening ? 1 : (this.landscape ? 0.8 : 1),
      color: this.voiceActive || this.voiceListening ? '#881AD0F1' : this.idleActionBorder() })
    .scale({ x: this.voicePressed ? 0.96 : 1, y: this.voicePressed ? 0.96 : 1 })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .visualEffect(this.pressEffect(this.voicePressed).buildEffect())
    .accessibilityText(this.voiceActive ? '收起语音控制' : '打开语音控制')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.voicePressed = true; }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.voicePressed = false; }
    })
    .onClick(() => { Haptics.hard(); this.onToggleVoice(); })
  }

  @Builder
  private DriveEntryButton(label: string, height: number, fontSize: number) {
    Button() {
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.car'))
          .fontSize(14)
          .fontColor([this.idleActionFg()])
        Text(label)
          .fontSize(fontSize).fontWeight(FontWeight.Medium).maxLines(1)
          .fontColor(this.idleActionFg())
      }.justifyContent(FlexAlign.Center)
    }
    .width('100%').height(height).padding({ left: 8, right: 8 }).borderRadius(11)
    .backgroundColor(this.idleActionBg())
    .border({ width: this.landscape ? 0.8 : 1, color: this.idleActionBorder() })
    .scale({ x: this.drivePressed ? 0.96 : 1, y: this.drivePressed ? 0.96 : 1 })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .visualEffect(this.pressEffect(this.drivePressed).buildEffect())
    .accessibilityText('进入手动驾驶页面')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.drivePressed = true; }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.drivePressed = false; }
    })
    .onClick(() => { this.onOpenDrive(); })
  }

  @Builder
  private EmergencyStopButton(height: number, fontSize: number, bgColor: ResourceColor, radius: number) {
    Button('停车 · 急停')
      .width('100%').height(height).fontSize(fontSize).fontWeight(FontWeight.Bold)
      .backgroundColor(bgColor).fontColor(Color.White).borderRadius(radius)
      .scale({ x: this.stopPressed ? 0.97 : 1, y: this.stopPressed ? 0.97 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .visualEffect(this.pressEffect(this.stopPressed).buildEffect())
      .accessibilityText('停车急停')
      .accessibilityDescription('立即停止小车移动与自动任务')
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) { this.stopPressed = true; }
        if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.stopPressed = false; }
      })
      .onClick(() => { Haptics.hard(); this.onStop(); })
  }

  @Builder
  private LandscapeControlDock() {
    if (this.isShortLandscape()) {
      Scroll() {
        Column({ space: 7 }) {
          Row({ space: 6 }) {
            Text('●').fontSize(9).fontColor(this.running ? '#48EAB0' : (this.busy ? '#FFB22E' : '#8C9CA8'))
            Text(this.stateText())
              .fontSize(12).fontWeight(FontWeight.Medium).fontColor(Color.White)
              .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%').alignItems(VerticalAlign.Center)

          if (this.lastDetection.length > 0 || this.detectionStatus.length > 0) {
            Text(this.lastDetection.length > 0 ? this.lastDetection : this.detectionStatus)
              .fontSize(10).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontColor(this.lastDetection.length > 0 ? '#FFB22E' : '#B8C8D2').width('100%')
          }

          Row({ space: 6 }) {
            Text(`速度 ${this.speed}`).fontSize(11).fontWeight(FontWeight.Medium)
              .fontColor(Color.White).width(50).maxLines(1)
            Slider({ value: this.speed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
              .layoutWeight(1).height(22).trackThickness(4).blockSize({ width: 13, height: 13 })
              .selectedColor('#48EAB0')
              .trackColor('#44FFFFFF')
              .enabled(!this.patrolRunning)
              .accessibilityText(`导航速度 ${this.speed}`)
              .onChange((value: number) => {
                if (Date.now() - this.lastSliderVibration > 80) {
                  Haptics.soft();
                  this.lastSliderVibration = Date.now();
                }
                this.onSpeed(value);
              })
          }.width('100%').alignItems(VerticalAlign.Center)
            .opacity(this.patrolRunning ? 0.45 : 1)

          Row({ space: 6 }) {
            Stack() { this.PatrolToggleButton(this.patrolRunning ? '停止' : '巡检', 34, 11) }.layoutWeight(1)
            Stack() { this.VoiceToggleButton('语音', 34, 11) }.layoutWeight(1)
            Stack() { this.DriveEntryButton('驾驶', 34, 11) }.layoutWeight(1)
          }.width('100%')

          this.EmergencyStopButton(38, 13, '#E6D94040', 11)
        }
        .width('100%')
        .padding(10)
      }
      .width('100%').height('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .backgroundColor('#CC0B1622')
      .borderRadius(14)
      .border({ width: 0.5, color: '#33FFFFFF' })
    } else {
      Column() {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text('●').fontSize(9).fontColor(this.running ? '#48EAB0' : (this.busy ? '#FFB22E' : '#8C9CA8'))
            Text(this.stateText())
              .fontSize(13).fontWeight(FontWeight.Medium).fontColor(Color.White)
              .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%').alignItems(VerticalAlign.Center)

          if (this.lastDetection.length > 0 || this.detectionStatus.length > 0) {
            Text(this.lastDetection.length > 0 ? this.lastDetection : this.detectionStatus)
              .fontSize(11).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontColor(this.lastDetection.length > 0 ? '#FFB22E' : '#B8C8D2').width('100%')
          } else {
            Text(this.connected ? '点击右侧绿色区域即可导航' : '点击右上角连接小车开始控制')
              .fontSize(11).fontColor('#94A9B8').width('100%').maxLines(1)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)

        Row({ space: 6 }) {
          Text(`速度 ${this.speed}`).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor(Color.White).width(54).maxLines(1)
          Slider({ value: this.speed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
            .layoutWeight(1).height(28).trackThickness(4).blockSize({ width: 14, height: 14 })
            .selectedColor('#48EAB0')
            .trackColor('#44FFFFFF')
            .enabled(!this.patrolRunning)
            .accessibilityText(`导航速度 ${this.speed}`)
            .onChange((value: number) => {
              if (Date.now() - this.lastSliderVibration > 80) {
                Haptics.soft();
                this.lastSliderVibration = Date.now();
              }
              this.onSpeed(value);
            })
        }.width('100%').alignItems(VerticalAlign.Center)
          .opacity(this.patrolRunning ? 0.45 : 1)

        Column({ space: 8 }) {
          Row({ space: 6 }) {
            Stack() { this.PatrolToggleButton(this.patrolRunning ? '停止' : '巡检', 38, 12) }.layoutWeight(1)
            Stack() { this.VoiceToggleButton('语音', 38, 12) }.layoutWeight(1)
            Stack() { this.DriveEntryButton('驾驶', 38, 12) }.layoutWeight(1)
          }.width('100%')

          this.EmergencyStopButton(42, 13, '#E6D94040', 11)
        }.width('100%')
      }
      .width('100%').height('100%')
      .padding(12)
      .justifyContent(FlexAlign.SpaceBetween)
      .backgroundColor('#CC0B1622')
      .borderRadius(14)
      .border({ width: 0.5, color: '#33FFFFFF' })
    }
  }

  @Builder
  private PortraitControls() {
    Column({ space: 7 }) {
      if (this.showPortraitStatusBanner()) {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text('●').fontSize(9).fontColor(this.running ? '#48EAB0' : (this.busy ? '#FFB22E' : '#8C9CA8'))
            Text(this.stateText()).fontSize(13).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%').alignItems(VerticalAlign.Center)

          if (this.lastDetection.length > 0 || this.detectionStatus.length > 0) {
            Text(this.lastDetection.length > 0 ? this.lastDetection : this.detectionStatus)
              .fontSize(11).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontColor(this.lastDetection.length > 0 ? '#FFB22E' : $r('app.color.text_secondary'))
              .width('100%')
          }
        }
        .width('100%').padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor($r('app.color.panel_background')).borderRadius(14)
        .border({ width: 1, color: $r('app.color.control_border') })
      }

      Row({ space: 8 }) {
        Text(`速度 ${this.speed}`).width(58).fontSize(12).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_control'))
        Slider({ value: this.speed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
          .layoutWeight(1)
          .selectedColor($r('app.color.accent_green'))
          .enabled(!this.patrolRunning)
          .accessibilityText(`导航速度 ${this.speed}`)
          .onChange((value: number) => {
            if (Date.now() - this.lastSliderVibration > 80) {
              Haptics.soft();
              this.lastSliderVibration = Date.now();
            }
            this.onSpeed(value);
          })
      }
      .width('100%').height(38).padding({ left: 10, right: 10 })
      .backgroundColor($r('app.color.panel_background')).borderRadius(12)
      .border({ width: 1, color: $r('app.color.control_border') })
      .opacity(this.patrolRunning ? 0.55 : 1)

      Row({ space: 8 }) {
        Stack() { this.PatrolToggleButton(this.patrolRunning ? '停止巡检' : '开始巡检', 40, 12) }.layoutWeight(1)
        Stack() { this.VoiceToggleButton(this.voiceActive ? '收起语音' : '语音控制', 40, 12) }.layoutWeight(1)
        Stack() { this.DriveEntryButton('手动驾驶', 40, 12) }.layoutWeight(1)
      }.width('100%')

      this.EmergencyStopButton(44, 14, $r('app.color.danger'), 13)
    }.width('100%')
  }

  build() {
    if (this.landscape) {
      Row({ space: 8 }) {
        // Left column: dual 16:9 cameras + full-height control dock
        Column({ space: 8 }) {
          if (this.isShortLandscape()) {
            Row({ space: 6 }) {
              Stack() { this.CameraPreview('orange_pi') }
                .layoutWeight(1).height('100%').borderRadius(12).clip(true)
                .border({ width: 0.5, color: '#26FFFFFF' })
              Stack() { this.CameraPreview('astra') }
                .layoutWeight(1).height('100%').borderRadius(12).clip(true)
                .border({ width: 0.5, color: '#26FFFFFF' })
            }.width('100%').height(this.landscapeTileHeight())
          } else {
            Stack() { this.CameraPreview('orange_pi') }
              .width('100%').height(this.landscapeTileHeight()).borderRadius(14).clip(true)
              .border({ width: 0.5, color: '#26FFFFFF' })
            Stack() { this.CameraPreview('astra') }
              .width('100%').height(this.landscapeTileHeight()).borderRadius(14).clip(true)
              .border({ width: 0.5, color: '#26FFFFFF' })
          }
          Column() {
            this.LandscapeControlDock()
          }.width('100%').layoutWeight(1)
        }.width(this.landscapeLeftWidth()).height('100%')

        // Right column: full-height map with connection/gallery actions + legend tucked into top-right corner
        Stack({ alignContent: Alignment.TopEnd }) {
          this.MapView()
          Column({ space: 8 }) {
            this.LandscapeTopActions()
            if (this.imageWidth() > 0) {
              this.InMapLegend()
            }
          }
          .alignItems(HorizontalAlign.End)
          .margin({ top: 10, right: 10 })
          .hitTestBehavior(HitTestMode.Transparent)
        }
        .layoutWeight(1).height('100%')
        .backgroundColor('#141E25')
        .borderRadius(14).clip(true)
        .border({ width: 0.5, color: '#33FFFFFF' })
      }
      .width('100%').height('100%')
      .onAreaChange((_old: Area, area: Area) => {
        const w: number = Number(area.width);
        const h: number = Number(area.height);
        if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0) {
          this.landscapeWidth = w;
          this.landscapeHeight = h;
        }
      })
    } else if (this.readOnly) {
      Stack() { this.MapView() }
        .width('100%').height('100%')
    } else {
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Stack() { this.CameraPreview('orange_pi') }
            .layoutWeight(1).height('100%').borderRadius(14).clip(true)
            .border({ width: 0.5, color: $r('app.color.control_border') })
          Stack() { this.CameraPreview('astra') }
            .layoutWeight(1).height('100%').borderRadius(14).clip(true)
            .border({ width: 0.5, color: $r('app.color.control_border') })
        }.width('100%').height(this.portraitCameraHeight())

        Stack({ alignContent: Alignment.TopEnd }) {
          this.MapView()
          if (this.imageWidth() > 0) {
            Column() {
              this.InMapLegend()
            }
            .margin({ top: 10, right: 10 })
            .hitTestBehavior(HitTestMode.None)
          }
        }
        .width('100%').layoutWeight(1)
        .backgroundColor('#141E25')
        .borderRadius(16).clip(true)
        .border({ width: 0.5, color: $r('app.color.control_border') })

        this.PortraitControls()
      }
      .width('100%').height('100%')
      .onAreaChange((_old: Area, area: Area) => {
        const w: number = Number(area.width);
        if (Number.isFinite(w) && w > 0 && Math.abs(w - this.portraitWidth) > 0.5) {
          this.portraitWidth = w;
        }
      })
    }
  }
}
