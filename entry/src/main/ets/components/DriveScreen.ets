import { image } from '@kit.ImageKit';
import { LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination, hdsEffect, hdsMaterial, ScrollEffectType } from '@kit.UIDesignKit';
import { PhonePersonBox } from '../services/PhoneApi';
import { Haptics } from '../services/Haptics';
import { RadarPresentation } from '../services/RadarPresentation';
import { DriveControls } from './DriveControls';
import { LandscapeControlPad } from './LandscapeControlPad';
import { PatrolCameraPreview } from './PatrolCameraPreview';
import { RadarWarningHud } from './RadarWarningHud';

/** Standalone secondary page for manual driving (no voice overlay, no map mode switcher). */
@Component
export struct DriveScreen {
  @Link cameraFrame: image.PixelMap | undefined;
  @Prop isLandscape: boolean = false;
  @Prop connected: boolean = false;
  @Prop cameraStatus: string = 'waiting';
  @Prop cameraSource: string = 'astra';
  @Prop cameraLabel: string = 'Astra Plus';
  @Prop previewFps: number = 0;
  @Prop lidarReady: boolean = false;
  @Prop frontMm: number | null = null;
  @Prop leftMm: number | null = null;
  @Prop rightMm: number | null = null;
  @Prop people: PhonePersonBox[] = [];
  @Prop activeKey: string = '';
  @Prop sliderSpeed: number = 40;
  @Prop captureBusy: boolean = false;
  @Prop message: string = '';
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  @Prop safeLeft: number = 0;
  @Prop safeRight: number = 0;
  @Prop surfaceWidth: number = 0;
  @Prop surfaceHeight: number = 0;
  @Prop pictureWidth: number = 0;
  @Prop pictureHeight: number = 0;
  @Prop padSize: number = 156;
  canStart: (key: string) => boolean = () => true;
  onStart: (key: string) => void = () => {};
  onEnd: (key: string) => void = () => {};
  onStop: () => void = () => {};
  onSpeedChange: (value: number) => void = () => {};
  onCapture: () => void = () => {};
  onSwitchCamera: () => void = () => {};
  onOpenConnection: () => void = () => {};
  onOpenGallery: () => void = () => {};
  onUnavailable: () => void = () => {};
  onBack: () => void = () => {};
  onShown: () => void = () => {};
  onWillDisappear: () => void = () => {};
  onClose: () => void = () => {};

  @State private portraitPreviewWidth: number = 352;
  @State private portraitContentWidth: number = 352;
  @State private portraitContentHeight: number = 680;
  @State private previewPressed: boolean = false;
  @State private pressedId: string = '';
  private lastSliderVibration: number = 0;

  private isWidePortrait(): boolean {
    return this.portraitContentWidth >= 500;
  }

  private portraitCameraHeight(): number {
    const w = Math.max(240, this.portraitContentWidth);
    const ideal = Math.round(w * 9 / 16);
    if (this.portraitContentHeight > 0) {
      return Math.min(ideal, Math.max(160, Math.round(this.portraitContentHeight * 0.44)));
    }
    return ideal;
  }

  private portraitPadDiameter(): number {
    return Math.min(236, Math.max(168, Math.floor((this.portraitContentWidth - 88) / 2)));
  }

  private pressEffect(id: string): hdsEffect.HdsEffectBuilder {
    return new hdsEffect.HdsEffectBuilder()
      .pressShadow(this.pressedId === id ? hdsEffect.PressShadowType.BLEND_WHITE :
        hdsEffect.PressShadowType.NONE)
      .pointLight({
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: { color: '#FFFFFF', intensity: this.pressedId === id ? 7 : 0, height: 100 }
      });
  }

  private compactHud(): boolean {
    return this.surfaceWidth > 0 && this.surfaceWidth < 840;
  }

