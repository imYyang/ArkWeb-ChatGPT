import { curves } from '@kit.ArkUI';
import { animateAt120Hz } from '../../core/performance/FrameRateHelper';
import { ChatBlock, ChatChoice, ChatSession } from './ChatSession';
import { ChatBody } from './ChatBody';
import { chatDrawerWidth } from '../shell/ChatSidebar';

@Component
export struct NativeChat {
  @ObjectLink session: ChatSession;
  @Link drawerProgress: number;
  @Prop screenWidth: number = 0;
  private draggingHistory: boolean = false;
  @Prop dark: boolean = false;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @StorageProp('ime.heightPx') private imeHeight: number = 0;
  onCommand: (kind: string, value: string) => void = () => {};
  onSettings: () => void = () => {};
  private scroller: Scroller = new Scroller();
  private input: TextAreaController = new TextAreaController();
  @State private following: boolean = true;
  @State private transitionOpacity: number = 1;

  private ink(): string {
    return this.dark ? '#F5F5F5' : '#171717';
  }

  private paper(): string {
    return this.dark ? '#171717' : '#FFFFFF';
  }

  private surface(): string {
    return this.dark ? '#292929' : '#F4F4F4';
  }

  aboutToAppear(): void {
    this.session.onContent = (changed: boolean): void => {
      if (changed) {
        this.following = true;
        this.transitionOpacity = 0.6;
        animateAt120Hz(this.getUIContext(), 180, curves.cubicBezierCurve(0.2, 0.8, 0.2, 1), () => {
          this.transitionOpacity = 1;
        });
      }
      this.followTail();
    };
  }

  aboutToDisappear(): void {
    this.session.onContent = () => {};
  }

  private followTail(): void {
    if (this.following && this.session.count > 0) {
      this.scroller.scrollToIndex(this.session.count - 1, false, ScrollAlign.END);
    }
  }

  private command(kind: string, value: string = ''): void {
    if (kind === 'send') { this.following = true; }
    if (kind === 'history' || kind === 'model' || kind === 'attach' || kind === 'new') {
      this.input.stopEditing();
    }
    this.onCommand(kind, value);
  }

  private finishHistory(commit: boolean): void {
    if (!this.draggingHistory) { return; }
    this.draggingHistory = false;
    if (commit) {
      this.command('history');
    } else {
      animateAt120Hz(this.getUIContext(), 170, curves.cubicBezierCurve(0.2, 0.8, 0.2, 1), () => {
        this.drawerProgress = 0;
      });
    }
  }

