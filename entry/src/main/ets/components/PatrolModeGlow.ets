import { hdsEffect } from '@kit.UIDesignKit';

/** Full-window seamless looping ambient background flow + dual-edge flow light for patrol mode. */
@Component
export struct PatrolModeGlow {
  @State private bgController: hdsEffect.ShaderEffectController = new hdsEffect.ShaderEffectController();
  @State private edgeController: hdsEffect.ShaderEffectController = new hdsEffect.ShaderEffectController();

  aboutToDisappear(): void {
    this.bgController.stop();
    this.edgeController.stop();
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // Layer 1: Continuous ambient UV background flow
      Stack() {}
        .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent).borderRadius(24)
        .backgroundColor(Color.Black)
        .visualEffect(new hdsEffect.HdsEffectBuilder().shaderEffect({
          effectType: hdsEffect.EffectType.UV_BACKGROUND_FLOW_LIGHT,
          animation: { duration: 8000, iterations: -1, autoPlay: true },
          controller: this.bgController,
          params: {
            colorSource: ['#FFB22E', '#0A1A14'],
            colorTarget: ['#48EAB0', '#14120A']
          } as hdsEffect.UVFlowLightColorParam
        }).buildEffect())
        .clip(true)
        .opacity(0.28)
        .blendMode(BlendMode.SCREEN, BlendApplyType.OFFSCREEN)
        .onDisAppear(() => this.bgController.stop())

      // Layer 2: Continuous dual-edge flow light
      Stack() {}
        .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent).borderRadius(24)
        .backgroundColor(Color.Black)
        .visualEffect(new hdsEffect.HdsEffectBuilder().shaderEffect({
          effectType: hdsEffect.EffectType.DUAL_EDGE_FLOW_LIGHT,
          animation: { duration: 4000, iterations: -1, autoPlay: true },
          controller: this.edgeController,
          params: {
            firstEdgeFlowLight: { startPos: 0, endPos: 1.0, color: '#FFB22E' },
            secondEdgeFlowLight: { startPos: 0.5, endPos: 1.5, color: '#48EAB0' }
          }
        }).buildEffect())
        .clip(true)
        .blendMode(BlendMode.SCREEN, BlendApplyType.OFFSCREEN)
        .onDisAppear(() => this.edgeController.stop())
    }
    .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
    .hitTestBehavior(HitTestMode.None)
  }
}