  @Builder
  private PortraitCameraCard() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.connected && this.cameraStatus === 'live' && this.cameraFrame !== undefined) {
        if (this.cameraSource === 'astra') {
          PatrolCameraPreview({ frame: $cameraFrame, boxes: this.people })
        } else {
          Image(this.cameraFrame).width('100%').height('100%').objectFit(ImageFit.Contain).draggable(false)
        }
      } else {
        Column({ space: 5 }) {
          Text('监看画面')
            .fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.camera_text'))
          Text(this.connected ? '摄像头暂不可用' : '连接小车后显示实时画面')
            .fontSize(12).fontColor($r('app.color.camera_hint'))
        }
      }
      RadarWarningHud({
        scanning: this.lidarReady,
        frontMm: this.frontMm,
        leftMm: this.leftMm,
        rightMm: this.rightMm,
        pictureWidth: this.portraitPreviewWidth,
        pictureHeight: this.portraitCameraHeight(),
        ringWidth: Math.min(420, this.portraitPreviewWidth * 0.62)
      })
      Text(this.captureBusy ? '保存中…' : `${this.cameraLabel} · ${this.previewFps.toFixed(0)} FPS · 轻触截图`)
        .fontSize(10).fontColor($r('app.color.white'))
        .padding({ left: 8, right: 8, top: 5, bottom: 5 })
        .backgroundColor('#880B1622').borderRadius(10)
        .border({ width: 0.5, color: '#33FFFFFF' })
        .position({ x: 10, y: 10 }).hitTestBehavior(HitTestMode.None)
      Row() {}.width('100%').height('100%')
        .accessibilityText('截图')
        .accessibilityDescription('轻触拍摄当前画面并保存到图库')
        .onClick(() => { Haptics.hard(); this.onCapture(); })
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.arrow_triangle_2_circlepath_camera')).fontSize(18).fontColor([Color.White])
      }
        .width(36).height(36).backgroundColor('#880B1622')
        .border({ width: 0.5, color: '#33FFFFFF' })
        .scale({ x: this.pressedId === 'portrait_cam_switch' ? 0.94 : 1,
          y: this.pressedId === 'portrait_cam_switch' ? 0.94 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .visualEffect(this.pressEffect('portrait_cam_switch').buildEffect())
        .accessibilityText('切换摄像头')
        .position({ x: Math.max(10, this.portraitPreviewWidth - 46), y: 10 })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.pressedId = 'portrait_cam_switch'; }
          if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedId = ''; }
        })
        .onClick(() => this.onSwitchCamera())
    }
    .width('100%').height(this.portraitCameraHeight())
    .backgroundColor($r('app.color.camera_background')).borderRadius(18)
    .scale({ x: this.previewPressed ? 0.985 : 1, y: this.previewPressed ? 0.985 : 1 })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .visualEffect(new hdsEffect.HdsEffectBuilder()
      .pressShadow(this.previewPressed ? hdsEffect.PressShadowType.BLEND_WHITE : hdsEffect.PressShadowType.NONE)
      .pointLight({
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: { color: '#FFFFFF', intensity: this.previewPressed ? 7 : 0, height: 100 }
      }).buildEffect())
    .clip(true)
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width: number = Number(newValue.width);
      if (Number.isFinite(width) && width > 0) { this.portraitPreviewWidth = width; }
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.previewPressed = true; }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.previewPressed = false; }
    })
  }

  @Builder
  private PortraitStatusStrip() {
    Row({ space: 8 }) {
      Row({ space: 6 }) {
        Text('●').fontSize(9).fontColor(this.connected ? '#48EAB0' : '#FF6259')
        Text(this.message.length > 0 ? this.message : (this.connected ? '已连接' : '小车未连接'))
          .fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }.layoutWeight(1).alignItems(VerticalAlign.Center)
      if (this.lidarReady) {
        Text(`左 ${RadarPresentation.distanceText(this.leftMm, true)} · 前 ${RadarPresentation.distanceText(this.frontMm, true)} · 右 ${RadarPresentation.distanceText(this.rightMm, true)}`)
          .fontSize(11).fontColor($r('app.color.text_secondary')).maxLines(1)
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor($r('app.color.panel_background'))
    .borderRadius(12)
    .border({ width: 1, color: $r('app.color.control_border') })
  }

  @Builder
  private LandscapeTopBar() {
    Row({ space: 8 }) {
      // Left: back capsule + camera switch capsule
      Row({ space: 6 }) {
        Row({ space: 4 }) {
          Text('‹').fontSize(18).fontWeight(FontWeight.Medium).fontColor(Color.White)
          Text('返回').fontSize(11).fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(1)
        }
        .height(36).padding({ left: 10, right: 12 })
        .backgroundColor('#B30B1622').borderRadius(18)
        .border({ width: 0.5, color: '#33FFFFFF' })
        .scale({ x: this.pressedId === 'back' ? 0.95 : 1, y: this.pressedId === 'back' ? 0.95 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .visualEffect(this.pressEffect('back').buildEffect())
        .accessibilityGroup(true)
        .accessibilityText('返回总控页面')
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.pressedId = 'back'; }
          if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedId = ''; }
        })
        .onClick(() => { Haptics.hard(); this.onBack(); })

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.arrow_triangle_2_circlepath_camera'))
            .fontSize(16).fontColor([Color.White])
          Column({ space: 0 }) {
            Text(this.compactHud() ? (this.cameraLabel === 'Astra Plus' ? 'Astra' : 'OPI') : this.cameraLabel)
              .fontSize(11).fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(1)
            Text(this.connected && this.cameraStatus === 'live' ? `${this.previewFps.toFixed(0)} FPS` : '离线')
              .fontSize(9).fontColor(this.connected && this.cameraStatus === 'live' ? '#48EAB0' : '#FFB8B3').maxLines(1)
          }.alignItems(HorizontalAlign.Start)
        }
        .height(36).padding({ left: 10, right: 11 })
        .backgroundColor('#B30B1622').borderRadius(18)
        .border({ width: 0.5, color: '#33FFFFFF' })
        .scale({ x: this.pressedId === 'cam' ? 0.95 : 1, y: this.pressedId === 'cam' ? 0.95 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .visualEffect(this.pressEffect('cam').buildEffect())
        .accessibilityGroup(true)
        .accessibilityText(`切换摄像头，当前 ${this.cameraLabel}`)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.pressedId = 'cam'; }
          if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedId = ''; }
        })
        .onClick(() => this.onSwitchCamera())
      }

      Blank()

      // Right: connection + gallery only (no voice entry in standalone manual drive)
      Row({ space: 6 }) {
        Row({ space: 5 }) {
          Text('●').fontSize(8).fontColor(this.connected ? '#48EAB0' : '#FF6259')
          if (!this.compactHud()) {
            Text(this.connected ? '已连接' : '未连接')
              .fontSize(11).fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(1)
          }
          SymbolGlyph($r('sys.symbol.connection')).fontSize(15).fontColor([Color.White])
        }
        .height(36).padding({ left: 10, right: 10 })
        .backgroundColor(this.connected ? '#99123B29' : '#99471E20').borderRadius(18)
        .border({ width: 0.5, color: this.connected ? '#6648EAB0' : '#66FF6259' })
        .scale({ x: this.pressedId === 'conn' ? 0.95 : 1, y: this.pressedId === 'conn' ? 0.95 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .visualEffect(this.pressEffect('conn').buildEffect())
        .accessibilityGroup(true)
        .accessibilityText(this.connected ? '小车已连接，点击打开连接设置' : '小车未连接，点击打开连接设置')
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.pressedId = 'conn'; }
          if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedId = ''; }
        })
        .onClick(() => { Haptics.hard(); this.onOpenConnection(); })

        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.picture')).fontSize(17).fontColor([Color.White])
        }
        .width(36).height(36)
        .backgroundColor('#B30B1622')
        .border({ width: 0.5, color: '#33FFFFFF' })
        .scale({ x: this.pressedId === 'gallery' ? 0.94 : 1, y: this.pressedId === 'gallery' ? 0.94 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .visualEffect(this.pressEffect('gallery').buildEffect())
        .accessibilityText('打开图库')
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.pressedId = 'gallery'; }
          if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedId = ''; }
        })
        .onClick(() => { Haptics.hard(); this.onOpenGallery(); })
      }
    }
    .width('100%').height(40).alignItems(VerticalAlign.Center)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
    HdsNavDestination() {
      if (this.isLandscape) {
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.connected && this.cameraStatus === 'live' && this.cameraFrame !== undefined) {
              if (this.cameraSource === 'astra') {
                PatrolCameraPreview({ frame: $cameraFrame, boxes: this.people })
              } else {
                Image(this.cameraFrame).width('100%').height('100%').objectFit(ImageFit.Contain)
                  .draggable(false).hitTestBehavior(HitTestMode.None)
              }
            } else {
              Column({ space: 5 }) {
                Text('监看画面').fontSize(19).fontWeight(FontWeight.Bold).fontColor(Color.White)
                Text(this.connected ? '摄像头暂不可用' : '连接小车后显示实时画面')
                  .fontSize(12).fontColor('#B8C8D2')
              }
            }
            RadarWarningHud({
              scanning: this.lidarReady,
              frontMm: this.frontMm,
              leftMm: this.leftMm,
              rightMm: this.rightMm,
              pictureWidth: this.pictureWidth,
              pictureHeight: this.pictureHeight,
              ringWidth: Math.min(560, this.pictureWidth * 0.62)
            })
          }
          .width(this.pictureWidth > 0 ? this.pictureWidth : '100%')
          .height(this.pictureHeight > 0 ? this.pictureHeight : '100%')
          .backgroundColor(Color.Black).clip(true)
          .hitTestBehavior(HitTestMode.None)

          // Top floating HUD bar
          Column() {
            this.LandscapeTopBar()
          }
          .width('100%').height('100%')
          .justifyContent(FlexAlign.Start)
          .padding({
            top: Math.max(8, this.safeTop),
            left: Math.max(12, this.safeLeft),
            right: Math.max(12, this.safeRight)
          })
          .hitTestBehavior(HitTestMode.Transparent)

          // Bottom manual control pads + speed & status capsule
          Row() {
            LandscapeControlPad({
              padDiameter: this.padSize,
              drive: true,
              activeKey: this.activeKey,
              canStart: this.canStart,
              onStart: (key: string) => { Haptics.soft(); this.onStart(key); },
              onEnd: (key: string) => this.onEnd(key),
              onStop: () => { Haptics.hard(); this.onStop(); }
            })
            Column({ space: 4 }) {
              Row({ space: 8 }) {
                Text(`速度 ${this.sliderSpeed}`)
                  .width(50).fontSize(11).fontWeight(FontWeight.Bold).fontColor(Color.White)
                Slider({ value: this.sliderSpeed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
                  .layoutWeight(1).height(28).trackThickness(3).blockSize({ width: 13, height: 13 })
                  .selectedColor('#62E6A7').blockColor(Color.White).trackColor('#44FFFFFF')
                  .accessibilityText(`行驶速度 ${this.sliderSpeed}`)
                  .onChange((value: number) => {
                    if (Date.now() - this.lastSliderVibration > 80) {
                      Haptics.soft();
                      this.lastSliderVibration = Date.now();
                    }
                    this.onSpeedChange(value);
                  })
              }
              .width('100%').height(34).padding({ left: 12, right: 12 })
              .backgroundColor('#B30B1622').borderRadius(17)
              .border({ width: 0.5, color: '#33FFFFFF' })
              Text(this.message)
                .fontSize(10).fontColor('#D6E2EC').maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .padding({ left: 10, right: 10, top: 3, bottom: 3 })
                .backgroundColor('#800B1622').borderRadius(10)
            }
            .width(Math.min(280, Math.max(150, this.surfaceWidth - Math.max(12, this.safeLeft) -
              Math.max(12, this.safeRight) - 2 * this.padSize - 28)))
            .alignItems(HorizontalAlign.Center)
            .margin({ bottom: 4 })
            LandscapeControlPad({
              padDiameter: this.padSize,
              drive: false,
              activeKey: this.activeKey,
              captureBusy: this.captureBusy,
              canStart: this.canStart,
              onStart: (key: string) => { Haptics.soft(); this.onStart(key); },
              onEnd: (key: string) => this.onEnd(key),
              onCapture: () => { Haptics.hard(); this.onCapture(); }
            })
          }
          .width('100%').height('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Bottom)
          .padding({
            left: Math.max(14, this.safeLeft),
            right: Math.max(14, this.safeRight),
            bottom: Math.max(12, this.safeBottom)
          })
          .hitTestBehavior(HitTestMode.Transparent)
        }
        .width('100%').height('100%')
        .backgroundColor(Color.Black)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
      } else {
        Column({ space: 10 }) {
          this.PortraitCameraCard()

          this.PortraitStatusStrip()

          if (this.isWidePortrait()) {
            Column({ space: 8 }) {
              Row() {
                Text('手动操控')
                  .fontSize(13).fontWeight(FontWeight.Bold).fontColor(Color.White)
                Blank()
                Text('左盘行驶 · 右盘平移旋转 · 松手即停')
                  .fontSize(11).fontColor('#94A9B8')
              }.width('100%').alignItems(VerticalAlign.Center)

              Row() {
                LandscapeControlPad({
                  padDiameter: this.portraitPadDiameter(),
                  drive: true,
                  activeKey: this.activeKey,
                  canStart: this.canStart,
                  onStart: (key: string) => { Haptics.soft(); this.onStart(key); },
                  onEnd: (key: string) => this.onEnd(key),
                  onStop: () => { Haptics.hard(); this.onStop(); }
                })
                LandscapeControlPad({
                  padDiameter: this.portraitPadDiameter(),
                  drive: false,
                  activeKey: this.activeKey,
                  captureBusy: this.captureBusy,
                  canStart: this.canStart,
                  onStart: (key: string) => { Haptics.soft(); this.onStart(key); },
                  onEnd: (key: string) => this.onEnd(key),
                  onCapture: () => { Haptics.hard(); this.onCapture(); }
                })
              }
              .width('100%').layoutWeight(1)
              .justifyContent(FlexAlign.SpaceEvenly)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%').layoutWeight(1)
            .padding({ left: 20, right: 20, top: 14, bottom: 14 })
            .backgroundColor('#101923')
            .borderRadius(20)
            .border({ width: 1, color: '#26FFFFFF' })
          } else {
            Column() {
              DriveControls({
                connected: this.connected,
                activeKey: this.activeKey,
                sliderSpeed: this.sliderSpeed,
                canStart: this.canStart,
                onStart: this.onStart,
                onEnd: this.onEnd,
                onCapture: () => { Haptics.hard(); this.onCapture(); },
                onSpeedChange: this.onSpeedChange,
                onUnavailable: this.onUnavailable
              })
            }
            .width('100%').layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          }

          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Text(`速度 ${this.sliderSpeed}`)
                .width(58).fontSize(12).fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_control'))
              Slider({ value: this.sliderSpeed, min: 0, max: 100, step: 1, style: SliderStyle.OutSet })
                .layoutWeight(1)
                .selectedColor($r('app.color.accent_green'))
                .accessibilityText(`行驶速度 ${this.sliderSpeed}`)
                .onChange((value: number) => {
                  if (Date.now() - this.lastSliderVibration > 80) {
                    Haptics.soft();
                    this.lastSliderVibration = Date.now();
                  }
                  this.onSpeedChange(value);
                })
            }
            .width('100%').height(40).padding({ left: 10, right: 10 })
            .backgroundColor($r('app.color.panel_background')).borderRadius(12)
            .border({ width: 1, color: $r('app.color.control_border') })

            Button('停车 · 急停')
              .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.white')).backgroundColor($r('app.color.danger')).borderRadius(13)
              .scale({ x: this.pressedId === 'portrait_stop' ? 0.97 : 1,
                y: this.pressedId === 'portrait_stop' ? 0.97 : 1 })
              .animation({ duration: 120, curve: Curve.EaseOut })
              .visualEffect(this.pressEffect('portrait_stop').buildEffect())
              .accessibilityText('停车急停')
              .accessibilityDescription('立即停止小车移动与自动任务')
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down) { this.pressedId = 'portrait_stop'; }
                if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedId = ''; }
              })
              .onClick(() => { Haptics.hard(); this.onStop(); })
          }.width('100%')
        }
        .width('100%').height('100%')
        .padding({ left: 14, right: 14, top: 6, bottom: 12 + this.safeBottom })
        .backgroundColor($r('app.color.page_background'))
        .onAreaChange((_oldValue: Area, newValue: Area) => {
          const w: number = Number(newValue.width);
          const h: number = Number(newValue.height);
          if (Number.isFinite(w) && w > 0) { this.portraitContentWidth = Math.max(240, w - 28); }
          if (Number.isFinite(h) && h > 0) { this.portraitContentHeight = h; }
        })
      }
    }
    .onShown(() => this.onShown())
    .onWillDisappear(() => this.onWillDisappear())
    .onHidden(() => this.onClose())
    .onDisAppear(() => this.onClose())
    .hideTitleBar(this.isLandscape)
    .width('100%').height('100%')
    .backgroundColor(this.isLandscape ? Color.Black : $r('app.color.page_background'))
    .expandSafeArea(this.isLandscape ? [] : [SafeAreaType.SYSTEM], this.isLandscape ? [] : [SafeAreaEdge.BOTTOM])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], this.isLandscape ?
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
            backIconStyle: { backgroundColor: $r('app.color.input_background'), iconColor: $r('app.color.text_primary') },
            menuStyle: { backgroundColor: $r('app.color.input_background'), iconColor: $r('app.color.text_primary') } } },
        scrollEffectStyle: { backgroundStyle: { backgroundColor: $r('app.color.page_background') },
          contentStyle: { titleStyle: { mainTitleColor: $r('app.color.text_primary') },
            backIconStyle: { backgroundColor: $r('app.color.input_background'), iconColor: $r('app.color.text_primary') },
            menuStyle: { backgroundColor: $r('app.color.input_background'), iconColor: $r('app.color.text_primary') } } }
      },
      content: {
        title: { mainTitle: '手动驾驶' },
        backIcon: { label: '返回' },
        menu: { maxCount: 2, value: [
          { content: { label: '连接', icon: $r('sys.symbol.connection'), isEnabled: true,
            action: () => { Haptics.hard(); this.onOpenConnection(); } } },
          { content: { label: '图库', icon: $r('sys.symbol.picture'), isEnabled: true,
            action: () => { Haptics.hard(); this.onOpenGallery(); } } }
        ] }
      }
    })
  }
}