  @Builder
  private icon(icon: Resource, name: string, action: string) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(icon).fontSize(21).fontColor([this.ink()])
    }
    .height(42).width(42).backgroundColor(Color.Transparent)
    .accessibilityText(name).onClick(() => this.command(action))
  }

  @Builder
  private header() {
    Row({ space: 2 }) {
      if (this.session.history) {
        this.icon($r('sys.symbol.line_3_horizontal'), '历史对话', 'history')
      }
      Button({ type: ButtonType.Normal }) {
        Row({ space: 5 }) {
          Text(this.session.model || 'ChatGPT').fontSize(18).fontWeight(FontWeight.Medium)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor(this.ink()).flexShrink(1)
          if (this.session.model) {
            SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(13).fontColor([this.ink()])
          }
        }
      }
      .padding({ left: 8, right: 8 }).height(40).borderRadius(20).constraintSize({ maxWidth: '55%' })
      .backgroundColor(Color.Transparent).onClick(() => {
        if (this.session.model) { this.command('model'); }
      })
      Blank()
      this.icon($r('sys.symbol.square_and_pencil'), '新聊天', 'new')
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.gearshape')).fontSize(21).fontColor([this.ink()])
      }.height(42).width(42).backgroundColor(Color.Transparent).accessibilityText('应用设置')
      .onClick(() => { this.input.stopEditing(); this.onSettings(); })
    }.height(54).width('100%').padding({ left: 8, right: 8 })
  }

  @Builder
  private conversation() {
    Stack({ alignContent: Alignment.Bottom }) {
      List({ scroller: this.scroller, space: 12 }) {
        LazyForEach(this.session.feed, (item: ChatBlock) => {
          ListItem() {
            ChatBody({ block: item, dark: this.dark, onLink: (id: string) => this.command('link', id) })
          }
        }, (item: ChatBlock): string => item.content.key)
        if (this.session.generating) {
          ListItem() {
            LoadingProgress().height(20).width(20).color(this.ink()).accessibilityText('正在生成')
          }
        }
      }
      .width('100%').height('100%').padding({ left: 18, right: 18 }).cachedCount(6)
      .contentStartOffset(8).contentEndOffset(18).scrollBar(BarState.Auto)
      .onWillScroll((offset: number, state: ScrollState) => {
        if (offset < 0 && state === ScrollState.Scroll) { this.following = false; }
      })
      .onReachEnd(() => { this.following = true; })
      .onAppear(() => this.followTail())
      .onAreaChange(() => this.followTail())
      .opacity(this.transitionOpacity)
      if (this.session.count === 0 && !this.session.generating) {
        Column() {
          if (this.session.path.includes('/c/')) {
            LoadingProgress().width(28).height(28).color(this.ink())
          } else {
            Text('有什么可以帮忙的？').fontSize(26).fontWeight(FontWeight.Medium)
              .fontColor(this.ink()).textAlign(TextAlign.Center)
          }
        }.width('100%').height('100%').justifyContent(FlexAlign.Center)
      }
      if (!this.following) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_down')).fontSize(18).fontColor([this.ink()])
        }
        .width(38).height(38).backgroundColor(this.paper())
        .border({ width: 0.7, color: this.dark ? '#535353' : '#DADADA' }).margin({ bottom: 12 })
        .accessibilityText('回到底部').onClick(() => { this.following = true; this.followTail(); })
      }
    }
    .layoutWeight(1).width('100%')
    .parallelGesture(PanGesture({ direction: PanDirection.Right, distance: 10 })
      .onActionStart((e: GestureEvent) => {
        this.draggingHistory = this.session.history && e.fingerList[0].localX - e.offsetX <= 48 &&
          e.offsetX > Math.abs(e.offsetY) * 1.5;
      })
      .onActionUpdate((e: GestureEvent) => {
        if (this.draggingHistory) {
          this.drawerProgress = Math.max(0, Math.min(1, e.offsetX / chatDrawerWidth(this.screenWidth)));
        }
      })
      .onActionEnd((e: GestureEvent) => {
        this.finishHistory(this.drawerProgress >= 0.25 || e.velocityX > 600);
      })
      .onActionCancel(() => this.finishHistory(false)))
  }

  @Builder
  private submit() {
    if (this.session.generating || this.session.draft.trim().length > 0 || this.session.files.length > 0) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph(this.session.generating ? $r('sys.symbol.square_fill') : $r('sys.symbol.arrow_up'))
          .fontSize(this.session.generating ? 15 : 21).fontColor([this.paper()])
      }
      .width(38).height(38).backgroundColor(this.ink()).margin({ bottom: 3 })
      .accessibilityText(this.session.generating ? '停止生成' : '发送')
      .onClick(() => {
        if (this.session.generating) { this.command('stop'); }
        else { this.command('send', this.session.draft); }
      })
    } else if (this.session.voice) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.waveform')).fontSize(20).fontColor([this.paper()])
      }.width(38).height(38).margin({ bottom: 3 }).backgroundColor(this.ink())
      .accessibilityText('语音模式').onClick(() => this.command('voice'))
    }
  }

  @Builder
  private composer() {
    Column({ space: 4 }) {
      if (this.session.files.length > 0) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.session.files, (name: string, index: number) => {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.paperclip')).fontSize(15).fontColor([this.ink()])
                  Text(name).fontSize(14).fontColor(this.ink()).maxLines(1).constraintSize({ maxWidth: 165 })
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  SymbolGlyph($r('sys.symbol.xmark')).fontSize(12).fontColor([this.ink()])
                }
              }
              .height(34).backgroundColor(this.paper()).accessibilityText('移除 ' + name)
              .onClick(() => this.command('remove', String(index)))
            })
          }
        }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      }
      Row({ space: 4 }) {
        if (this.session.attach) {
          this.icon($r('sys.symbol.plus'), '附件和工具', 'attach')
        }
        TextArea({ controller: this.input, text: this.session.draft, placeholder: '询问 ChatGPT' })
          .layoutWeight(1).fontSize(17).fontColor(this.ink()).backgroundColor(Color.Transparent)
          .placeholderColor(this.dark ? '#A4A4A4' : '#747474').padding({ top: 10, bottom: 10, left: 6, right: 4 })
          .constraintSize({ minHeight: 44, maxHeight: 150 })
          .onChange((value: string) => { this.session.draft = value; })
        this.submit()
      }.width('100%').alignItems(VerticalAlign.Bottom)
    }
    .width('100%').padding({ left: 6, right: 8, top: 5, bottom: 5 })
    .backgroundColor(this.surface()).borderRadius(27)
  }

  @Builder
  private choiceSheet() {
    Column() {}
      .width('100%').height('100%').backgroundColor('#50000000')
      .onClick(() => this.command('dismiss'))
    Column() {
      Row() {
        Text(this.session.menu === 'model' ? '选择模型' : this.session.menu === 'attach' ? '附件和工具' :
          this.session.menu === 'settings' ? 'ChatGPT 设置' : '个人中心')
          .fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.ink())
        Blank()
        this.icon($r('sys.symbol.xmark'), '关闭', 'dismiss')
      }.width('100%').height(54)
      List({ space: 2 }) {
        ForEach(this.session.options, (option: ChatChoice) => {
          ListItem() {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 10 }) {
                Text(option.title).layoutWeight(1).fontSize(16).fontColor(this.ink()).lineHeight(23)
                if (option.toggle) {
                  Toggle({ type: ToggleType.Switch, isOn: option.selected })
                    .hitTestBehavior(HitTestMode.None)
                } else if (option.selected) {
                  SymbolGlyph($r('sys.symbol.checkmark')).fontSize(17).fontColor([this.ink()])
                }
              }.width('100%')
            }
            .width('100%').constraintSize({ minHeight: 48 }).height('auto')
            .padding({ top: 12, bottom: 12, left: 12, right: 12 }).borderRadius(14)
            .backgroundColor(option.selected ? this.surface() : Color.Transparent)
            .onClick(() => this.command('option', option.id))
          }
        }, (option: ChatChoice): string => option.id + option.title + String(option.selected))
      }.width('100%').constraintSize({ maxHeight: '60%' }).scrollBar(BarState.Auto)
    }
    .width('100%').backgroundColor(this.paper()).borderRadius({ topLeft: 26, topRight: 26 })
    .padding({ left: 18, right: 18, top: 10, bottom: this.bottomInset + 14 })
    .transition(TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: 200, curve: Curve.EaseOut }))
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.header()
        this.conversation()
        Column() { this.composer() }.width('100%').padding({ left: 12, right: 12 })
      }
      .width('100%').height('100%').backgroundColor(this.paper())
      .padding({ top: this.topInset, bottom: Math.max(this.bottomInset, this.getUIContext().px2vp(this.imeHeight)) + 10 })
      if (this.session.menu.length > 0) {
        this.choiceSheet()
      }
    }
    .width('100%').height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
  }
}
