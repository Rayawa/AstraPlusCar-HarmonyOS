import { HdsVisualComponent, HdsSceneController, HdsSceneType } from '@kit.UIDesignKit';

/** An input-transparent full-window HDS visual scene, independent of the driving layout. */
@Component
export struct PatrolModeGlow {
  @State private controller: HdsSceneController = new HdsSceneController().setSceneParams({
    backgroundMaskColors: ['#18FFB22E', '#1848EAB0'],
    firstEdgeFlowLight: { startPos: 0, endPos: 1, color: '#FFB22E' },
    secondEdgeFlowLight: { startPos: 0.5, endPos: 1.5, color: '#48EAB0' }
  });

  build() {
    HdsVisualComponent()
      .scene(HdsSceneType.DUAL_EDGE_FLOW_LIGHT_WITH_BACKGROUND_MASK, this.controller)
      .width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
      .borderRadius(24).clip(true)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.ALL])
      .hitTestBehavior(HitTestMode.None)
      .onAppear(() => this.controller.start())
      .onDisAppear(() => this.controller.stop())
  }
}
