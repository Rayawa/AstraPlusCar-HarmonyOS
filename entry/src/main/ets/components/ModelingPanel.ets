import { hdsEffect } from '@kit.UIDesignKit';
import { Haptics } from '../services/Haptics';
import { RadarPresentation } from '../services/RadarPresentation';

/** Mode 0: Offline RGB-D room reconstruction preview and live sensor readiness. */
@Component
export struct ModelingPanel {
  @Prop connected: boolean = false;
  @Prop astraReady: boolean = false;
  @Prop lidarReady: boolean = false;
  @Prop frontMm: number | null = null;
  @Prop landscape: boolean = false;
  @State private view3D: boolean = true;
  @State private pressedKey: string = '';

  private buttonEffect(key: string): hdsEffect.HdsEffectBuilder {
    return new hdsEffect.HdsEffectBuilder()
      .pressShadow(this.pressedKey === key ? hdsEffect.PressShadowType.BLEND_WHITE :
        hdsEffect.PressShadowType.NONE)
      .pointLight({
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: { color: '#FFFFFF', intensity: this.pressedKey === key ? 7 : 0, height: 100 }
      });
  }

  @Builder
  private ViewTab(label: string, key: string, target3D: boolean) {
    Text(label)
      .fontSize(this.landscape ? 10 : 11)
      .fontWeight(this.view3D === target3D ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.view3D === target3D ? Color.White :
        (this.landscape ? '#B8C8D2' : $r('app.color.text_secondary')))
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(10)
      .backgroundColor(this.view3D === target3D ? '#9C7CFF' : Color.Transparent)
      .scale({ x: this.pressedKey === key ? 0.96 : 1, y: this.pressedKey === key ? 0.96 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .visualEffect(this.buttonEffect(key).buildEffect())
      .accessibilityText(`${label}${this.view3D === target3D ? '，已选中' : ''}`)
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) { this.pressedKey = key; }
        if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressedKey = ''; }
      })
      .onClick(() => {
        if (this.view3D !== target3D) {
          Haptics.hard();
          this.view3D = target3D;
        }
      })
  }

  @Builder
  private StatChip(label: string, value: string) {
    Column({ space: 1 }) {
      Text(value)
        .fontSize(this.landscape ? 12 : 13)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.landscape ? Color.White : $r('app.color.text_primary'))
        .maxLines(1)
      Text(label)
        .fontSize(10)
        .fontColor(this.landscape ? '#B8C8D2' : $r('app.color.text_secondary'))
        .maxLines(1)
    }
    .layoutWeight(1)
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .backgroundColor(this.landscape ? '#1FFFFFFF' : $r('app.color.input_background'))
    .borderRadius(10)
    .border({ width: 0.5, color: this.landscape ? '#26FFFFFF' : $r('app.color.control_border') })
    .accessibilityGroup(true)
    .accessibilityText(`${label} ${value}`)
  }

  @Builder
  private SensorChip(label: string, online: boolean, detail: string) {
    Row({ space: 5 }) {
      Text('●').fontSize(8).fontColor(online ? '#48EAB0' : '#FF6259')
      Text(label)
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.landscape ? '#D6E2EC' : $r('app.color.text_control'))
        .maxLines(1)
      Blank()
      Text(detail)
        .fontSize(10)
        .fontWeight(FontWeight.Bold)
        .fontColor(online ? '#48EAB0' : (this.landscape ? '#FFB8B3' : $r('app.color.danger_text')))
        .maxLines(1)
    }
    .layoutWeight(1)
    .padding({ left: 9, right: 9, top: 4, bottom: 4 })
    .backgroundColor(this.landscape ? (online ? '#2448EAB0' : '#24FF6259') :
      (online ? $r('app.color.accent_green_soft') : $r('app.color.danger_soft')))
    .borderRadius(10)
    .border({ width: 0.5, color: online ? (this.landscape ? '#5548EAB0' : $r('app.color.accent_green_border')) :
      (this.landscape ? '#55FF6259' : $r('app.color.danger_border')) })
    .accessibilityGroup(true)
    .accessibilityText(`${label} ${detail}`)
  }

  build() {
    Column({ space: 6 }) {
      // Header row
      Row({ space: 8 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.square_stack_3d')).fontSize(15).fontColor(['#9C7CFF'])
        }
        .width(28).height(28)
        .borderRadius(14)
        .backgroundColor('#269C7CFF')

        Column({ space: 1 }) {
          Text('室内三维建模')
            .fontSize(this.landscape ? 13 : 15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.landscape ? Color.White : $r('app.color.text_primary'))
            .maxLines(1)
          Text('704sdi-final-v1')
            .fontSize(10)
            .fontColor(this.landscape ? '#B8C8D2' : $r('app.color.text_secondary'))
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Row({ space: 2 }) {
          this.ViewTab('3D 模型', 'view3d', true)
          this.ViewTab('2D 俯视图', 'view2d', false)
        }
        .padding(2)
        .borderRadius(12)
        .backgroundColor(this.landscape ? '#26FFFFFF' : $r('app.color.input_background'))
        .border({ width: 0.5, color: this.landscape ? '#33FFFFFF' : $r('app.color.control_border') })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 3D / 2D showcase
      Stack({ alignContent: Alignment.Center }) {
        Image(this.view3D ? $r('app.media.room_3d') : $r('app.media.floor_plan'))
          .width('100%').height('100%').objectFit(ImageFit.Contain).draggable(false)
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor('#101822')
      .borderRadius(14)
      .border({ width: 0.5, color: this.landscape ? '#33FFFFFF' : $r('app.color.control_border') })
      .clip(true)
      .accessibilityGroup(true)
      .accessibilityText(this.view3D ? '室内三维重建模型预览' : '室内二维平面俯视图')

      // Real reconstruction stats
      Row({ space: 6 }) {
        this.StatChip('点云', '143万')
        this.StatChip('三角面', '321万')
        this.StatChip('栅格', '5 cm')
      }.width('100%')

      // Live sensor readiness
      Row({ space: 6 }) {
        this.SensorChip('Astra Plus RGB-D', this.connected && this.astraReady,
          this.connected && this.astraReady ? '在线' : '离线')
        this.SensorChip('雷达前方', this.connected && this.lidarReady,
          this.connected && this.lidarReady ? RadarPresentation.rawText(this.frontMm) : '离线')
      }.width('100%')

      // Stage caption per PROJECT-BRIEF.md §2.1
      Text('当前阶段：SSH scan 采集 + 离线 RGB-D 重建；App 实时建图为后续规划')
        .fontSize(10)
        .fontColor(this.landscape ? '#B8C8D2' : $r('app.color.text_secondary'))
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height('100%')
    .padding(10)
    .backgroundColor(this.landscape ? '#CC0B1622' : $r('app.color.panel_background'))
    .borderRadius(18)
    .border({ width: 1, color: this.landscape ? '#33FFFFFF' : $r('app.color.control_border') })
  }
}
