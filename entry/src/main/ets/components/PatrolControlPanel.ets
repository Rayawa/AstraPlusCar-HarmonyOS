import { hdsEffect } from '@kit.UIDesignKit';
import { Haptics } from '../services/Haptics';

/** Patrol mode status, readiness and explicit start/stop controls for portrait and landscape. */
@Component
export struct PatrolControlPanel {
  @Prop connected: boolean = false;
  @Prop previewReady: boolean = false;
  @Prop modelReady: boolean = false;
  @Prop running: boolean = false;
  @Prop busy: boolean = false;
  @Prop status: string = '';
  @Prop lastDetection: string = '';
  @Prop lastDetectionTime: string = '';
  @Prop captureBusy: boolean = false;
  @Prop compact: boolean = false;
  @State private flowController: hdsEffect.ShaderEffectController = new hdsEffect.ShaderEffectController();
  @State private pressedBtn: string = '';
  onTogglePatrol: () => void = () => {};
  onCapture: () => void = () => {};
  onOpenConnection: () => void = () => {};

  aboutToDisappear(): void {
    this.flowController.stop();
  }

  private btnEffect(key: string): hdsEffect.HdsEffectBuilder {
    return new hdsEffect.HdsEffectBuilder()
      .pressShadow(this.pressedBtn === key ? hdsEffect.PressShadowType.BLEND_WHITE :
        hdsEffect.PressShadowType.NONE)
      .pointLight({
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: { color: '#FFFFFF', intensity: this.pressedBtn === key ? 7 : 0, height: 100 }
      });
  }

  private headline(): string {
    if (this.busy) { return this.running ? '正在停止巡检…' : '正在启动巡检…'; }
    if (this.running) { return '自动巡检运行中'; }
    if (!this.connected) { return '巡检模式 · 未连接小车'; }
    if (!this.modelReady) { return '巡检模型离线'; }
    if (!this.previewReady) { return '等待实时画面就绪'; }
    return '巡检模式就绪';
  }

  private accentColor(): ResourceColor {
    if (this.running) { return '#FFB22E'; }
    if (this.connected && this.modelReady && this.previewReady) { return '#48EAB0'; }
    return this.compact ? '#B8C8D2' : $r('app.color.text_secondary');
  }

  @Builder
  private ReadyChip(label: string, ready: boolean) {
    Row({ space: 4 }) {
      Text('●').fontSize(8).fontColor(ready ? '#48EAB0' : '#FF6259')
      Text(label).fontSize(10).fontWeight(FontWeight.Medium)
        .fontColor(this.compact ? Color.White : (ready ? $r('app.color.accent_green_text') : $r('app.color.danger_text')))
        .maxLines(1)
    }
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .backgroundColor(this.compact ? (ready ? '#2B48EAB0' : '#2BFF6259') :
      (ready ? $r('app.color.accent_green_soft') : $r('app.color.danger_soft')))
    .borderRadius(10)
    .border({ width: 0.5, color: ready ? (this.compact ? '#6648EAB0' : $r('app.color.accent_green_border')) :
      (this.compact ? '#66FF6259' : $r('app.color.danger_border')) })
    .accessibilityGroup(true)
    .accessibilityText(label)
  }

