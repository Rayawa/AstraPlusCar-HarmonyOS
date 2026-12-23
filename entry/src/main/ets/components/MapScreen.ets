import { image } from '@kit.ImageKit';
import { hdsEffect } from '@kit.UIDesignKit';
import { MapObstacle, MapPoint, MapPose } from '../services/PhoneApi';
import { HudLayoutMode, LegendLayoutMode, MapLayout, MapLayoutResult, OverlayMetrics } from '../services/MapLayout';
import { RoomMap } from '../services/RoomMap';
import { Haptics } from '../services/Haptics';
import { RadarWarningHud } from './RadarWarningHud';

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
  @State private camWidth: number = 320;
  @State private camHeight: number = 180;

  private label(): string { return this.source === 'astra' ? 'Astra Plus' : 'Orange Pi'; }

  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      if (this.frame !== undefined && this.live) {
        Image(this.frame).width('100%').height('100%').objectFit(ImageFit.Cover)
          .draggable(false).hitTestBehavior(HitTestMode.None)
      } else {
        Column({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.camera_slash')).fontSize(28).fontColor(['#8C9CA8'])
          Text(!this.connected ? '连接小车后显示实时画面' :
            (this.live ? '等待实时画面' : '摄像头暂不可用'))
            .fontSize(11).fontColor('#A5B4C1')
        }.width('100%').height('100%').justifyContent(FlexAlign.Center)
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
      Text(this.label() + ' · ' + this.fps.toFixed(0) + ' FPS')
        .fontSize(10).fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(1)
        .padding({ left: 8, right: 8, top: 5, bottom: 5 }).backgroundColor('#990B1622')
        .borderRadius(10).border({ width: 0.5, color: '#33FFFFFF' })
        .margin({ left: 8, bottom: 8 })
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

/** Embeddable map navigation view shared by portrait HdsTabs and landscape unified HUD. */
@Component
export struct MapScreen {
  @Prop @Watch('recomputeLayout') landscape: boolean = false;
  @Prop readOnly: boolean = false;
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
  @Link cameraFrame: image.PixelMap | undefined;
  @Link secondaryCameraFrame: image.PixelMap | undefined;
  onTarget: (goal: MapPoint) => void = () => {};
  onInvalidTarget: () => void = () => {};
  onSpeed: (speed: number) => void = () => {};
  onCameraSwitch: () => void = () => {};
  onStop: () => void = () => {};
  @State private viewWidth: number = 0;
  @State private viewHeight: number = 0;
  @State private landscapeWidth: number = 0;
  @State private landscapeHeight: number = 0;
  @State private stopPressed: boolean = false;
  @State private layout: MapLayoutResult = MapLayout.empty();
  @State private activityCommands: string = '';
  @State private routeCommands: string = '';
  @State private obstacleRects: ObstacleRect[] = [];
  private cardHudHeight: number = MapLayout.DEFAULT_METRICS.cardHudHeight;
  private barHudHeight: number = MapLayout.DEFAULT_METRICS.barHudHeight;
  private horizLegendWidth: number = MapLayout.DEFAULT_METRICS.horizLegendWidth;
  private horizLegendHeight: number = MapLayout.DEFAULT_METRICS.horizLegendHeight;
  private vertLegendWidth: number = MapLayout.DEFAULT_METRICS.vertLegendWidth;
  private vertLegendHeight: number = MapLayout.DEFAULT_METRICS.vertLegendHeight;
  private lastSliderVibration: number = 0;

  private landscapeCameraWidth(): number {
    if (this.landscapeWidth <= 0 || this.landscapeHeight <= 0) { return 336; }
    const tileHeight = (this.landscapeHeight - 6) / 2;
    const ideal = tileHeight * 16 / 9;
    return Math.round(Math.min(this.landscapeWidth * 0.42, Math.max(250, ideal * 1.08)));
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
    if (this.landscape) {
      const metrics: OverlayMetrics = {
        cardHudHeight: this.cardHudHeight,
        barHudHeight: this.barHudHeight,
        horizLegendWidth: this.horizLegendWidth,
        horizLegendHeight: this.horizLegendHeight,
        vertLegendWidth: this.vertLegendWidth,
        vertLegendHeight: this.vertLegendHeight
      };
      this.layout = MapLayout.solveLandscape(this.viewWidth, this.viewHeight, metrics);
    } else {
      this.layout = MapLayout.solvePortrait(this.viewWidth, this.viewHeight);
    }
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
    if ((this.readOnly && !this.pickingLocation) || this.busy || this.imageWidth() <= 0 || this.imageHeight() <= 0) { return; }
    if (this.landscape && (MapLayout.containsPoint(this.layout.hud, x, y) ||
      MapLayout.containsPoint(this.layout.legend, x, y))) {
      return;
    }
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
    return '已定位 · 点击绿色区域导航';
  }

  @Builder
  private CameraPreview(source: string) {
    if (source === this.cameraSource) {
      MapCameraPreview({ source: source, frame: $cameraFrame, connected: this.connected,
        live: this.connected && this.cameraStatus === 'live', fps: this.previewFps,
        lidarReady: this.lidarReady, frontMm: this.frontMm, leftMm: this.leftMm, rightMm: this.rightMm })
    } else {
      MapCameraPreview({ source: source, frame: $secondaryCameraFrame, connected: this.connected,
        live: this.connected && (source === 'astra' ? this.astraReady : this.orangePiReady),
        fps: this.secondaryPreviewFps, lidarReady: this.lidarReady,
        frontMm: this.frontMm, leftMm: this.leftMm, rightMm: this.rightMm })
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
    return `M ${p(6)} ${p(1)} L ${p(10.5)} ${p(10.5)} L ${p(6)} ${p(8)} L ${p(1.5)} ${p(10.5)} Z`;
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
    .accessibilityText(this.readOnly ? '小车定位地图' : '室内导航地图')
    .accessibilityDescription(this.pickingLocation ? '点击地图选择小车的大致位置' :
      (this.readOnly ? '蓝色箭头表示当前定位及朝向' :
      '点击绿色理论可活动区域设置目的地，蓝线是全局路线，黄色线是当前局部轨迹'))
  }

  @Builder
  private NavigationControls() {
    Column({ space: 7 }) {
      Row({ space: 8 }) {
        Row({ space: 4 }) {
          Stack() {}.width(10).height(10).backgroundColor('#3748EAB0')
            .border({ width: 1.2, color: '#64F2BB' }).borderRadius(2)
          Text('可活动区域')
            .fontSize(10).fontColor(this.landscape ? '#B8C8D2' : $r('app.color.text_secondary'))
        }
        Row({ space: 4 }) {
          Stack() {}.width(10).height(10).backgroundColor('#4DFF3B30')
            .border({ width: 1.2, color: '#FF3B30' }).borderRadius(2)
          Text('障碍物')
            .fontSize(10).fontColor(this.landscape ? '#B8C8D2' : $r('app.color.text_secondary'))
        }
        Row({ space: 4 }) {
          Stack() {}.width(12).height(3).backgroundColor('#38BDF8').borderRadius(2)
          Text('路线')
            .fontSize(10).fontColor(this.landscape ? '#B8C8D2' : $r('app.color.text_secondary'))
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      Row({ space: 8 }) {
        Text('●').fontSize(9).fontColor(this.running ? '#48EAB0' : (this.busy ? '#FFB22E' : '#8C9CA8'))
        Text(this.stateText()).fontSize(this.landscape ? 13 : 14).fontWeight(FontWeight.Medium)
          .fontColor(this.landscape ? Color.White : $r('app.color.text_primary'))
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.landscape) {
          Button('停车 · 急停').fontSize(12).fontWeight(FontWeight.Bold)
            .height(34).backgroundColor('#E6D94040').fontColor(Color.White).borderRadius(12)
            .scale({ x: this.stopPressed ? 0.96 : 1, y: this.stopPressed ? 0.96 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .visualEffect(new hdsEffect.HdsEffectBuilder()
              .pressShadow(this.stopPressed ? hdsEffect.PressShadowType.BLEND_WHITE : hdsEffect.PressShadowType.NONE)
              .pointLight({
                illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
                options: { color: '#FFFFFF', intensity: this.stopPressed ? 7 : 0, height: 100 }
              }).buildEffect())
            .accessibilityText('停车急停')
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.stopPressed = true; }
              if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.stopPressed = false; }
            })
            .onClick(() => { Haptics.hard(); this.onStop(); })
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      if (this.landscape) {
        Row({ space: 6 }) {
          Text(`速度 ${this.speed}`).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor(Color.White).width(56)
          Slider({ value: this.speed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
            .layoutWeight(1).height(26).trackThickness(4).blockSize({ width: 14, height: 14 })
            .selectedColor('#48EAB0')
            .trackColor('#44FFFFFF')
            .accessibilityText(`导航速度 ${this.speed}`)
            .onChange((value: number) => {
              if (Date.now() - this.lastSliderVibration > 80) {
                Haptics.soft();
                this.lastSliderVibration = Date.now();
              }
              this.onSpeed(value);
            })
        }.width('100%')
      }
    }.width('100%').padding({ left: 12, right: 12, top: 9, bottom: 9 })
      .backgroundColor(this.landscape ? '#CC0B1622' : $r('app.color.panel_background'))
      .borderRadius(16)
      .border({ width: 1, color: this.landscape ? '#33FFFFFF' : $r('app.color.control_border') })
  }

  @Builder
  private LegendPoseItem() {
    Row({ space: 5 }) {
      Stack({ alignContent: Alignment.Center }) {
        Path({ width: 12, height: 12, commands: this.miniCarArrowPath() })
          .fill('#1677FF')
          .stroke(Color.White)
          .strokeWidth(1.2)
          .strokeLineJoin(LineJoinStyle.Round)
          .width(12).height(12)
      }.width(14).height(14)
      Text('当前位置').fontSize(10).fontColor('#B8C8D2').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LegendGoalItem() {
    Row({ space: 5 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack({ alignContent: Alignment.Center }) {
          Stack() {}
            .width(5).height(5).borderRadius(2.5)
            .backgroundColor('#FFB22E')
            .border({ width: 0.8, color: Color.White })
        }
        .width(12).height(12).borderRadius(6)
        .backgroundColor('#44FFB22E')
        .border({ width: 1.2, color: '#FFB22E' })
      }.width(14).height(14)
      Text('终点').fontSize(10).fontColor('#B8C8D2').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LegendActivityItem() {
    Row({ space: 5 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack() {}.width(10).height(10).backgroundColor('#3748EAB0')
          .border({ width: 1.2, color: '#64F2BB' }).borderRadius(2)
      }.width(14).height(14)
      Text('可活动区域').fontSize(10).fontColor('#B8C8D2').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LegendObstacleItem() {
    Row({ space: 5 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack() {}.width(10).height(10).backgroundColor('#4DFF3B30')
          .border({ width: 1.2, color: '#FF3B30' }).borderRadius(2)
      }.width(14).height(14)
      Text('障碍物').fontSize(10).fontColor('#B8C8D2').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LegendRouteItem() {
    Row({ space: 5 }) {
      Stack({ alignContent: Alignment.Center }) {
        Stack() {}.width(12).height(3).backgroundColor('#38BDF8').borderRadius(2)
      }.width(14).height(14)
      Text('路线').fontSize(10).fontColor('#B8C8D2').maxLines(1)
    }.alignItems(VerticalAlign.Center)
  }

  @Builder
  private LandscapeLegend() {
    if (this.layout.legendMode === LegendLayoutMode.Horizontal) {
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        Row() { this.LegendPoseItem() }.margin({ right: 10, top: 2, bottom: 2 })
        Row() { this.LegendGoalItem() }.margin({ right: 10, top: 2, bottom: 2 })
        Row() { this.LegendActivityItem() }.margin({ right: 10, top: 2, bottom: 2 })
        Row() { this.LegendObstacleItem() }.margin({ right: 10, top: 2, bottom: 2 })
        Row() { this.LegendRouteItem() }.margin({ top: 2, bottom: 2 })
      }
      .constraintSize({ maxWidth: Math.max(120, this.viewWidth - 16) })
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .backgroundColor('#CC0B1622')
      .borderRadius(12)
      .border({ width: 1, color: '#33FFFFFF' })
      .position({ x: this.layout.legend.left, y: this.layout.legend.top })
      .onAreaChange((_old: Area, area: Area) => {
        const w: number = Number(area.width);
        const h: number = Number(area.height);
        if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0 &&
          (Math.abs(w - this.horizLegendWidth) > 2 || Math.abs(h - this.horizLegendHeight) > 2)) {
          this.horizLegendWidth = w;
          this.horizLegendHeight = h;
          this.recomputeLayout();
        }
      })
    } else {
      Column({ space: 8 }) {
        this.LegendPoseItem()
        this.LegendGoalItem()
        this.LegendActivityItem()
        this.LegendObstacleItem()
        this.LegendRouteItem()
      }
      .width(this.layout.legend.width)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 10, right: 10, top: 10, bottom: 10 })
      .backgroundColor('#CC0B1622')
      .borderRadius(12)
      .border({ width: 1, color: '#33FFFFFF' })
      .position({ x: this.layout.legend.left, y: this.layout.legend.top })
      .onAreaChange((_old: Area, area: Area) => {
        const w: number = Number(area.width);
        const h: number = Number(area.height);
        if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0 &&
          (Math.abs(w - this.vertLegendWidth) > 2 || Math.abs(h - this.vertLegendHeight) > 2)) {
          this.vertLegendWidth = w;
          this.vertLegendHeight = h;
          this.recomputeLayout();
        }
      })
    }
  }

  @Builder
  private LandscapeFloatingHud() {
    if (this.layout.hudMode === HudLayoutMode.Card) {
      Column({ space: 9 }) {
        Row({ space: 6 }) {
          Text('●').fontSize(9).fontColor(this.running ? '#48EAB0' : (this.busy ? '#FFB22E' : '#8C9CA8'))
          Text(this.stateText())
            .fontSize(12).fontWeight(FontWeight.Medium).fontColor(Color.White)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.width('100%').alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Text(`速度 ${this.speed}`).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor(Color.White).width(54).maxLines(1)
          Slider({ value: this.speed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
            .layoutWeight(1).height(24).trackThickness(4).blockSize({ width: 13, height: 13 })
            .selectedColor('#48EAB0')
            .trackColor('#44FFFFFF')
            .accessibilityText(`导航速度 ${this.speed}`)
            .onChange((value: number) => {
              if (Date.now() - this.lastSliderVibration > 80) {
                Haptics.soft();
                this.lastSliderVibration = Date.now();
              }
              this.onSpeed(value);
            })
        }.width('100%').alignItems(VerticalAlign.Center)

        Button('停车 · 急停').fontSize(13).fontWeight(FontWeight.Bold)
          .width('100%').height(36)
          .backgroundColor('#E6D94040').fontColor(Color.White).borderRadius(10)
          .scale({ x: this.stopPressed ? 0.96 : 1, y: this.stopPressed ? 0.96 : 1 })
          .animation({ duration: 120, curve: Curve.EaseOut })
          .visualEffect(new hdsEffect.HdsEffectBuilder()
            .pressShadow(this.stopPressed ? hdsEffect.PressShadowType.BLEND_WHITE : hdsEffect.PressShadowType.NONE)
            .pointLight({
              illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
              options: { color: '#FFFFFF', intensity: this.stopPressed ? 7 : 0, height: 100 }
            }).buildEffect())
          .accessibilityText('停车急停')
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) { this.stopPressed = true; }
            if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.stopPressed = false; }
          })
          .onClick(() => { Haptics.hard(); this.onStop(); })
      }
      .width(this.layout.hud.width)
      .padding(11)
      .backgroundColor('#CC0B1622')
      .borderRadius(14)
      .border({ width: 1, color: '#33FFFFFF' })
      .position({ x: this.layout.hud.left, y: this.layout.hud.top })
      .onAreaChange((_old: Area, area: Area) => {
        const h: number = Number(area.height);
        if (Number.isFinite(h) && h > 0 && Math.abs(h - this.cardHudHeight) > 2) {
          this.cardHudHeight = h;
          this.recomputeLayout();
        }
      })
    } else {
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Text('●').fontSize(9).fontColor(this.running ? '#48EAB0' : (this.busy ? '#FFB22E' : '#8C9CA8'))
          Text(this.stateText())
            .fontSize(12).fontWeight(FontWeight.Medium).fontColor(Color.White)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Button('停车 · 急停').fontSize(12).fontWeight(FontWeight.Bold)
            .height(34).backgroundColor('#E6D94040').fontColor(Color.White).borderRadius(10)
            .scale({ x: this.stopPressed ? 0.96 : 1, y: this.stopPressed ? 0.96 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .visualEffect(new hdsEffect.HdsEffectBuilder()
              .pressShadow(this.stopPressed ? hdsEffect.PressShadowType.BLEND_WHITE : hdsEffect.PressShadowType.NONE)
              .pointLight({
                illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
                options: { color: '#FFFFFF', intensity: this.stopPressed ? 7 : 0, height: 100 }
              }).buildEffect())
            .accessibilityText('停车急停')
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.stopPressed = true; }
              if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.stopPressed = false; }
            })
            .onClick(() => { Haptics.hard(); this.onStop(); })
        }.width('100%').alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Text(`速度 ${this.speed}`).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor(Color.White).width(54).maxLines(1)
          Slider({ value: this.speed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
            .layoutWeight(1).height(24).trackThickness(4).blockSize({ width: 13, height: 13 })
            .selectedColor('#48EAB0')
            .trackColor('#44FFFFFF')
            .accessibilityText(`导航速度 ${this.speed}`)
            .onChange((value: number) => {
              if (Date.now() - this.lastSliderVibration > 80) {
                Haptics.soft();
                this.lastSliderVibration = Date.now();
              }
              this.onSpeed(value);
            })
        }.width('100%').alignItems(VerticalAlign.Center)
      }
      .width(this.layout.hud.width)
      .padding({ left: 11, right: 11, top: 8, bottom: 8 })
      .backgroundColor('#CC0B1622')
      .borderRadius(14)
      .border({ width: 1, color: '#33FFFFFF' })
      .position({ x: this.layout.hud.left, y: this.layout.hud.top })
      .onAreaChange((_old: Area, area: Area) => {
        const h: number = Number(area.height);
        if (Number.isFinite(h) && h > 0 && Math.abs(h - this.barHudHeight) > 2) {
          this.barHudHeight = h;
          this.recomputeLayout();
        }
      })
    }
  }

  build() {
    if (this.landscape) {
      Row({ space: 8 }) {
        Column({ space: 6 }) {
          Stack() { this.CameraPreview('orange_pi') }
            .layoutWeight(1).width('100%').borderRadius(14).clip(true)
            .border({ width: 0.5, color: '#26FFFFFF' })
          Stack() { this.CameraPreview('astra') }
            .layoutWeight(1).width('100%').borderRadius(14).clip(true)
            .border({ width: 0.5, color: '#26FFFFFF' })
        }.width(this.landscapeCameraWidth()).height('100%')
        Stack({ alignContent: Alignment.TopStart }) {
          this.MapView()
          if (this.viewWidth > 0 && this.viewHeight > 0) {
            this.LandscapeLegend()
            this.LandscapeFloatingHud()
          }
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
    } else {
      Column({ space: 8 }) {
        Stack() { this.MapView() }
          .width('100%').layoutWeight(1)
          .borderRadius(18).clip(true)
          .border({ width: 0.5, color: $r('app.color.control_border') })
        if (!this.readOnly) { this.NavigationControls() }
      }.width('100%').height('100%')
    }
  }
}
