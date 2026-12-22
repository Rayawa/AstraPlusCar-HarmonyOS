import { hdsEffect } from '@kit.UIDesignKit';
import { Haptics } from '../services/Haptics';

@Component
export struct VoiceControlPanel {
  @Prop listening: boolean = false;
  @Prop connected: boolean = false;
  @Prop previewReady: boolean = false;
  @Prop transcript: string = '';
  @Prop command: string = '';
  @Prop plan: string = '';
  @Prop compact: boolean = false;
  @Prop captureBusy: boolean = false;
  @Prop needsConfirmation: boolean = false;
  @Prop parsing: boolean = false;
  @State private flowController: hdsEffect.ShaderEffectController = new hdsEffect.ShaderEffectController();
  @State private pressedBtn: string = '';
  onConfirm: () => void = () => {};
  onCancel: () => void = () => {};
  onCapture: () => void = () => {};
  onToggleListening: () => void = () => {};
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

  private titleText(): string {
    if (this.parsing) { return '语音控制 · 正在理解'; }
    if (this.listening) { return '语音控制 · 正在聆听'; }
    if (!this.connected) { return '语音控制 · 未连接小车'; }
    if (!this.previewReady) { return '语音控制 · 等待视频画面'; }
    return '语音控制 · 麦克风已暂停';
  }

  build() {
    Column({ space: this.compact ? 6 : 8 }) {
      Row({ space: 6 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph(this.listening ? $r('sys.symbol.mic') : $r('sys.symbol.mic_slash'))
            .fontSize(this.compact ? 14 : 18)
            .fontColor([this.listening ? '#1AD0F1' : (this.connected ? '#62E6A7' : '#B8C8D2')])
        }
        .width(this.compact ? 28 : 32).height(this.compact ? 28 : 32)
        .borderRadius(this.compact ? 14 : 16)
        .backgroundColor(this.listening ? '#261AD0F1' : (this.compact ? '#22FFFFFF' : $r('app.color.input_background')))
        .scale({ x: this.pressedBtn === 'mic_badge' ? 0.94 : 1, y: this.pressedBtn === 'mic_badge' ? 0.94 : 1 })
        .animation({ duration: 120, curve: Curve.EaseOut })
        .visualEffect(this.btnEffect('mic_badge').buildEffect())
        .accessibilityText(this.listening ? '暂停麦克风' : '开启麦克风')
        .onTouch((event: TouchEvent) => {
          if (this.compact && this.connected) {
            if (event.type === TouchType.Down) { this.pressedBtn = 'mic_badge'; }
            if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedBtn = ''; }
          }
        })
        .onClick(() => {
          if (this.compact && this.connected && (this.listening || this.previewReady)) {
            this.onToggleListening();
          }
        })
        if (this.parsing) { LoadingProgress().width(16).height(16).color('#1AD0F1') }
        Text(this.titleText())
          .fontSize(this.compact ? 12 : 15).fontWeight(FontWeight.Bold)
          .fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%').alignItems(VerticalAlign.Center)

      if (!this.compact) {
        Row({ space: 8 }) {
          if (!this.connected) {
            Button('连接小车').height(38).layoutWeight(1).fontSize(13)
              .fontWeight(FontWeight.Bold).fontColor(Color.White)
              .backgroundColor($r('app.color.accent_green')).borderRadius(11)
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
            Button() {
              Row({ space: 6 }) {
                SymbolGlyph(this.listening ? $r('sys.symbol.mic') : $r('sys.symbol.mic_slash'))
                  .fontSize(16)
                  .fontColor([this.listening ? '#0A1822' : $r('app.color.text_primary')])
                Text(this.listening ? '暂停麦克风' : '开启麦克风')
                  .fontSize(13).fontWeight(FontWeight.Bold)
                  .fontColor(this.listening ? '#0A1822' : $r('app.color.text_primary'))
              }.justifyContent(FlexAlign.Center)
            }
            .height(38).layoutWeight(1)
            .backgroundColor(this.listening ? '#1AD0F1' : $r('app.color.input_background'))
            .borderRadius(11)
            .border({ width: 1, color: this.listening ? '#1AD0F1' : $r('app.color.control_border') })
            .enabled(this.listening || this.previewReady)
            .scale({ x: this.pressedBtn === 'mic' ? 0.96 : 1, y: this.pressedBtn === 'mic' ? 0.96 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .visualEffect(this.btnEffect('mic').buildEffect())
            .accessibilityText(this.listening ? '暂停麦克风' : '开启麦克风')
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.pressedBtn = 'mic'; }
              if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedBtn = ''; }
            })
            .onClick(() => this.onToggleListening())
          }
        }.width('100%')
      }

