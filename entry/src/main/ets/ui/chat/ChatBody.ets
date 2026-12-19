import { pasteboard } from '@kit.BasicServicesKit';
import { ChatBlock, ChatRun } from './ChatSession';

@Component
export struct ChatBody {
  @ObjectLink block: ChatBlock;
  @Prop dark: boolean = false;
  onLink: (id: string) => void = () => {};

  private ink(): string {
    return this.dark ? '#F1F1F1' : '#181818';
  }

  private surface(): string {
    return this.dark ? '#2E2E2E' : '#F3F3F3';
  }

  private copyCode(): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.block.content.text);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.getUIContext().getPromptAction().showToast({ message: '已复制代码' });
    });
  }

  @Builder
  private prose() {
    Text() {
      ForEach(this.block.content.runs, (run: ChatRun) => {
        if (run.action.length > 0) {
          Span(run.text).fontColor(this.dark ? '#8FC9FF' : '#126AB0')
            .decoration({ type: TextDecorationType.Underline })
            .onClick(() => this.onLink(run.action))
        } else if (run.style === 'code' || run.style === 'math') {
          Span(run.text).fontFamily('monospace').fontSize(15)
            .fontColor(this.dark ? '#D7D7D7' : '#38434F')
        } else if (run.style === 'bold') {
          Span(run.text).fontWeight(FontWeight.Bold)
        } else if (run.style === 'italic') {
          Span(run.text).fontStyle(FontStyle.Italic)
        } else {
          Span(run.text)
        }
      })
    }
    .fontSize(this.block.content.kind === 'heading' ? 20 : 16)
    .fontWeight(this.block.content.kind === 'heading' ? FontWeight.Bold : FontWeight.Regular)
    .lineHeight(this.block.content.kind === 'heading' ? 30 : 25)
    .fontColor(this.ink()).copyOption(CopyOptions.LocalDevice)
  }

  @Builder
  private wideBlock() {
    Column() {
      if (this.block.content.kind === 'code') {
        Row() {
          Text('代码').fontSize(13).fontColor(this.dark ? '#B1B1B1' : '#606060')
          Blank()
          Button({ type: ButtonType.Normal }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.rectangle_on_rectangle')).fontSize(14).fontColor([this.ink()])
              Text('复制').fontSize(13).fontColor(this.ink())
            }
          }
          .height(36).padding({ left: 8, right: 8 }).borderRadius(10)
          .backgroundColor(Color.Transparent).onClick(() => this.copyCode())
        }.width('100%').padding({ left: 14, right: 6 })
      }
      Scroll() {
        Text(this.block.content.text).fontFamily('monospace')
          .fontSize(this.block.content.kind === 'math' ? 17 : 14).lineHeight(22)
          .fontColor(this.ink()).copyOption(CopyOptions.LocalDevice)
          .padding({ left: 14, right: 14, bottom: 14, top: this.block.content.kind === 'code' ? 4 : 14 })
      }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Auto)
    }.width('100%').backgroundColor(this.surface()).borderRadius(15).clip(true)
  }

  build() {
    Column() {
      if (this.block.content.kind === 'user') {
        Row() {
          Column() {
            this.prose()
          }
          .constraintSize({ maxWidth: '87%' }).padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .backgroundColor(this.surface()).borderRadius(22)
        }.width('100%').justifyContent(FlexAlign.End).margin({ top: 14, bottom: 10 })
      } else if (this.block.content.kind === 'code' || this.block.content.kind === 'table' ||
        this.block.content.kind === 'math') {
        this.wideBlock()
      } else if (this.block.content.kind === 'quote') {
        Row() {
          this.prose()
        }.width('100%').padding({ left: 12 }).border({ width: { left: 3 }, color: this.dark ? '#595959' : '#DADADA' })
      } else {
        this.prose()
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
