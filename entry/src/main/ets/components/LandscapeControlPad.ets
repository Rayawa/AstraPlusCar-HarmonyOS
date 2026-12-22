import { PathShape } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';

/** A scaled version of the portrait circular control, drawn over the camera feed. */
@Component
export struct LandscapeControlPad {
  @Prop padDiameter: number = 180;
  @Prop drive: boolean = true;
  @Prop activeKey: string = '';
  @Prop captureBusy: boolean = false;
  canStart: (key: string) => boolean = () => true;
  onStart: (key: string) => void = () => {};
  onEnd: (key: string) => void = () => {};
  onStop: () => void = () => {};
  onCapture: () => void = () => {};

  @State private touchingKey: string = '';
  private trackingId: number = -1;
  private heldZone: string = '';
  private pendingZone: string = '';
  private switchTimer: number = -1;

  aboutToDisappear(): void {
    this.releaseTouch();
  }

  private directionKey(index: number): string {
    return this.drive ? ['w', 'd', 's', 'a'][index] : ['left', 'e', 'right', 'q'][index];
  }

  private keyEffect(key: string): hdsEffect.HdsEffectBuilder {
    return new hdsEffect.HdsEffectBuilder()
      .pressShadow(this.touchingKey === key ? hdsEffect.PressShadowType.BLEND_WHITE :
        hdsEffect.PressShadowType.NONE)
      .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.CONTENT,
        options: { color: '#CFFFF0', intensity: this.touchingKey === key ? 8 : 0, height: 90 } });
  }

  private px(value: number): string { return this.getUIContext().vp2px(value).toFixed(2); }

  private point(radius: number, angle: number): string {
    const center: number = this.padDiameter / 2;
    return `${this.px(center + radius * Math.cos(angle))} ${this.px(center + radius * Math.sin(angle))}`;
  }

  private sectorPath(index: number): string {
    const outer: number = this.padDiameter / 2 - 4;
    const inner: number = this.padDiameter * 0.18;
    const corner: number = this.padDiameter * 0.028;
    const mid: number = (index - 1) * Math.PI / 2;
    const start: number = mid - Math.PI / 4;
    const end: number = mid + Math.PI / 4;
    const os: number = start + corner / outer;
    const oe: number = end - corner / outer;
    return `M ${this.point(outer, os)} A ${this.px(outer)} ${this.px(outer)} 0 0 1 ${this.point(outer, oe)} ` +
      `Q ${this.point(outer, end)} ${this.point(outer - corner, end)} ` +
      `L ${this.point(inner, end)} ` +
      `A ${this.px(inner)} ${this.px(inner)} 0 0 0 ${this.point(inner, start)} ` +
      `L ${this.point(outer - corner, start)} Q ${this.point(outer, start)} ${this.point(outer, os)} Z`;
  }

  private zoneAt(x: number, y: number): string {
    const dx: number = x - this.padDiameter / 2;
    const dy: number = y - this.padDiameter / 2;
    const radius: number = Math.sqrt(dx * dx + dy * dy);
    if (radius <= this.padDiameter * 0.165) { return 'center'; }
    if (radius < this.padDiameter * 0.195 || radius > this.padDiameter / 2 - 5) { return ''; }
    if (Math.abs(Math.abs(dx) - Math.abs(dy)) / Math.SQRT2 <= this.padDiameter * 0.022) { return ''; }
    if (Math.abs(dx) > Math.abs(dy)) {
      return dx < 0 ? (this.drive ? 'a' : 'q') : (this.drive ? 'd' : 'e');
    }
    return dy < 0 ? (this.drive ? 'w' : 'left') : (this.drive ? 's' : 'right');
  }

  private clearPending(): void {
    if (this.switchTimer >= 0) { clearTimeout(this.switchTimer); this.switchTimer = -1; }
    this.pendingZone = '';
  }

  private enterZone(next: string, fromDown: boolean): void {
    if ((next !== 'center' || !this.drive) && !this.canStart(next)) { return; }
    this.heldZone = next;
    this.touchingKey = next;
    if (next === 'center') {
      if (this.drive) { this.onStop(); }
      else if (fromDown && !this.captureBusy) { this.onCapture(); }
    } else {
      this.onStart(next);
    }
  }

  private releaseTouch(): void {
    this.clearPending();
    if (this.heldZone.length > 0 && this.heldZone !== 'center') { this.onEnd(this.heldZone); }
    this.heldZone = '';
    this.touchingKey = '';
    this.trackingId = -1;
  }

  private touchPad(event: TouchEvent): void {
    if (event.type === TouchType.Cancel) { this.releaseTouch(); return; }
    if (event.changedTouches.length === 0) { return; }
    let point: TouchObject = event.changedTouches[0];
    if (event.type === TouchType.Down) {
      if (this.trackingId >= 0) { return; }
      this.trackingId = point.id;
    } else {
      let found: boolean = false;
      for (const changed of event.changedTouches) {
        if (changed.id === this.trackingId) { point = changed; found = true; break; }
      }
      if (!found) { return; }
    }
    if (event.type === TouchType.Up) { this.releaseTouch(); return; }
    const next: string = this.zoneAt(point.x, point.y);
    if (next === this.heldZone) { this.clearPending(); return; }
    if (this.heldZone.length > 0 && this.heldZone !== 'center') { this.onEnd(this.heldZone); }
    this.heldZone = '';
    this.touchingKey = '';
    if (next.length === 0) { this.clearPending(); return; }
    if (event.type === TouchType.Down || (this.drive && next === 'center')) {
      this.clearPending();
      this.enterZone(next, event.type === TouchType.Down);
      return;
    }
    if (this.pendingZone === next) { return; }
    this.clearPending();
    this.pendingZone = next;
    const fingerId: number = this.trackingId;
    this.switchTimer = setTimeout(() => {
      this.switchTimer = -1;
      if (this.trackingId === fingerId && this.pendingZone === next && !this.heldZone) {
        this.pendingZone = '';
        this.enterZone(next, false);
      }
    }, 120);
  }

  // Only constant ratios are passed in. The diameter is read from state inside the
  // builder: ArkUI does not refresh a @Builder for by-value parameters, which used to
  // leave every label sized for the first (pre-measurement) pad diameter.
  @Builder
  private DirectionLabel(label: string, key: string, xRatio: number, yRatio: number, widthRatio: number) {
    Text(label)
      .width(this.padDiameter * widthRatio).height(24)
      .textAlign(TextAlign.Center).fontSize(this.drive ? 13 : 10)
      .fontWeight(FontWeight.Bold).fontColor(Color.White)
      .scale({ x: this.touchingKey === key ? 0.96 : 1, y: this.touchingKey === key ? 0.96 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .position({ x: this.padDiameter * xRatio, y: this.padDiameter * yRatio })
      .hitTestBehavior(HitTestMode.None)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      ForEach([0, 1, 2, 3], (index: number) => {
        Stack() {
          Column().width(this.padDiameter).height(this.padDiameter)
            .backgroundColor(this.touchingKey === this.directionKey(index) || this.activeKey === this.directionKey(index) ?
              '#8862E6A7' : '#550B1B28')
            .visualEffect(this.keyEffect(this.directionKey(index)).buildEffect())
            .clipShape(new PathShape({ commands: this.sectorPath(index) }))
          Path({ width: this.padDiameter, height: this.padDiameter, commands: this.sectorPath(index) })
            .fill(Color.Transparent).stroke('#88FFFFFF').strokeWidth(1.4)
            .width(this.padDiameter).height(this.padDiameter)
        }.width(this.padDiameter).height(this.padDiameter).hitTestBehavior(HitTestMode.None)
          .scale({ x: this.touchingKey === this.directionKey(index) ? 0.96 : 1,
            y: this.touchingKey === this.directionKey(index) ? 0.96 : 1 })
          .animation({ duration: 120, curve: Curve.EaseOut })
      }, (index: number) => index.toString())
      this.DirectionLabel(this.drive ? '前进' : '左平移', this.drive ? 'w' : 'left', 0.29, 0.10, 0.42)
      this.DirectionLabel(this.drive ? '左转' : '左旋转', this.drive ? 'a' : 'q', 0, 0.43, 0.34)
      this.DirectionLabel(this.drive ? '右转' : '右旋转', this.drive ? 'd' : 'e', 0.66, 0.43, 0.34)
      this.DirectionLabel(this.drive ? '后退' : '右平移', this.drive ? 's' : 'right', 0.29, 0.75, 0.42)
      Column().width(this.padDiameter * 0.34).height(this.padDiameter * 0.34)
        .backgroundColor(this.drive ? '#99D94040' : '#880A84FF')
        .borderRadius(this.padDiameter * 0.17)
        .border({ width: 1.5, color: '#AAFFFFFF' })
        .visualEffect(this.keyEffect('center').buildEffect())
        .scale({ x: this.touchingKey === 'center' ? 0.94 : 1, y: this.touchingKey === 'center' ? 0.94 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .hitTestBehavior(HitTestMode.None)
      Text(this.drive ? '停车' : (this.captureBusy ? '保存中' : '截图'))
        .textAlign(TextAlign.Center).fontSize(11).fontWeight(FontWeight.Bold)
        .fontColor(Color.White).hitTestBehavior(HitTestMode.None)
    }
    .width(this.padDiameter).height(this.padDiameter)
    .onTouch((event: TouchEvent) => this.touchPad(event))
    .accessibilityGroup(true)
    .accessibilityText(this.drive ? '左侧驾驶方向控制盘' : '右侧平移旋转控制盘')
    .accessibilityDescription(this.drive ? '按住方向区域持续移动，中心点击急停' : '按住平移或旋转，中心点击截图')
  }
}
