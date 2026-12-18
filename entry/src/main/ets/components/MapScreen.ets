import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { MapPoint, MapPose } from '../services/PhoneApi';
import { RoomMap } from '../services/RoomMap';

@Component
export struct MapScreen {
  @Prop landscape: boolean = false;
  @Prop connected: boolean = false;
  @Prop pose: MapPose | null = null;
  @Prop goal: MapPoint | null = null;
  @Prop running: boolean = false;
  @Prop busy: boolean = false;
  @Prop status: string = '';
  @Prop speed: number = 40;
  @Prop cameraLabel: string = 'Astra Plus';
  @Prop cameraStatus: string = 'waiting';
  @Prop previewFps: number = 0;
  @Link cameraFrame: image.PixelMap | undefined;
  onTarget: (goal: MapPoint) => void = () => {};
  onSpeed: (speed: number) => void = () => {};
  onCameraSwitch: () => void = () => {};
  onStop: () => void = () => {};
  onBack: () => void = () => {};
  onLeave: () => void = () => {};
  @State private viewWidth: number = 0;
  @State private viewHeight: number = 0;
  @State private safeTop: number = 0;
  @State private safeBottom: number = 0;
  @State private safeLeft: number = 0;
  @State private safeRight: number = 0;
  private mainWindow: window.Window | null = null;
  private disposed: boolean = false;
  private readonly avoidAreaChanged = (_area: window.AvoidAreaOptions): void => this.updateSafeArea();

  aboutToAppear(): void {
    this.disposed = false;
    window.getLastWindow(this.getUIContext().getHostContext() as common.UIAbilityContext)
      .then((main: window.Window) => {
        if (this.disposed) { return; }
        this.mainWindow = main;
        main.on('avoidAreaChange', this.avoidAreaChanged);
        this.updateSafeArea();
      }).catch(() => {});
  }