      Column({ space: 3 }) {
        Text('识别到的语音').fontSize(10).fontColor(this.compact ? '#B8C8D2' : $r('app.color.text_secondary'))
        Text(this.transcript.length > 0 ? this.transcript :
          (this.listening ? '请说出指令…' : '开启麦克风后可说“去门口拍照”“回家”或其他控制指令'))
          .fontSize(this.compact ? 13 : 16).fontWeight(FontWeight.Medium)
          .fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%').alignItems(HorizontalAlign.Start)
        .accessibilityGroup(true)

      if (this.plan.length > 0) {
        Column({ space: 3 }) {
          Text('理解后的步骤').fontSize(10)
            .fontColor(this.compact ? '#B8C8D2' : $r('app.color.text_secondary'))
          Text(this.plan).fontSize(this.compact ? 11 : 13)
            .fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
        }.width('100%').padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(this.compact ? '#221AD0F1' : $r('app.color.input_background'))
          .borderRadius(10).alignItems(HorizontalAlign.Start)
          .accessibilityGroup(true)
      }

      if (this.needsConfirmation) {
        Row({ space: 8 }) {
          Button('执行以上步骤').height(36).layoutWeight(1).fontSize(12).fontWeight(FontWeight.Bold)
            .fontColor(Color.White).backgroundColor('#267A59').borderRadius(11)
            .scale({ x: this.pressedBtn === 'confirm' ? 0.96 : 1, y: this.pressedBtn === 'confirm' ? 0.96 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .visualEffect(this.btnEffect('confirm').buildEffect())
            .accessibilityText('执行以上步骤')
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.pressedBtn = 'confirm'; }
              if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedBtn = ''; }
            })
            .onClick(() => { Haptics.hard(); this.onConfirm(); })
          Button('取消').height(36).layoutWeight(1).fontSize(12)
            .fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
            .backgroundColor(this.compact ? '#44FFFFFF' : $r('app.color.input_background'))
            .borderRadius(11)
            .scale({ x: this.pressedBtn === 'cancel' ? 0.96 : 1, y: this.pressedBtn === 'cancel' ? 0.96 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .visualEffect(this.btnEffect('cancel').buildEffect())
            .accessibilityText('取消计划')
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.pressedBtn = 'cancel'; }
              if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedBtn = ''; }
            })
            .onClick(() => { Haptics.hard(); this.onCancel(); })
        }.width('100%')
      }

      Column({ space: 2 }) {
        Text('执行状态').fontSize(10).fontColor(this.compact ? '#B8C8D2' : $r('app.color.text_secondary'))
        Text(this.command.length > 0 ? this.command : (this.listening ? '等待指令' : '麦克风已暂停'))
          .fontSize(this.compact ? 12 : 14).fontWeight(FontWeight.Medium)
          .fontColor(this.compact ? '#1AD0F1' : $r('app.color.accent_green_text'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%').alignItems(HorizontalAlign.Start)
        .accessibilityGroup(true)

      if (!this.compact) {
        Text('可以说：慢慢往前开两秒，再右转一秒；复杂计划确认后执行，停车随时可用。')
          .fontSize(10).fontColor($r('app.color.text_secondary')).width('100%')
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%').padding(this.compact ? 11 : 12).borderRadius(18)
    .backgroundColor(this.compact ? '#CC0B1622' : $r('app.color.panel_background'))
    .border({ width: 1, color: this.listening ? '#771AD0F1' :
      (this.compact ? '#33FFFFFF' : $r('app.color.control_border')) })
    .clip(true)
    .visualEffect(new hdsEffect.HdsEffectBuilder().shaderEffect({
      effectType: hdsEffect.EffectType.DUAL_EDGE_FLOW_LIGHT,
      animation: { duration: 4000, iterations: -1, autoPlay: true },
      controller: this.flowController,
      params: {
        firstEdgeFlowLight: { startPos: 0, endPos: 1.0, color: '#1AD0F1' },
        secondEdgeFlowLight: { startPos: 0.5, endPos: 1.5, color: '#FFA4E5' }
      }
    }).buildEffect())
    .onDisAppear(() => this.flowController.stop())
  }
}
