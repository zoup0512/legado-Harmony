import { BookCoverLogic } from '../../common/utils/BookCoverLogic'

const TITLE_LEFT_INSET = 0.14
const TITLE_RIGHT_INSET = 0.04

/**
 * 书籍封面：用户自定义封面 > 书内封面 > 文字封面（书名 + 作者）
 */
@Component
export default struct BookCover {
  @Prop @Watch('onSourceChanged') coverUrl: string = ''
  @Prop @Watch('onSourceChanged') customCoverUrl: string = ''
  @Prop bookName: string = ''
  @Prop author: string = ''
  @Prop coverWidth: number = 60
  @Prop coverHeight: number = 80
  @Prop radius: number = 4
  @State loadFailed: boolean = false

  onSourceChanged(): void {
    this.loadFailed = false
  }

  build() {
    Stack() {
      if (!this.loadFailed && this.imageSource().length > 0) {
        Image(this.imageSource())
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .draggable(false)
          .onError(() => {
            this.loadFailed = true
          })
      } else {
        this.TextCover()
      }
    }
    .width(this.coverWidth)
    .height(this.coverHeight)
    .borderRadius(this.radius)
    .clip(true)
  }

  private imageSource(): string {
    return BookCoverLogic.imageSourceOf(this.customCoverUrl, this.coverUrl)
  }

  private titleFontSize(): number {
    const baseSize = Math.max(8, this.coverWidth * 0.15)
    const minSize = Math.max(8, baseSize * 0.85)
    const words = BookCoverLogic.displayTitleOf(this.bookName).match(/[A-Za-z0-9]+/g)
    if (!words || minSize === baseSize) return baseSize

    const ui = this.getUIContext()
    const availablePx = ui.vp2px(this.coverWidth * (1 - TITLE_LEFT_INSET - TITLE_RIGHT_INSET))
    const measure = ui.getMeasureUtils()
    let fontSize = baseSize
    for (const word of words) {
      // 给英文词后的断行空格留出宽度，仅在小幅缩字即可保住整词时调整。
      const wordPx = measure.measureText({ textContent: word + ' ', fontSize: baseSize, fontWeight: 600 })
      if (wordPx > availablePx) {
        const fitSize = baseSize * (availablePx - 1) / wordPx
        if (fitSize >= minSize) fontSize = Math.min(fontSize, fitSize)
      }
    }
    return fontSize
  }

  @Builder
  TextCover() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 书脊高光
      Row()
        .width(Math.max(2, this.coverWidth * 0.05))
        .height('100%')
        .backgroundColor('rgba(255,255,255,0.18)')
        .margin({ left: this.coverWidth * 0.07 })
      Column() {
        Text(BookCoverLogic.displayTitleOf(this.bookName))
          .fontSize(this.titleFontSize())
          .fontWeight(600)
          .lineHeight(Math.max(10, this.coverWidth * 0.2))
          .fontColor('#FFFFFF')
          .width('100%')
          .textAlign(TextAlign.Center)
          .wordBreak(WordBreak.BREAK_WORD)
          .lineBreakStrategy(LineBreakStrategy.BALANCED)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        // 暂时隐藏封面作者显示，需要时恢复下方注释代码
        // Blank()
        // if (this.author.trim().length > 0 && this.coverWidth >= 50) {
        //   Text(this.author.trim())
        //     .fontSize(Math.max(7, this.coverWidth * 0.1))
        //     .fontColor('rgba(255,255,255,0.75)')
        //     .maxLines(1)
        //     .textOverflow({ overflow: TextOverflow.Ellipsis })
        // }
      }
      .justifyContent(FlexAlign.Center)
      .width('100%')
      .height('100%')
      .padding({
        left: this.coverWidth * TITLE_LEFT_INSET,
        right: this.coverWidth * TITLE_RIGHT_INSET,
        top: this.coverHeight * 0.1,
        bottom: this.coverHeight * 0.1
      })
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      angle: 160,
      colors: [[BookCoverLogic.paletteOf(this.bookName)[0], 0], [BookCoverLogic.paletteOf(this.bookName)[1], 1]]
    })
  }
}
