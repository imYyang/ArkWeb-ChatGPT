import { curves } from '@kit.ArkUI';
import { animateAt120Hz } from '../../core/performance/FrameRateHelper';

interface SidebarRow {
  id: string;
  title: string;
  kind: string;
  selected: boolean;
  pinned: boolean;
  menu: string;
}

interface SidebarContent {
  rows: SidebarRow[];
  profile: string;
  search: boolean;
}

/** 只为可见会话和相邻行创建 ArkUI 节点。 */
class SidebarRows implements IDataSource {
  private rows: SidebarRow[] = [];
  private listeners: Set<DataChangeListener> = new Set<DataChangeListener>();

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): SidebarRow {
    return this.rows[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    this.listeners.add(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners.delete(listener);
  }

  replace(rows: SidebarRow[]): void {
    this.rows = rows;
    this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded());
  }
}

export function chatDrawerWidth(screenWidth: number): number {
  return Math.min(360, screenWidth * 0.8);
}

function sidebarSymbol(kind: string): Resource {
  switch (kind) {
    case 'library': return $r('sys.symbol.rectangle_stack');
    case 'images': return $r('sys.symbol.picture');
    case 'apps': return $r('sys.symbol.puzzle');
    case 'project': return $r('sys.symbol.folder');
    case 'createProject': return $r('sys.symbol.folder_badge_plus');
    case 'more': return $r('sys.symbol.more');
    default: return $r('sys.symbol.square_grid_2x2');
  }
}

@Component
export struct ChatSidebar {
  @Link progress: number;
  @Prop @Watch('readSidebar') payload: string = '';
  @Prop dark: boolean = false;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop screenWidth: number = 0;
  onAction: (id: string) => void = () => {};
  private rows: SidebarRows = new SidebarRows();
  @State private profile: string = '';
  @State private hasSearch: boolean = false;
  @State private empty: boolean = true;

  aboutToAppear(): void {
    this.readSidebar();
  }

  private readSidebar(): void {
    const content: SidebarContent = this.payload.length > 0 ? JSON.parse(this.payload) :
      { rows: [], profile: '', search: false };
    this.profile = content.profile;
    this.hasSearch = content.search;
    this.empty = content.rows.length === 0;
    this.rows.replace(content.rows);
  }

  private ink(): string {
    return this.dark ? '#F5F5F5' : '#171717';
  }

  private muted(): string {
    return this.dark ? '#ADADAD' : '#686868';
  }

  private settleOpen(): void {
    animateAt120Hz(this.getUIContext(), 180, curves.cubicBezierCurve(0.2, 0.8, 0.2, 1), () => {
      this.progress = 1;
    });
  }

