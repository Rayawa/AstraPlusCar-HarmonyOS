import { hdsEffect } from '@kit.UIDesignKit';
import { Haptics } from '../services/Haptics';

/** Unified top HUD bar floating at the exact same position across all five landscape modes. */
@Component
export struct LandscapeModeBar {
  @Prop activeMode: number = 2;
  @Prop connected: boolean = false;
  @Prop cameraLabel: string = 'Astra Plus';
  @Prop previewFps: number = 0;
  @Prop cameraLive: boolean = false;
  @Prop astraReady: boolean = false;
  @Prop orangePiReady: boolean = false;
  @Prop compact: boolean = false;
  @State private pressedId: string = '';
  onSelectMode: (index: number) => void = () => {};
  onSwitchCamera: () => void = () => {};
  onOpenConnection: () => void = () => {};
  onOpenGallery: () => void = () => {};

  private pressEffect(id: string): hdsEffect.HdsEffectBuilder {
    return new hdsEffect.HdsEffectBuilder()
      .pressShadow(this.pressedId === id ? hdsEffect.PressShadowType.BLEND_WHITE :
        hdsEffect.PressShadowType.NONE)
      .pointLight({
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: { color: '#FFFFFF', intensity: this.pressedId === id ? 7 : 0, height: 100 }
      });
  }

  private modeIcon(index: number): Resource {
    if (index === 0) { return $r('sys.symbol.square_stack_3d'); }
    if (index === 1) { return $r('sys.symbol.map'); }
    if (index === 2) { return $r('sys.symbol.car'); }
    if (index === 3) { return $r('sys.symbol.mic'); }
    return $r('sys.symbol.magnifyingglass');
  }

  private modeLabel(index: number): string {
    if (index === 0) { return '建模'; }
    if (index === 1) { return '地图'; }
    if (index === 2) { return '驾驶'; }
    if (index === 3) { return '语音'; }
    return '巡检';
  }

  private modeTint(index: number): string {
    if (index === 0) { return '#CC7C4DFF'; }
    if (index === 1) { return '#CC1677FF'; }
    if (index === 3) { return '#CC0E7E96'; }
    if (index === 4) { return '#CCC47F0E'; }
    return '#CC2E9638';
  }

  @Builder
  private ModeSegment(index: number) {
    Row({ space: this.compact ? 2 : 4 }) {
      SymbolGlyph(this.modeIcon(index))
        .fontSize(this.compact ? 13 : 14)
        .fontColor([this.activeMode === index ? Color.White : '#CBD6E0'])
      Text(this.modeLabel(index))
        .fontSize(this.compact ? 10 : 12)
        .fontWeight(this.activeMode === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.activeMode === index ? Color.White : '#CBD6E0')
        .maxLines(1)
    }
    .height(30)
    .padding({ left: this.compact ? 7 : 11, right: this.compact ? 7 : 11 })
    .borderRadius(15)
    .backgroundColor(this.activeMode === index ? this.modeTint(index) : Color.Transparent)
    .scale({ x: this.pressedId === `mode_${index}` ? 0.95 : 1, y: this.pressedId === `mode_${index}` ? 0.95 : 1 })
    .animation({ duration: 150, curve: Curve.EaseOut })
    .visualEffect(this.pressEffect(`mode_${index}`).buildEffect())
    .accessibilityGroup(true)
    .accessibilityText(`${this.modeLabel(index)}模式${this.activeMode === index ? '，已选中' : ''}`)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.pressedId = `mode_${index}`; }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedId = ''; }
    })
    .onClick(() => {
      if (this.activeMode !== index) {
        this.onSelectMode(index);
      }
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // Layer 1: Left and right action clusters pushed to outer edges
      Row({ space: 8 }) {
        if (this.activeMode === 1) {
          Row({ space: 6 }) {
            Row({ space: 3 }) {
              Text('●').fontSize(7).fontColor(this.connected && this.orangePiReady ? '#48EAB0' : '#FF6259')
              Text(this.compact ? 'OPI' : 'Orange Pi').fontSize(10).fontColor(Color.White).maxLines(1)
            }
            Row({ space: 3 }) {
              Text('●').fontSize(7).fontColor(this.connected && this.astraReady ? '#48EAB0' : '#FF6259')
              Text(this.compact ? 'Astra' : 'Astra Plus').fontSize(10).fontColor(Color.White).maxLines(1)
            }
          }
          .height(36).padding({ left: 10, right: 10 })
          .backgroundColor('#B30B1622').borderRadius(18)
          .border({ width: 0.5, color: '#33FFFFFF' })
          .accessibilityGroup(true)
          .accessibilityText(`Orange Pi ${this.connected && this.orangePiReady ? '在线' : '离线'}，Astra Plus ${this.connected && this.astraReady ? '在线' : '离线'}`)
        } else {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.arrow_triangle_2_circlepath_camera'))
              .fontSize(16).fontColor([Color.White])
            Column({ space: 0 }) {
              Text(this.compact ? (this.cameraLabel === 'Astra Plus' ? 'Astra' : 'OPI') : this.cameraLabel)
                .fontSize(11).fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(1)
              Text(this.cameraLive ? `${this.previewFps.toFixed(0)} FPS` : '离线')
                .fontSize(9).fontColor(this.cameraLive ? '#48EAB0' : '#FFB8B3').maxLines(1)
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

        Row({ space: 6 }) {
          Row({ space: 5 }) {
            Text('●').fontSize(8).fontColor(this.connected ? '#48EAB0' : '#FF6259')
            if (!this.compact) {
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

      // Layer 2: Mode segmented switcher locked strictly to horizontal center in all 5 modes
      Row({ space: 2 }) {
        this.ModeSegment(0)
        this.ModeSegment(1)
        this.ModeSegment(2)
        this.ModeSegment(3)
        this.ModeSegment(4)
      }
      .height(36).padding(3)
      .backgroundColor('#CC0B1622').borderRadius(18)
      .border({ width: 0.5, color: '#3DFFFFFF' })
    }
    .width('100%').height(40)
    .hitTestBehavior(HitTestMode.Transparent)
  }
}