  aboutToDisappear(): void {
    this.disposed = true;
    if (this.mainWindow !== null) {
      try { this.mainWindow.off('avoidAreaChange', this.avoidAreaChanged); } catch (error) { /* Window closed. */ }
      this.mainWindow = null;
    }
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

  private imageWidth(): number {
    return Math.min(this.viewWidth, this.viewHeight * RoomMap.width / RoomMap.height);
  }

  private imageHeight(): number { return this.imageWidth() * RoomMap.height / RoomMap.width; }
  private left(): number { return (this.viewWidth - this.imageWidth()) / 2; }
  private top(): number { return (this.viewHeight - this.imageHeight()) / 2; }

  private select(x: number, y: number): void {
    if (this.busy || this.imageWidth() <= 0) { return; }
    const u = (x - this.left()) / this.imageWidth();
    const v = (y - this.top()) / this.imageHeight();
    if (u >= 0 && u <= 1 && v >= 0 && v <= 1) {
      this.onTarget(RoomMap.fromImage(u, v));
    }
  }

  private stateText(): string {
    if (this.status.length > 0) { return this.status; }
    if (!this.connected) { return '小车未连接'; }
    if (this.pose === null) { return '等待定位'; }
    return '已定位 · 点击地图导航';
  }

  @Builder
  private CameraPreview() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.cameraFrame !== undefined && this.cameraStatus === 'live') {
        Image(this.cameraFrame).width('100%').height('100%').objectFit(ImageFit.Contain)
      } else {
        Column({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.camera_slash')).fontSize(32).fontColor(['#8C9CA8'])
          Text(this.connected ? '摄像头暂不可用' : '连接小车后显示实时画面')
            .fontSize(12).fontColor('#A5B4C1')
        }.width('100%').height('100%').justifyContent(FlexAlign.Center)
      }
      Row({ space: 8 }) {
        if (this.landscape) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(20).fontColor([Color.White])
          }.width(40).height(40).backgroundColor('#66000000').accessibilityText('返回')
            .onClick(() => this.onBack())
        }
        Text(this.cameraLabel + ' · ' + this.previewFps.toFixed(0) + ' FPS')
          .fontSize(11).fontColor(Color.White).maxLines(1)
          .padding({ left: 8, right: 8, top: 6, bottom: 6 }).backgroundColor('#66000000').borderRadius(10)
        Blank()
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.arrow_triangle_2_circlepath_camera')).fontSize(22).fontColor([Color.White])
        }.width(40).height(40).backgroundColor('#66000000').accessibilityText('切换摄像头')
          .onClick(() => this.onCameraSwitch())
      }.padding(10).width('100%').alignItems(VerticalAlign.Center)
    }.width('100%').height('100%').backgroundColor(Color.Black).clip(true)
  }

  @Builder
  private MapView() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image($r('app.media.floor_plan')).objectFit(ImageFit.Fill)
        .width(this.imageWidth()).height(this.imageHeight())
        .position({ x: this.left(), y: this.top() }).hitTestBehavior(HitTestMode.None)
      if (this.goal !== null) {
        Stack() {
          Text('●').fontSize(16).fontColor('#FFB22E')
        }.width(26).height(26).borderRadius(13).backgroundColor('#99222222')
          .position({ x: this.left() + RoomMap.toImage(this.goal).x * this.imageWidth() - 13,
            y: this.top() + RoomMap.toImage(this.goal).y * this.imageHeight() - 13 })
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.pose !== null) {
        Stack() {
          Text('▲').fontSize(19).fontColor(Color.White)
            .rotate({ angle: 90 - this.pose.yaw * 180 / Math.PI })
        }.width(26).height(26).borderRadius(13).backgroundColor('#1677FF')
          .position({ x: this.left() + RoomMap.toImage(this.pose).x * this.imageWidth() - 13,
            y: this.top() + RoomMap.toImage(this.pose).y * this.imageHeight() - 13 })
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%').height('100%').backgroundColor('#141E25').clip(true)
    .onAreaChange((_old: Area, area: Area) => {
      this.viewWidth = Number(area.width); this.viewHeight = Number(area.height);
    })
    .gesture(TapGesture().onAction((event: GestureEvent) => {
      if (event.fingerList.length > 0) { this.select(event.fingerList[0].localX, event.fingerList[0].localY); }
    }))
    .accessibilityText('导航地图，点击目的地')
  }

  @Builder
  private NavigationControls() {
    Column({ space: 7 }) {
      Row({ space: 6 }) {
        Text('●').fontSize(10).fontColor(this.running ? '#48EAB0' : (this.busy ? '#FFB22E' : '#8C9CA8'))
        Text(this.stateText()).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(2)
        Button('停车 · 急停').fontSize(13).fontWeight(FontWeight.Medium)
          .height(36).backgroundColor($r('app.color.danger')).fontColor(Color.White)
          .onClick(() => this.onStop())
      }.width('100%')
      Row({ space: 6 }) {
        Text('速度 ' + this.speed).fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).width(58)
        Slider({ value: this.speed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
          .layoutWeight(1).height(28).trackThickness(4).blockSize({ width: 14, height: 14 })
          .selectedColor($r('app.color.accent_green'))
          .onChange((value: number) => this.onSpeed(value))
      }.width('100%')
    }.width('100%').padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .backgroundColor($r('app.color.panel_background'))
  }

  build() {
    HdsNavDestination() {
      if (this.landscape) {
        Row() {
          Stack() { this.CameraPreview() }.layoutWeight(1.1).height('100%').backgroundColor(Color.Black)
          Column() {
            Stack() { this.MapView() }.layoutWeight(1).width('100%')
            this.NavigationControls()
          }.layoutWeight(1).height('100%')
            .backgroundColor($r('app.color.panel_background'))
        }.width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
          .padding({ top: this.safeTop, bottom: this.safeBottom, left: this.safeLeft, right: this.safeRight })
          .backgroundColor(Color.Black)
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
      } else {
        Column({ space: 8 }) {
          Stack() { this.CameraPreview() }
            .width('100%').aspectRatio(16 / 9).borderRadius(16).clip(true)
          Stack() { this.MapView() }.width('100%').aspectRatio(RoomMap.width / RoomMap.height)
            .borderRadius(16).clip(true)
          Blank().layoutWeight(1)
          Column() { this.NavigationControls() }.width('100%').borderRadius(14).clip(true)
        }.padding({ left: 14 + this.safeLeft, right: 14 + this.safeRight, top: 4, bottom: this.safeBottom + 10 })
          .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent).backgroundColor($r('app.color.page_background'))
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.BOTTOM])
      }
    }
    .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
    .background(this.landscape ? Color.Black : $r('app.color.page_background'))
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
      this.landscape ? [LayoutSafeAreaEdge.ALL] : [LayoutSafeAreaEdge.BOTTOM])
    .titleBar({
      enableComponentSafeArea: true,
      style: {
        originalStyle: { backgroundStyle: { backgroundColor: $r('app.color.page_background') },
          contentStyle: { titleStyle: { mainTitleColor: $r('app.color.text_primary') },
            backIconStyle: { backgroundColor: $r('app.color.input_background'),
              iconColor: $r('app.color.text_primary') } } }
      },
      content: { title: { mainTitle: '地图模式' }, backIcon: { label: '返回' } }
    })
    .titleMode(HdsNavDestinationTitleMode.MINI)
    .hideTitleBar(this.landscape)
    .onHidden(() => this.onLeave())
  }
}