  @Builder
  private iconButton(icon: Resource, label: string, action: string) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(icon).fontSize(20).fontColor([this.ink()])
    }
    .width(40).height(40).backgroundColor(Color.Transparent)
    .accessibilityText(label)
    .onClick(() => this.onAction(action))
  }

  @Builder
  private titleBar() {
    Row({ space: 4 }) {
      Text('ChatGPT').fontSize(23).fontWeight(FontWeight.Bold).fontColor(this.ink()).layoutWeight(1)
      if (this.hasSearch) {
        this.iconButton($r('sys.symbol.magnifyingglass'), '搜索聊天', 'search')
      }
      this.iconButton($r('sys.symbol.close_sidebar'), '关闭侧栏', 'close')
    }
    .height(56).width('100%').padding({ left: 18, right: 8 })
  }

  @Builder
  private item(row: SidebarRow) {
    if (row.kind === 'section') {
      Text(row.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.muted())
        .width('100%').padding({ left: 12, top: 20, bottom: 8 })
    } else {
      Row() {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 10 }) {
            if (row.kind !== 'chat') {
              SymbolGlyph(sidebarSymbol(row.kind)).fontSize(20).fontColor([this.ink()])
            }
            Text(row.title).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontSize(16).fontColor(this.ink())
            if (row.pinned) {
              SymbolGlyph($r('sys.symbol.pin')).fontSize(15).fontColor([this.muted()])
            }
          }.width('100%')
        }
        .layoutWeight(1).height(46).padding({ left: 12, right: 6 }).borderRadius(12)
        .backgroundColor(Color.Transparent).onClick(() => this.onAction(row.id))
        if (row.menu.length > 0) {
          this.iconButton($r('sys.symbol.more'), row.title + ' 的操作', row.menu)
        }
      }
      .width('100%').borderRadius(12)
      .backgroundColor(row.selected ? (this.dark ? '#303030' : '#EBEBEB') : Color.Transparent)
    }
  }

  @Builder
  private history() {
    List({ space: 2 }) {
      ListItem() {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(21).fontColor([this.ink()])
            Text('新聊天').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.ink())
          }.width('100%')
        }
        .width('100%').height(46).padding({ left: 12 }).borderRadius(12)
        .backgroundColor(this.dark ? '#2B2B2B' : '#EFEFEF')
        .onClick(() => this.onAction('new'))
      }
      LazyForEach(this.rows, (row: SidebarRow) => {
        ListItem() {
          this.item(row)
        }
      }, (row: SidebarRow): string => row.id + ':' + row.title + ':' + row.kind + ':' +
        String(row.selected) + ':' + String(row.pinned) + ':' + row.menu)
      if (this.empty && this.progress > 0) {
        ListItem() {
          Row() {
            if (this.payload.length === 0) {
              LoadingProgress().width(22).height(22).color(this.muted())
            } else {
              Text('暂无历史对话').fontSize(14).fontColor(this.muted())
            }
          }.width('100%').height(72).justifyContent(FlexAlign.Center)
        }
      }
    }
    .layoutWeight(1).width('100%').padding({ left: 8, right: 8 })
    .cachedCount(5).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
    .onReachEnd(() => {
      if (!this.empty && this.progress > 0) { this.onAction('next'); }
    })
  }

  @Builder
  private footer() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        Text(this.profile.slice(0, 1).toUpperCase()).fontSize(15).fontWeight(FontWeight.Medium)
          .width(32).height(32).borderRadius(16).backgroundColor(this.dark ? '#434343' : '#E8E8E8')
          .fontColor(this.ink()).textAlign(TextAlign.Center)
        Text(this.profile).layoutWeight(1).fontSize(16).fontColor(this.ink())
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([this.muted()])
      }.width('100%')
    }
    .width('100%').height(60).padding({ left: 18, right: 18 }).backgroundColor(Color.Transparent)
    .onClick(() => this.onAction('profile'))
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {}
        .width('100%').height('100%').backgroundColor(Color.Black).opacity(this.progress * 0.24)
        .hitTestBehavior(this.progress > 0 ? HitTestMode.Block : HitTestMode.None)
        .onClick(() => this.onAction('close'))
      Column() {
        this.titleBar()
        this.history()
        if (this.profile.length > 0) {
          this.footer()
        }
      }
      .width(chatDrawerWidth(this.screenWidth)).height('100%')
      .padding({ top: this.topInset, bottom: this.bottomInset })
      .backgroundColor(this.dark ? '#171717' : '#FAFAFA')
      .translate({ x: (this.progress - 1) * chatDrawerWidth(this.screenWidth) })
      .parallelGesture(PanGesture({ direction: PanDirection.Horizontal, distance: 10 })
        .onActionUpdate((event: GestureEvent) => {
          this.progress = Math.max(0, Math.min(1, 1 + event.offsetX / chatDrawerWidth(this.screenWidth)));
        })
        .onActionEnd((event: GestureEvent) => {
          if (this.progress < 0.7 || event.velocityX < -600) { this.onAction('close'); }
          else { this.settleOpen(); }
        })
        .onActionCancel(() => this.settleOpen()))
    }
    .width('100%').height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel(this.progress > 0 ? 'auto' : 'no-hide-descendants')
  }
}
