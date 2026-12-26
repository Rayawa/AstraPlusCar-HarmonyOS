import { hdsEffect } from '@kit.UIDesignKit';
import { Haptics } from '../services/Haptics';

/** Minimal top HUD bar for the landscape overview cockpit: dual-camera status, connection, and gallery. */
@Component
export struct LandscapeModeBar {
  @Prop connected: boolean = false;
  @Prop astraReady: boolean = false;
  @Prop orangePiReady: boolean = false;
  @Prop compact: boolean = false;
  @State private pressedId: string = '';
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

  build() {
    Row({ space: 8 }) {
      // Left: dual camera online indicators
      Row({ space: 8 }) {
        Row({ space: 4 }) {
          Text('●').fontSize(7).fontColor(this.connected && this.orangePiReady ? '#48EAB0' : '#FF6259')
          Text(this.compact ? 'OPI' : 'Orange Pi').fontSize(10).fontColor(Color.White).maxLines(1)
        }
        Row({ space: 4 }) {
          Text('●').fontSize(7).fontColor(this.connected && this.astraReady ? '#48EAB0' : '#FF6259')
          Text(this.compact ? 'Astra' : 'Astra Plus').fontSize(10).fontColor(Color.White).maxLines(1)
        }
      }
      .height(36).padding({ left: 10, right: 10 })
      .backgroundColor('#B30B1622').borderRadius(18)
      .border({ width: 0.5, color: '#33FFFFFF' })
      .accessibilityGroup(true)
      .accessibilityText(`Orange Pi ${this.connected && this.orangePiReady ? '在线' : '离线'}，Astra Plus ${this.connected && this.astraReady ? '在线' : '离线'}`)

      Blank()

      // Right: Connection & Gallery only (Voice and Drive live inside the Overview control dock)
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
  }
}
