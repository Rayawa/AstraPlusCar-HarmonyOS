import { image } from '@kit.ImageKit';
import { PhonePersonBox } from '../services/PhoneApi';

@Component
export struct PatrolCameraPreview {
  @Link frame: image.PixelMap | undefined;
  @Prop boxes: PhonePersonBox[] = [];
  @State private imageWidth: number = 0;
  @State private imageHeight: number = 0;
  @State private imageLeft: number = 0;
  @State private imageTop: number = 0;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(this.frame).width('100%').height('100%').objectFit(ImageFit.Contain)
        .draggable(false).hitTestBehavior(HitTestMode.None)
        .onComplete((event) => {
          if (!event || event.loadingStatus !== 1 || event.contentWidth <= 0 || event.contentHeight <= 0) { return; }
          const ui = this.getUIContext();
          this.imageWidth = ui.px2vp(event.contentWidth);
          this.imageHeight = ui.px2vp(event.contentHeight);
          this.imageLeft = ui.px2vp(event.contentOffsetX);
          this.imageTop = ui.px2vp(event.contentOffsetY);
        })
      if (this.imageWidth > 0 && this.imageHeight > 0) {
        ForEach(this.boxes, (person: PhonePersonBox) => {
          Stack() {}
            .width((person.box[2] - person.box[0]) * this.imageWidth)
            .height((person.box[3] - person.box[1]) * this.imageHeight)
            .border({ width: 2, color: '#48EAB0' })
            .position({ x: this.imageLeft + person.box[0] * this.imageWidth,
              y: this.imageTop + person.box[1] * this.imageHeight })
          Text(`人员 ${Math.round(person.confidence * 100)}%`)
            .fontSize(10).fontWeight(FontWeight.Bold).fontColor('#48EAB0').width(66).height(17)
            .textAlign(TextAlign.Center).backgroundColor('#E60B1622').borderRadius(3)
            .position({ x: this.imageLeft + Math.min(person.box[0] * this.imageWidth, Math.max(0, this.imageWidth - 66)),
              y: this.imageTop + Math.max(0, person.box[1] * this.imageHeight - 17) })
        }, (person: PhonePersonBox, index: number) => `${index}:${person.box.join(',')}:${person.confidence}`)
      }
    }.width('100%').height('100%').clip(true).hitTestBehavior(HitTestMode.None)
  }
}
