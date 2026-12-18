import { getPalette, Palette, CARD_GAP, SPACE_LG, SPACE_MD, SPACE_SM, WEIGHT_MEDIUM,
  WEIGHT_SEMI, BODY, TITLE_ROW, TITLE_SECTION, RADIUS_LG } from '../theme/DesignTokens';
import { webview } from '@kit.ArkWeb';
import { isFingerprintSelfTestUrl } from '../hub/ControlHubSheet';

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
  }

  aboutToDisappear(): void {
    this.reportPort?.close();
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

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Keep one local Web instance for both the report and the original media output.
      Column() {
        if (this.showMedia) {
          Button('‹ 返回自检', { type: ButtonType.Capsule })
            .height(40)
            .fontSize(TITLE_ROW)
            .fontColor(this.palette().accent)
            .backgroundColor(this.palette().panelCard)
            .margin({ left: SPACE_LG, bottom: SPACE_SM })
            .onClick((): void => { this.showMedia = false; })
        }
        Web({ src: '', controller: this.controller })
          .width('100%')
          .layoutWeight(1)
          .javaScriptAccess(true)
          .darkMode(WebDarkMode.Auto)
          .runJavaScriptOnDocumentStart(this.profileScripts)
          .onControllerAttached((): void => {
            this.controller.setCustomUserAgent(this.userAgent);
            this.controller.loadUrl('resource://rawfile/fp_selftest.html');
          })
          .onPageEnd((event: OnPageEndEvent): void => {
            if (isFingerprintSelfTestUrl(event.url)) { this.connectReport(); }
          })
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
      .opacity(this.showMedia ? 1 : 0)
      .accessibilityLevel(this.showMedia ? 'auto' : 'no-hide-descendants')
      .hitTestBehavior(this.showMedia ? HitTestMode.Default : HitTestMode.None)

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
      .scrollBar(BarState.Auto)
      .nestedScroll({
        scrollForward: NestedScrollMode.PARENT_FIRST,
        scrollBackward: NestedScrollMode.SELF_FIRST
      })
      .visibility(this.showMedia ? Visibility.Hidden : Visibility.Visible)
    }
    .width('100%')
    .height('100%')
  }
}
