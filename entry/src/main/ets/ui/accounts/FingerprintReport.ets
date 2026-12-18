import { getPalette, Palette, CARD_GAP, SPACE_LG, SPACE_MD, SPACE_SM, WEIGHT_MEDIUM,
  WEIGHT_SEMI, BODY, TITLE_ROW, TITLE_SECTION, RADIUS_LG } from '../theme/DesignTokens';
import { BuilderNode, FrameNode, NodeController, UIContext } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { SHEET_MATERIAL } from '../theme/Immersive';
import { isFingerprintSelfTestUrl } from '../hub/ControlHubSheet';

const MEDIA_HEADER_HEIGHT: number = 48;
const CANVAS_BODY_HEIGHT: number = 128;
const VALUE_BODY_HEIGHT: number = 60;
const MEDIA_HEIGHT: number = MEDIA_HEADER_HEIGHT * 3 + CANVAS_BODY_HEIGHT + VALUE_BODY_HEIGHT * 2 + CARD_GAP * 2;

interface MediaSlot {
  id: string;
  top: number;
  height: number;
}

// Only the card bodies belong to ArkWeb. Percentages use the actual surface as their reference.
function mediaSlots(): Array<MediaSlot> {
  const slots: Array<MediaSlot> = [];
  let y: number = 0;
  for (const id of ['canvas', 'audio', 'rects']) {
    const body: number = id === 'canvas' ? CANVAS_BODY_HEIGHT : VALUE_BODY_HEIGHT;
    y += MEDIA_HEADER_HEIGHT;
    slots.push({ id: id, top: 100 * y / MEDIA_HEIGHT, height: 100 * body / MEDIA_HEIGHT });
    y += body + CARD_GAP;
  }
  return slots;
}

interface ReportWebOptions {
  controller: webview.WebviewController;
  profileScripts: Array<ScriptItem>;
  userAgent: string;
  onReady: () => void;
}

@Builder
function reportWeb(options: ReportWebOptions) {
  Web({ src: '', controller: options.controller, renderMode: RenderMode.ASYNC_RENDER })
    .width('100%')
    .height(MEDIA_HEIGHT)
    .backgroundColor(Color.Transparent)
    .zoomAccess(false)
    .javaScriptAccess(true)
    .darkMode(WebDarkMode.Auto)
    .runJavaScriptOnDocumentStart(options.profileScripts)
    .onControllerAttached((): void => {
      options.controller.setCustomUserAgent(options.userAgent);
      options.controller.onActive();
      options.controller.loadUrl('resource://rawfile/fp_selftest.html');
    })
    .onPageEnd((event: OnPageEndEvent): void => {
      if (isFingerprintSelfTestUrl(event.url)) { options.onReady(); }
    })
}

// Prepare the report once and attach its original output surface to the media sheet.
class ReportWebNode extends NodeController {
  private root: BuilderNode<[ReportWebOptions]> | null = null;

  prepare(context: UIContext, width: number, options: ReportWebOptions): void {
    // Use the measured content width from the first layout and retain the Web across detents.
    if (this.root !== null) { return; }
    this.root = new BuilderNode<[ReportWebOptions]>(context, {
      selfIdealSize: { width: width, height: MEDIA_HEIGHT }
    });
    this.root.build(wrapBuilder(reportWeb), options);
  }

  makeNode(context: UIContext): FrameNode | null {
    return this.root?.getFrameNode() ?? null;
  }

  dispose(): void {
    this.root?.dispose();
    this.root = null;
  }
}

interface ReportField {
  label: string;
  value: string;
  status: string;
}

interface FingerprintSection {
  id: string;
  title: string;
  fields: Array<ReportField>;
}

function sectionIcon(id: string): Resource {
  switch (id) {
    case 'webrtc': return $r('sys.symbol.network_acceleration');
    case 'ua': return $r('sys.symbol.doc_text');
    case 'locale': return $r('sys.symbol.worldclock');
    case 'hw': return $r('sys.symbol.phone');
    case 'webgl': return $r('sys.symbol.rectangle_stack');
    default: return $r('sys.symbol.rectangle_on_rectangle');
  }
}

