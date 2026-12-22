import { hdsEffect } from '@kit.UIDesignKit';
import { Haptics } from '../services/Haptics';

@Component
struct ConnectionChip {
  @Prop label: string = '';
  @Prop ready: boolean = false;
  @Prop car: boolean = false;
  onOpen: () => void = () => {};
  @State pressed: boolean = false;

  build() {
    Row({ space: 4 }) {
      Text('●').fontSize(this.car ? 10 : 8)
        .fontColor(this.ready ? $r('app.color.accent_green') : $r('app.color.danger'))
      Text(`${this.label} ${this.ready ? (this.car ? '已连接' : '在线') :
        (this.car ? '未连接' : '离线')}`).fontSize(this.car ? 11 : 10).fontWeight(FontWeight.Medium)
        .fontColor(this.ready ? $r('app.color.accent_green_text') : $r('app.color.danger_text'))
        .maxLines(1)
    }
    .width('100%').justifyContent(FlexAlign.Center).height(this.car ? 44 : 20)
    .backgroundColor(this.ready ? $r('app.color.accent_green_soft') : $r('app.color.danger_soft'))
    .borderRadius(this.car ? 12 : 9).border({ width: 0.5, color: this.ready ?
      $r('app.color.accent_green_border') : $r('app.color.danger_border') })
    .scale({ x: this.pressed ? 0.97 : 1, y: this.pressed ? 0.97 : 1 })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .visualEffect(new hdsEffect.HdsEffectBuilder()
      .pressShadow(this.pressed ? hdsEffect.PressShadowType.BLEND_WHITE : hdsEffect.PressShadowType.NONE)
      .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: { color: '#FFFFFF', intensity: this.pressed ? 7 : 0, height: 100 } }).buildEffect())
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.pressed = true; Haptics.hard(); }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressed = false; }
    })
    .onClick(() => this.onOpen())
    .accessibilityGroup(true)
    .accessibilityText(`${this.label}${this.ready ? (this.car ? '已连接' : '在线') : (this.car ? '未连接' : '离线')}`)
    .accessibilityDescription('点击打开连接设置')
  }
}

/** Vehicle connection is the prerequisite for the four dependent capabilities. */
@Component
export struct ConnectionIndicators {
  @Prop connected: boolean = false;
  @Prop astraReady: boolean = false;
  @Prop orangePiReady: boolean = false;
  @Prop lidarReady: boolean = false;
  @Prop modelReady: boolean = false;
  onOpen: () => void = () => {};

  private branchPath(left: boolean): string {
    const p = (value: number): string => this.getUIContext().vp2px(value).toFixed(2);
    if (left) {
      return `M ${p(0)} ${p(10)} H ${p(10)} V ${p(34)} H ${p(0)} ` +
        `M ${p(10)} ${p(22)} H ${p(18)}`;
    }
    return `M ${p(0)} ${p(22)} H ${p(8)} V ${p(10)} H ${p(18)} ` +
      `M ${p(8)} ${p(22)} V ${p(34)} H ${p(18)}`;
  }

  build() {
    Row({ space: 0 }) {
      Column({ space: 4 }) {
        ConnectionChip({ label: 'Astra Plus', ready: this.connected && this.astraReady,
          onOpen: () => this.onOpen() })
        ConnectionChip({ label: 'Orange Pi', ready: this.connected && this.orangePiReady,
          onOpen: () => this.onOpen() })
      }.layoutWeight(1)
      Path({ width: 18, height: 44, commands: this.branchPath(true) })
        .fill(Color.Transparent).stroke($r('app.color.text_secondary')).strokeWidth(1.5)
        .width(18).height(44).hitTestBehavior(HitTestMode.None)
      Row() {
        ConnectionChip({ label: '小车', ready: this.connected, car: true, onOpen: () => this.onOpen() })
      }.layoutWeight(1)
      Path({ width: 18, height: 44, commands: this.branchPath(false) })
        .fill(Color.Transparent).stroke($r('app.color.text_secondary')).strokeWidth(1.5)
        .width(18).height(44).hitTestBehavior(HitTestMode.None)
      Column({ space: 4 }) {
        ConnectionChip({ label: '雷达', ready: this.connected && this.lidarReady, onOpen: () => this.onOpen() })
        ConnectionChip({ label: '模型', ready: this.connected && this.modelReady, onOpen: () => this.onOpen() })
      }.layoutWeight(1)
    }.width('100%').padding(4)
      .backgroundColor($r('app.color.panel_background'))
      .border({ width: 1, color: $r('app.color.control_border') }).borderRadius(15)
  }
}
