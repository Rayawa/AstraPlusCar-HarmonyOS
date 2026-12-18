import { hdsEffect } from '@kit.UIDesignKit';

/** Native edge shader on a full-window surface; screen blending removes the black base. */
@Component
export struct VoiceModeGlow {
  @State private controller: hdsEffect.ShaderEffectController = new hdsEffect.ShaderEffectController();
  private startTimer: number = -1;

  aboutToDisappear(): void {
    if (this.startTimer >= 0) { clearTimeout(this.startTimer); }
    this.controller.stop();
  }

  build() {
    Stack() {}
      .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent).borderRadius(24)
      .backgroundColor(Color.Black)
      .visualEffect(new hdsEffect.HdsEffectBuilder().shaderEffect({
        effectType: hdsEffect.EffectType.DUAL_EDGE_FLOW_LIGHT,
        animation: { duration: 4000, iterations: -1, autoPlay: false },
        controller: this.controller,
        params: {
          firstEdgeFlowLight: { startPos: 0, endPos: 1, color: '#1AD0F1' },
          secondEdgeFlowLight: { startPos: 0.5, endPos: 1.5, color: '#FFA4E5' }
        }
      }).buildEffect())
      .clip(true)
      .blendMode(BlendMode.SCREEN, BlendApplyType.FAST)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
      .hitTestBehavior(HitTestMode.None)
      .onAppear(() => {
        this.startTimer = setTimeout(() => { this.startTimer = -1; this.controller.play(); }, 120);
      })
  }
}