function readableValue(value: string): string {
  switch (value) {
    case '…': return '等待结果';
    case 'true': return '是';
    case 'false': return '否';
    case '(none)': return '无';
    case '(n/a)': return '—';
    case '(unavailable)': return '暂缺';
    case 'MATCH': return '一致';
    case 'MISMATCH': return '存在差异';
    default: return value.replace(/^(\d+) leaky \/ (\d+) total$/, '$1 项泄露 / 共 $2 项')
      .replace(/^(\d+) leaks$/, '$1 项泄露');
  }
}

@Component
export struct FingerprintReport {
  @Prop isDark: boolean = false;
  @Link showMedia: boolean;
  userAgent: string = '';
  profileScripts: Array<ScriptItem> = [];
  @State private sections: Array<FingerprintSection> = [];
  private controller: webview.WebviewController = new webview.WebviewController();
  private reportPort?: webview.WebMessagePort;
  private webNode: ReportWebNode = new ReportWebNode();

  private prepareReport(sheetWidth: number): void {
    this.webNode.prepare(this.getUIContext(), sheetWidth - 2 * SPACE_LG, {
      controller: this.controller,
      profileScripts: this.profileScripts,
      userAgent: this.userAgent,
      onReady: (): void => { this.connectReport(); }
    });
  }

  private connectReport(): void {
    const ports: Array<webview.WebMessagePort> = this.controller.createWebMessagePorts();
    this.reportPort = ports[1];
    this.reportPort.onMessageEvent((message: webview.WebMessage): void => {
      if (typeof message === 'string') {
        const sections: Array<FingerprintSection> = JSON.parse(message);
        this.sections = sections;
      }
    });
    this.controller.postMessage('fingerprint-report', [ports[0]], '*');
    this.reportPort.postMessageEvent(JSON.stringify(mediaSlots()));
  }

  aboutToDisappear(): void {
    this.reportPort?.close();
    this.webNode.dispose();
  }

  private palette(): Palette {
    return getPalette(this.isDark);
  }

  private valueColor(field: ReportField): string {
    if (field.status === 'ok') { return this.palette().success; }
    if (field.status === 'fail' || field.value.startsWith('error:')) { return this.palette().danger; }
    return field.value === '…' ? this.palette().textMuted : this.palette().textPrimary;
  }

  @Builder
  private fieldValue(field: ReportField) {
    Text(readableValue(field.value))
      .fontSize(BODY)
      .fontWeight(WEIGHT_MEDIUM)
      .fontColor(this.valueColor(field))
      .wordBreak(WordBreak.BREAK_ALL)
      .copyOption(CopyOptions.LocalDevice)
  }