  build() {
    if (this.compact) {
      Column({ space: 6 }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(15)
            .fontColor([this.running ? '#FFB22E' : '#48EAB0'])
          if (this.busy) { LoadingProgress().width(14).height(14).color('#FFB22E') }
          Text(this.headline()).fontSize(12).fontWeight(FontWeight.Bold).fontColor(Color.White)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          this.ReadyChip('小车', this.connected)
          this.ReadyChip('模型', this.connected && this.modelReady)
        }.width('100%').alignItems(VerticalAlign.Center)

        if (this.lastDetection.length > 0) {
          Row({ space: 6 }) {
            Text(this.lastDetectionTime.length > 0 ? this.lastDetectionTime : '最新事件')
              .fontSize(10).fontColor('#FFB22E').fontWeight(FontWeight.Medium)
            Text(this.lastDetection).fontSize(11).fontColor(Color.White)
              .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%').padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .backgroundColor('#33FFB22E').borderRadius(10)
        } else {
          Text(this.status.length > 0 ? this.status : '点击右侧“开始巡检”执行自动巡检任务')
            .fontSize(10).fontColor('#C6D4DF').width('100%')
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%').padding({ left: 12, right: 12, top: 9, bottom: 9 })
      .backgroundColor('#CC0B1622').borderRadius(16)
      .border({ width: 1, color: this.running ? '#88FFB22E' : '#33FFFFFF' })
      .clip(true)
      .visualEffect(new hdsEffect.HdsEffectBuilder().shaderEffect({
        effectType: hdsEffect.EffectType.DUAL_EDGE_FLOW_LIGHT,
        animation: { duration: 4000, iterations: -1, autoPlay: true },
        controller: this.flowController,
        params: {
          firstEdgeFlowLight: { startPos: 0, endPos: 1.0, color: '#FFB22E' },
          secondEdgeFlowLight: { startPos: 0.5, endPos: 1.5, color: '#48EAB0' }
        }
      }).buildEffect())
      .onDisAppear(() => this.flowController.stop())
    } else {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(18)
              .fontColor([this.running ? '#FFB22E' : '#48EAB0'])
          }
          .width(34).height(34).borderRadius(17)
          .backgroundColor(this.running ? '#26FFB22E' : '#2648EAB0')
          Column({ space: 2 }) {
            Text(this.headline()).fontSize(15).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.status.length > 0 ? this.status :
              (this.running ? '持续接收车端检测事件，随时可停止' : '需要连接小车且巡检模型在线后手动启动'))
              .fontSize(11).fontColor($r('app.color.text_secondary'))
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          if (this.busy) { LoadingProgress().width(18).height(18).color('#FFB22E') }
        }.width('100%').alignItems(VerticalAlign.Center)

        Row({ space: 8 }) {
          this.ReadyChip(this.connected ? '小车 已连接' : '小车 未连接', this.connected)
          this.ReadyChip(this.connected && this.previewReady ? '画面 就绪' : '画面 等待',
            this.connected && this.previewReady)
          this.ReadyChip(this.connected && this.modelReady ? '模型 在线' : '模型 离线',
            this.connected && this.modelReady)
        }.width('100%')

        Column({ space: 4 }) {
          Row() {
            Text('最新检测事件').fontSize(11).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Blank()
            if (this.lastDetectionTime.length > 0) {
              Text(this.lastDetectionTime).fontSize(10).fontColor($r('app.color.text_secondary'))
            }
          }.width('100%')
          Text(this.lastDetection.length > 0 ? this.lastDetection : '暂无检测事件')
            .fontSize(13).fontWeight(this.lastDetection.length > 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.lastDetection.length > 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
            .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%').padding(12)
        .backgroundColor(this.lastDetection.length > 0 ? '#1EFFB22E' : $r('app.color.input_background'))
        .borderRadius(12)

        Row({ space: 10 }) {
          if (!this.connected) {
            Button('连接小车')
              .layoutWeight(1).height(44).fontSize(14).fontWeight(FontWeight.Bold)
              .fontColor(Color.White).backgroundColor($r('app.color.accent_green')).borderRadius(13)
              .scale({ x: this.pressedBtn === 'connect' ? 0.96 : 1, y: this.pressedBtn === 'connect' ? 0.96 : 1 })
              .animation({ duration: 120, curve: Curve.EaseOut })
              .visualEffect(this.btnEffect('connect').buildEffect())
              .accessibilityText('连接小车')
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down) { this.pressedBtn = 'connect'; }
                if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedBtn = ''; }
              })
              .onClick(() => { Haptics.hard(); this.onOpenConnection(); })
          } else {
            Button(this.busy ? '处理中…' : (this.running ? '停止巡检' : '开始巡检'))
              .layoutWeight(1).height(44).fontSize(14).fontWeight(FontWeight.Bold)
              .fontColor(this.running ? Color.White : '#101822')
              .backgroundColor(this.running ? '#E69B1A' : '#48EAB0')
              .borderRadius(13)
              .enabled(!this.busy && (this.running || (this.modelReady && this.previewReady)))
              .scale({ x: this.pressedBtn === 'patrol' ? 0.96 : 1, y: this.pressedBtn === 'patrol' ? 0.96 : 1 })
              .animation({ duration: 120, curve: Curve.EaseOut })
              .visualEffect(this.btnEffect('patrol').buildEffect())
              .accessibilityText(this.running ? '停止巡检' : '开始巡检')
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down) { this.pressedBtn = 'patrol'; }
                if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedBtn = ''; }
              })
              .onClick(() => this.onTogglePatrol())
          }
        }.width('100%')
      }
      .width('100%').padding(14)
      .backgroundColor($r('app.color.panel_background')).borderRadius(18)
      .border({ width: 1, color: this.running ? '#88FFB22E' : $r('app.color.control_border') })
      .clip(true)
      .visualEffect(new hdsEffect.HdsEffectBuilder().shaderEffect({
        effectType: hdsEffect.EffectType.DUAL_EDGE_FLOW_LIGHT,
        animation: { duration: 4000, iterations: -1, autoPlay: true },
        controller: this.flowController,
        params: {
          firstEdgeFlowLight: { startPos: 0, endPos: 1.0, color: '#FFB22E' },
          secondEdgeFlowLight: { startPos: 0.5, endPos: 1.5, color: '#48EAB0' }
        }
      }).buildEffect())
      .onDisAppear(() => this.flowController.stop())
    }
  }
}
