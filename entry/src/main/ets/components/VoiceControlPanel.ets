@Component
export struct VoiceControlPanel {
  @Prop listening: boolean = false;
  @Prop transcript: string = '';
  @Prop command: string = '';
  @Prop plan: string = '';
  @Prop compact: boolean = false;
  @Prop captureBusy: boolean = false;
  @Prop needsConfirmation: boolean = false;
  @Prop parsing: boolean = false;
  onConfirm: () => void = () => {};
  onCancel: () => void = () => {};
  onCapture: () => void = () => {};

  build() {
    Column({ space: this.compact ? 5 : 10 }) {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.mic')).fontSize(this.compact ? 16 : 22).fontColor(['#62E6A7'])
        if (this.parsing) { LoadingProgress().width(16).height(16).color('#62E6A7') }
        Text(this.parsing ? '语音控制 · 正在理解' : (this.listening ? '语音控制 · 正在聆听' : '语音控制 · 启动中…'))
          .fontSize(this.compact ? 12 : 15).fontWeight(FontWeight.Bold)
          .fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!this.compact) {
        Button(this.captureBusy ? '保存中' : '截图').height(32).fontSize(12)
          .fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
          .backgroundColor(this.compact ? '#440A84FF' : $r('app.color.input_background'))
          .enabled(!this.captureBusy).onClick(() => this.onCapture())
        }
      }.width('100%')
      Column({ space: 4 }) {
        Text('识别到的语音').fontSize(10).fontColor(this.compact ? '#B8C8D2' : $r('app.color.text_secondary'))
        Text(this.transcript.length > 0 ? this.transcript : '请说出指令…')
          .fontSize(this.compact ? 13 : 17).fontWeight(FontWeight.Medium)
          .fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
      }.width('100%').alignItems(HorizontalAlign.Start)
      if (this.plan.length > 0) {
        Column({ space: 4 }) {
          Text('理解后的步骤').fontSize(10)
            .fontColor(this.compact ? '#B8C8D2' : $r('app.color.text_secondary'))
          Text(this.plan).fontSize(this.compact ? 10 : 12)
            .fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
      if (this.needsConfirmation) {
        Row({ space: 8 }) {
          Button('执行以上步骤').height(36).layoutWeight(1).fontSize(12).fontColor(Color.White)
            .backgroundColor('#267A59').onClick(() => this.onConfirm())
          Button('取消').height(36).layoutWeight(1).fontSize(12).fontColor(this.compact ? Color.White : $r('app.color.text_primary'))
            .backgroundColor(this.compact ? '#44000000' : $r('app.color.input_background'))
            .onClick(() => this.onCancel())
        }.width('100%')
      }
      Column({ space: 4 }) {
        Text('执行状态').fontSize(10).fontColor(this.compact ? '#B8C8D2' : $r('app.color.text_secondary'))
        Text(this.command.length > 0 ? this.command : '等待指令')
          .fontSize(this.compact ? 12 : 14).fontWeight(FontWeight.Medium)
          .fontColor(this.compact ? '#62E6A7' : $r('app.color.accent_green_text'))
      }.width('100%').alignItems(HorizontalAlign.Start)
      Text(this.compact ? '支持自然表达；复杂计划核对后执行，含糊时会追问。停车随时可用。' :
        '可以说：帮我慢慢往前开两秒，再右转一秒\n复杂计划核对后执行，缺少时长会追问；停车随时可用。')
        .fontSize(this.compact ? 9 : 11).fontColor(this.compact ? '#B8C8D2' : $r('app.color.text_secondary'))
        .width('100%')
      Text('本地动作默认 2 秒；自然表达需明确时长。每步 0.5–10 秒，每组≤8步/30秒；确认限时15秒')
        .fontSize(this.compact ? 9 : 10).fontColor(this.compact ? '#B8C8D2' : $r('app.color.text_secondary'))
        .width('100%').maxLines(2)
    }
    .width('100%').padding(this.compact ? 12 : 16).borderRadius(18)
    .backgroundColor(this.compact ? '#B30B1B28' : $r('app.color.panel_background'))
    .border({ width: 1, color: '#7762E6A7' })
  }
}