  @Builder
  private fieldRow(field: ReportField) {
    if (field.value.length > 26) {
      Column({ space: 5 }) {
        Text(field.label)
          .fontSize(BODY)
          .fontColor(this.palette().textSecondary)
        this.fieldValue(field)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ top: 9, bottom: 9 })
    } else {
      Row({ space: SPACE_SM }) {
        Text(field.label)
          .fontSize(BODY)
          .fontColor(this.palette().textSecondary)
          .layoutWeight(1)
        Row({ space: 4 }) {
          if (field.status === 'ok' || field.status === 'fail') {
            SymbolGlyph(field.status === 'ok' ? $r('sys.symbol.checkmark_circle_fill') :
              $r('sys.symbol.exclamationmark_circle_fill'))
              .fontSize(14)
              .fontColor([this.valueColor(field)])
          }
          this.fieldValue(field)
        }
        .constraintSize({ maxWidth: '60%' })
      }
      .width('100%')
      .constraintSize({ minHeight: 40 })
      .padding({ top: SPACE_SM, bottom: SPACE_SM })
    }
  }

  @Builder
  private sectionCard(section: FingerprintSection) {
    Column() {
      Row({ space: SPACE_SM }) {
        SymbolGlyph(sectionIcon(section.id))
          .fontSize(19)
          .fontColor([this.palette().accent])
        Text(section.title)
          .fontSize(TITLE_SECTION)
          .fontWeight(WEIGHT_SEMI)
          .fontColor(this.palette().textPrimary)
      }
      .width('100%')
      .padding({ top: 6, bottom: SPACE_SM })
      ForEach(section.fields, (field: ReportField, index: number) => {
        if (index > 0) {
          Divider().strokeWidth(0.5).color(this.palette().border)
        }
        this.fieldRow(field)
      })
    }
    .width('100%')
    .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_SM, bottom: 5 })
    .backgroundColor(this.palette().panelCard)
    .border({ width: 0.5, color: this.isDark ? '#22FFFFFF' : '#CEFFFFFF' })
    .borderRadius(RADIUS_LG)
  }

  @Builder
  private mediaLink() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: SPACE_MD }) {
        SymbolGlyph($r('sys.symbol.waveform'))
          .fontSize(20)
          .fontColor([this.palette().accent])
        Column({ space: 3 }) {
          Text('画布、音频与布局')
            .fontSize(TITLE_ROW)
            .fontWeight(WEIGHT_SEMI)
            .fontColor(this.palette().textPrimary)
          Text('Canvas 2D · AudioContext · ClientRects')
            .fontSize(12)
            .fontColor(this.palette().textSecondary)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(15)
          .fontColor([this.palette().textMuted])
      }
      .width('100%')
    }
    .width('100%')
    .padding(SPACE_LG)
    .borderRadius(RADIUS_LG)
    .backgroundColor(this.palette().panelCard)
    .onClick((): void => { this.showMedia = true; })
  }

  @Builder
  private mediaCard(icon: Resource, title: string, api: string, bodyHeight: number) {
    Column() {
      Row({ space: SPACE_SM }) {
        SymbolGlyph(icon)
          .fontSize(19)
          .fontColor([this.palette().accent])
        Text(title)
          .fontSize(TITLE_SECTION)
          .fontWeight(WEIGHT_SEMI)
          .fontColor(this.palette().textPrimary)
          .maxLines(1)
          .layoutWeight(1)
        Text(api)
          .fontSize(12)
          .fontColor(this.palette().textSecondary)
          .maxLines(1)
      }
      .width('100%')
      .height(MEDIA_HEADER_HEIGHT)
      .padding({ left: SPACE_LG, right: SPACE_LG })
    }
    .width('100%')
    .height(MEDIA_HEADER_HEIGHT + bodyHeight)
    .backgroundColor(this.palette().panelCard)
    .border({ width: 0.5, color: this.isDark ? '#22FFFFFF' : '#CEFFFFFF' })
    .borderRadius(RADIUS_LG)
  }

  @Builder
  private mediaSheet() {
    Scroll() {
      Stack() {
        Column({ space: CARD_GAP }) {
          this.mediaCard($r('sys.symbol.paintbrush'), '画布', 'Canvas 2D', CANVAS_BODY_HEIGHT)
          this.mediaCard($r('sys.symbol.waveform'), '音频', 'AudioContext', VALUE_BODY_HEIGHT)
          this.mediaCard($r('sys.symbol.ruler'), '元素布局', 'ClientRects', VALUE_BODY_HEIGHT)
        }
        .width('100%')
        .height('100%')

        NodeContainer(this.webNode)
          .width('100%')
          .height(MEDIA_HEIGHT)
          .clip(true)
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .height(MEDIA_HEIGHT)
    }
    .width('100%')
    .height('100%')
    .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_SM, bottom: SPACE_MD })
    .align(Alignment.Top)
    .scrollBar(BarState.Auto)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
  }

  build() {
    List({ space: CARD_GAP }) {
      if (this.sections.length === 0) {
        ListItem() {
          Row({ space: SPACE_MD }) {
            LoadingProgress().width(22).height(22).color(this.palette().accent)
            Text('正在读取自检结果…').fontSize(BODY).fontColor(this.palette().textSecondary)
          }.padding(SPACE_LG)
        }
      }
      ForEach(this.sections, (section: FingerprintSection) => {
        ListItem() {
          this.sectionCard(section)
        }
      })
      ListItem() {
        this.mediaLink()
      }
    }
    .width('100%')
    .height('100%')
    .contentStartOffset(SPACE_SM)
    .contentEndOffset(SPACE_LG)
    .padding({ left: SPACE_LG, right: SPACE_LG })
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      this.prepareReport(Number(size.width));
    })
    .scrollBar(BarState.Auto)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
    .bindSheet($$this.showMedia, this.mediaSheet, {
      preferType: SheetType.BOTTOM,
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      scrollSizeMode: ScrollSizeMode.CONTINUOUS,
      dragBar: true,
      showClose: true,
      title: { title: '画布、音频与布局' },
      enableOutsideInteractive: false,
      systemMaterial: SHEET_MATERIAL,
      backgroundColor: SHEET_MATERIAL ? undefined : this.palette().bgPage,
      onDisappear: (): void => { this.showMedia = false; }
    })
  }
}
