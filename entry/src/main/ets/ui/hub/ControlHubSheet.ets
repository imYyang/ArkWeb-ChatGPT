/**
 * ControlHubSheet.ets — responsive Control Hub container (Phase 2C).
 *
 * Renders inside a bindSheet on phone (screenWidthVp < 700) or a 380vp
 * right-side panel on tablet/2in1. Owns only the shell: header, live proxy
 * strip and floating navigation. Each TabContent hosts its own scrollable body.
 */
import { curves, SymbolGlyphModifier } from '@kit.ArkUI';
import { CONTROL_MATERIAL, HUB_BAR_MATERIAL } from '../theme/Immersive';
import { DropdownChevron } from '../proxy/ProxyUiWidgets';
import { MobileUsFingerprint, MuseAccountProfile, SecChBrandVersion } from '../../contracts/ProfileContracts';
import { animateAt120Hz } from '../../core/performance/FrameRateHelper';
import {
  HopAttributionResult,
  HopAttributionStatus,
  ProxyMode,
  ProxyRuntimeState,
  ProxySnapshot,
  ProxyTraffic
} from '../../contracts/ProxyContracts';
import { WebLoadState, WebNavCommand } from '../../contracts/WebContracts';
import {
  AppUpdateReleaseInfo,
  AppUpdateState,
  buildDefaultAppUpdateState,
  UpdateCheckStatus
} from '../../contracts/UpdateContracts';
import {
  formatReleaseNotesPreview,
  GITHUB_RELEASES_PAGE_URL,
  shouldShowUpdateBadge
} from '../../core/update/GitHubUpdateChecker';
import {
  formatHubProxyStatusText,
  isProxyStatusTransitional,
  readableForegroundOn
} from '../proxy/ProxyUiModels';
import {
  DROPDOWN_ANIM_MS,
  dropdownExpandTransition,
  Palette,
  getPalette,
  SPACE_XS,
  SPACE_SM,
  SPACE_MD,
  SPACE_LG,
  RADIUS_LG,
  CARD_RADIUS,
  CARD_BORDER,
  CARD_PADDING,
  CONTROL_RADIUS,
  HUB_BAR_HEIGHT,
  HUB_BAR_BOTTOM,
  TITLE_SHEET,
  TITLE_SECTION,
  TITLE_ROW,
  BODY,
  BUTTON_COMPACT,
  CAPTION,
  BADGE,
  FONT_ICON,
  BUTTON_COMPACT_HEIGHT,
  BUTTON_COMPACT_RADIUS,
  COMPACT_INSETS,
  WEIGHT_REGULAR,
  WEIGHT_MEDIUM,
  WEIGHT_SEMI,
  WEIGHT_BOLD,
  proxyStateColor
} from '../theme/DesignTokens';

/** Matches the native TabContent order. */
export enum HubTab {
  ACCOUNTS = 0,
  PROXY = 1,
  ADVANCED = 2,
  SETTINGS = 3
}

function hubTabStyle(icon: Resource, label: string): BottomTabBarStyle {
  const normal: SymbolGlyphModifier = new SymbolGlyphModifier(icon);
  normal.fontColor([$r('sys.color.font_primary')]);
  const selected: SymbolGlyphModifier = new SymbolGlyphModifier(icon);
  selected.fontColor([$r('sys.color.brand')]);
  selected.symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.DOWN), true);
  const symbol: TabBarSymbol = { normal: normal, selected: selected };
  return BottomTabBarStyle.of(symbol, label)
    .layoutMode(LayoutMode.VERTICAL)
    .labelStyle({
      selectedColor: $r('sys.color.brand'),
      unselectedColor: $r('sys.color.font_primary'),
      font: { size: 11, weight: FontWeight.Medium }
    });
}

/**
 * Inline update-card action ids. A numeric enum keeps every `@Builder`
 * parameter primitive (ArkUI builders cannot take a function-typed arg), so
 * the ONE button builder can dispatch to the right callback.
 */
enum UpdateAction {
  CHECK = 0,
  DISMISS = 1,
  DOWNLOAD = 2,
  OPEN_GITHUB = 3
}

/** Width threshold (vp) below which the hub renders as a bottom sheet. */
const PHONE_BREAKPOINT_VP: number = 700;

/**
 * Header icon geometry. The vertical touch band stays a comfortable 44vp, but
 * the horizontal bleed is capped at 4vp per side so adjacent buttons inside
 * a 10vp gap have ZERO overlapping hit regions — `✕` can never steal a tap
 * meant for `↻`.
 *
 *   visual: [0 .. 30]    region: [-4 .. 34]
 *   next:   [40 .. 70]   region: [36 .. 74]
 */
export const HUB_HEADER_BUTTON_VISUAL_VP: number = 30;
export const HUB_HEADER_BUTTON_GAP_VP: number = 10;
export const HUB_HEADER_BUTTON_HIT_X_VP: number = -4;
export const HUB_HEADER_BUTTON_HIT_WIDTH_VP: number = 38;
export const HUB_HEADER_BUTTON_HIT_HEIGHT_VP: number = 44;

/** Muse home origin prefix (matches MUSE_HOME_URL / AppConfig). */
const MUSE_HOME_ORIGIN: string = 'https://chatgpt.com';

/**
 * True when the header should offer the ⌂ home shortcut: any loaded page
 * that is not the Muse home origin — e.g. the local
 * `resource://rawfile/fp_selftest.html` self-test page.
 */
export function shouldShowHomeShortcut(currentUrl: string): boolean {
  const url: string = currentUrl.trim();
  return url.length > 0 && !url.toLowerCase().startsWith(MUSE_HOME_ORIGIN);
}

/**
 * True ONLY while the WebView is showing the local fingerprint self-test
 * page. Index reuses this to render its native `‹ 返回主页` top bar; every
 * other page (chatgpt.com, external auth, web_error) stays fully immersive.
 * Both local schemes the engine may report for `$rawfile()` are accepted,
 * and matching is case-insensitive with an optional query/hash suffix.
 */
export function isFingerprintSelfTestUrl(url: string): boolean {
  const normalized: string = url.trim().toLowerCase();
  if (normalized.indexOf('fp_selftest.html') < 0) {
    return false;
  }
  return normalized.startsWith('resource://rawfile/') || normalized.startsWith('file://');
}

/**
 * Header action glyphs. A numeric enum keeps the `@Builder`/`@Prop` surface
 * primitive and lets ONE resolver map each action to its official
 * `sys.symbol.*` vector resource.
 */
enum HubGlyph {
  HOME = 0,
  RELOAD = 1,
  CLOSE = 2
}

/** Official HarmonyOS symbol resource for one header action. */
function hubGlyphSymbol(glyph: HubGlyph): Resource {
  if (glyph === HubGlyph.HOME) {
    return $r('sys.symbol.house');
  }
  if (glyph === HubGlyph.RELOAD) {
    return $r('sys.symbol.arrow_clockwise');
  }
  return $r('sys.symbol.xmark');
}

/** Small square icon button used in the hub header (30vp visual, 44vp target). */
@Component
struct HubIconButton {
  @Prop label: string = '';
  @Prop glyph: HubGlyph = HubGlyph.CLOSE;
  @Prop glyphSize: number = FONT_ICON;
  @Prop isDark: boolean = false;
  onTapped: () => void = (): void => {
  };

  private palette(): Palette {
    return getPalette(this.isDark);
  }

  build() {
    // Stack + Center is the optical-centering guarantee: a SymbolGlyph sized
    // by fontSize alone sits dead center in the 30x30 button on every device
    // density, so ↻ / ✕ never drift a pixel up or sideways.
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(hubGlyphSymbol(this.glyph))
        .fontSize(this.glyphSize)
        .fontColor([this.palette().textPrimary])
    }
    .width(HUB_HEADER_BUTTON_VISUAL_VP)
    .height(HUB_HEADER_BUTTON_VISUAL_VP)
    .borderRadius(CONTROL_RADIUS)
    .backgroundColor(this.palette().bgElevated)
    // 30vp visual, 44vp vertical band, 38vp wide (4vp bleed each side) so
    // adjacent header buttons never overlap horizontally.
    .responseRegion({
      x: HUB_HEADER_BUTTON_HIT_X_VP,
      y: -7,
      width: HUB_HEADER_BUTTON_HIT_WIDTH_VP,
      height: HUB_HEADER_BUTTON_HIT_HEIGHT_VP
    })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .onClick(() => {
      this.onTapped();
    })
    .accessibilityText(this.label)
  }
}

@Component
export struct ControlHubSheet {
  /** Active account shown in the header. */
  @Prop activeProfile: MuseAccountProfile = buildPlaceholderProfile();
  /** Live proxy snapshot for the strip. */
  @Prop proxySnapshot: ProxySnapshot = buildIdleProxySnapshot();
  /** Web view load state for nav-button enablement. */
  @Prop webLoadState: WebLoadState = buildEmptyWebLoadState();
  /** Current color mode. */
  @Prop isDark: boolean = false;
  /**
   * True when a chained exit is configured but the proxy is idle. Keeps the
   * status line honest (`未开启 · 链式出口`) instead of the misleading
   * `直连`. Optional so existing hosts compile unchanged; Stage 2 wires the
   * live value from the coordinator.
   */
  @Prop chainConfigured: boolean = false;
  /** Two-way bound active tab (shared with the host page). */
  @Link currentTab: HubTab;

  /** Width of the surface hosting this hub (used for responsiveness). */
  @Prop surfaceWidthVp: number = 400;

  /**
   * GitHub Release update-checker state. The IDLE default keeps every existing
   * caller/test compiling unchanged; ShellPanels passes the live projection.
   */
  @Prop updateState: AppUpdateState = buildDefaultAppUpdateState('1.0.0');
  /** Manual 检查更新 / 重新检查 tap. */
  onCheckAppUpdate: () => void = (): void => {
  };
  /** 忽略此版本 tap — persists the dismissed tag upstream. */
  onDismissAppUpdate: (tagName: string) => void = (tagName: string): void => {
  };
  /** 前往下载 / 打开 GitHub tap — opens an allowlisted URL upstream. */
  onOpenUpdateUrl: (url: string) => void = (url: string): void => {
  };
  /** Local inline-card visibility; the header version chip toggles it. */
  @State private updateDrawerOpen: boolean = false;
  /** Cached sanitized release-notes preview (keyed by raw notes string). */
  private notesPreviewSource: string = '';
  private notesPreviewValue: string = '';
  private notesPreviewComputed: boolean = false;

  private readonly accountsStyle: BottomTabBarStyle = hubTabStyle($r('sys.symbol.person_2_fill'), '多开');
  private readonly proxyStyle: BottomTabBarStyle = hubTabStyle($r('sys.symbol.paperplane_fill'), '代理');
  private readonly advancedStyle: BottomTabBarStyle = hubTabStyle($r('sys.symbol.slider_horizontal_2'), '高级代理');
  private readonly settingsStyle: BottomTabBarStyle = hubTabStyle($r('sys.symbol.gearshape_fill'), '设置');

  // Quick browser actions.
  onNavCommand: (cmd: WebNavCommand) => void = (cmd: WebNavCommand): void => {
  };
  onToggleProxy: (enable: boolean) => void = (enable: boolean): void => {
  };
  onClose: () => void = (): void => {
  };

  // Tab body slots (zero coupling to worker-owned tab implementations).
  @BuilderParam accountsTabBuilder: () => void = this.emptySlot;
  @BuilderParam proxyTabBuilder: () => void = this.emptySlot;
  @BuilderParam advancedTabBuilder: () => void = this.emptySlot;
  @BuilderParam settingsTabBuilder: () => void = this.emptySlot;

  private disposed: boolean = false;
  private lifecycleEpoch: number = 0;

  aboutToAppear(): void {
    this.disposed = false;
    this.lifecycleEpoch++;
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.lifecycleEpoch++;
  }

  private setUpdateDrawerOpen(open: boolean): void {
    if (this.updateDrawerOpen !== open) {
      this.animateDrawer(open);
    }
  }

  private animateDrawer(open: boolean): void {
    if (this.disposed) { return; }
    const epoch: number = this.lifecycleEpoch;
    animateAt120Hz(this.getUIContext(), DROPDOWN_ANIM_MS,
      curves.responsiveSpringMotion(0.3, 0.9), (): void => {
        if (this.disposed || epoch !== this.lifecycleEpoch) { return; }
        this.updateDrawerOpen = open;
      });
  }

  private palette(): Palette {
    return getPalette(this.isDark);
  }

  private isPhoneLayout(): boolean {
    return this.surfaceWidthVp < PHONE_BREAKPOINT_VP;
  }

  /** Keep the status and switch subscribed while the sheet stays mounted. */
  @Builder
  private proxyBar() {
    Column() {
      Row() {
        Circle()
          .width(7)
          .height(7)
          .fill(this.proxyDotColor())
          .accessibilityText('代理状态 ' + this.proxyStatusText())

        Text(this.proxyStatusText())
          .fontSize(CAPTION)
          .fontWeight(WEIGHT_REGULAR)
          .fontColor(this.palette().textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: SPACE_SM })

        Toggle({ type: ToggleType.Switch, isOn: this.proxySnapshot.state === ProxyRuntimeState.RUNNING })
          .systemMaterial(CONTROL_MATERIAL)
          .selectedColor(this.palette().accent)
          // Native Switch is 36x20vp; extend to the 36vp touch band.
          .responseRegion({ x: 0, y: -8, width: 36, height: 36 })
          // Programmatic state flips (STARTING/STOPPING) must not be
          // re-fired as user toggles — that used to double-restart the
          // kernel (fail-open) while a transition was already in flight.
          .enabled(this.proxySnapshot.state !== ProxyRuntimeState.STARTING
            && this.proxySnapshot.state !== ProxyRuntimeState.STOPPING)
          .onChange((isOn: boolean) => {
            const state: ProxyRuntimeState = this.proxySnapshot.state;
            if (state === ProxyRuntimeState.STARTING || state === ProxyRuntimeState.STOPPING ||
              isOn === (state === ProxyRuntimeState.RUNNING)) {
              return;
            }
            this.onToggleProxy(isOn);
          })
          .accessibilityText('代理开关，' + this.proxyStatusText()
            + (this.proxySnapshot.state === ProxyRuntimeState.RUNNING ? '，当前开启' : '，当前关闭'))
      }
      .width('100%')
      .height(36)
      .padding({ left: CARD_PADDING, right: CARD_PADDING })
      .backgroundColor(this.palette().panelCard)
      .border({ width: CARD_BORDER, color: this.palette().border })
      .borderRadius(CARD_RADIUS)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: SPACE_LG, right: SPACE_LG, top: 0, bottom: 4 })
  }

  /**
   * Single crisp status line for the inset proxy bar. Idle with a configured
   * chain reads "未开启 · 链式出口" (never the misleading `直连`); idle with
   * no chain reads "直连"; running shows the routing mode + live delay (or
   * `已连接` when no delay has been measured yet, never a meaningless `0ms`);
   * transitional and error states stay explicit. The old double label (mode
   * pill + state text) is intentionally gone.
   */
  private proxyStatusText(): string {
    return formatHubProxyStatusText(this.proxySnapshot, this.chainConfigured);
  }

  private proxyDotColor(): string {
    if (isProxyStatusTransitional(this.proxySnapshot)) {
      return this.palette().warning;
    }
    return proxyStateColor(this.proxySnapshot.state, this.isDark);
  }

  // --------------------------------------------------------------------------
  // GitHub update helpers (header chip + inline banner + expanded card)
  // --------------------------------------------------------------------------

  /** Header chip text: accent `新版本 <tag>` or the calm `v<version>`. */
  private updateChipText(): string {
    if (shouldShowUpdateBadge(this.updateState)) {
      return '新版本 ' + this.updateTagName();
    }
    return 'v' + this.updateState.currentVersion;
  }

  /** Latest release tag ('' before any release has been parsed). */
  private updateTagName(): string {
    const release: AppUpdateReleaseInfo | null = this.updateState.release;
    return release !== null ? release.tagName : '';
  }

  private isUpdateChecking(): boolean {
    return this.updateState.status === UpdateCheckStatus.CHECKING;
  }

  /** Soft accent fill behind the update chip/banner (AA-safe in both modes). */
  private updateAccentSurface(): string {
    return this.isDark ? '#1B2A44' : '#EAF1FF';
  }

  /** Accent ink that stays >= 4.5:1 on `updateAccentSurface()`. */
  private updateAccentInk(): string {
    return this.isDark ? '#93C5FD' : this.palette().accent;
  }

  /** Card title: the release when actionable, otherwise the version banner. */
  private updateTitleText(): string {
    if (this.updateState.hasUpdate && this.updateState.release !== null) {
      return '发现新版本 ' + this.updateTagName();
    }
    return '版本更新 · 当前 v' + this.updateState.currentVersion;
  }

  /** Honest one-line status for idle / checking / up-to-date / error. */
  private updateStatusText(): string {
    if (this.updateState.status === UpdateCheckStatus.CHECKING) {
      return '正在检查 GitHub 更新…';
    }
    if (this.updateState.status === UpdateCheckStatus.ERROR) {
      return this.updateState.errorMessage.length > 0
        ? this.updateState.errorMessage : '检查更新失败，请稍后重试';
    }
    if (this.updateState.status === UpdateCheckStatus.UP_TO_DATE) {
      return '已是最新版本';
    }
    if (this.updateState.status === UpdateCheckStatus.AVAILABLE) {
      return '发现可下载的新版本';
    }
    return '尚未检查更新';
  }

  /** `当前 v1.0.0 → 最新 v1.0.1 · 2026-12-01` or the status line. */
  private updateSubtitleText(): string {
    const release: AppUpdateReleaseInfo | null = this.updateState.release;
    if (this.updateState.hasUpdate && release !== null) {
      const base: string = '当前 v' + this.updateState.currentVersion
        + ' → 最新 ' + release.tagName;
      const date: string = this.updateReleaseDateText(release);
      return date.length > 0 ? base + ' · ' + date : base;
    }
    return this.updateStatusText();
  }

  /** Release date (YYYY-MM-DD) from the ISO timestamp; '' when absent. */
  private updateReleaseDateText(release: AppUpdateReleaseInfo): string {
    const raw: string = release.publishedAt.trim();
    return raw.length >= 10 ? raw.substring(0, 10) : raw;
  }

  /** Release title shown above the notes preview. */
  private updateNotesTitle(): string {
    const release: AppUpdateReleaseInfo | null = this.updateState.release;
    return release !== null ? release.title : '';
  }

  /** Sanitized release-notes preview; explicit empty-state text when blank. */
  private updateNotesPreview(): string {
    const release: AppUpdateReleaseInfo | null = this.updateState.release;
    if (release === null) {
      return '暂无更新说明';
    }
    if (this.notesPreviewComputed && this.notesPreviewSource === release.notes) {
      return this.notesPreviewValue;
    }
    const preview: string = formatReleaseNotesPreview(release.notes, 600);
    const text: string = preview.length > 0 ? preview : '暂无更新说明';
    this.notesPreviewSource = release.notes;
    this.notesPreviewValue = text;
    this.notesPreviewComputed = true;
    return text;
  }

  /** Release page first, `.hap` asset as fallback ('' when neither exists). */
  private updateDownloadTarget(): string {
    const release: AppUpdateReleaseInfo | null = this.updateState.release;
    if (release === null) {
      return '';
    }
    return release.htmlUrl.length > 0 ? release.htmlUrl : release.hapDownloadUrl;
  }

  /** One crisp collapsed row: `发现新版本 vX · 查看更新内容`. */
  @Builder
  private updateBanner() {
    Row() {
      Circle()
        .width(6)
        .height(6)
        .fill(this.updateAccentInk())
      Text('发现新版本 ' + this.updateTagName() + ' · 查看更新内容')
        .fontSize(BUTTON_COMPACT)
        .fontWeight(WEIGHT_MEDIUM)
        .fontColor(this.updateAccentInk())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .margin({ left: SPACE_SM })
      DropdownChevron({ isOpen: this.updateDrawerOpen, ink: this.updateAccentInk() })
    }
    .width('100%')
    .height(BUTTON_COMPACT_HEIGHT)
    .padding({ left: CARD_PADDING, right: CARD_PADDING })
    .borderRadius(BUTTON_COMPACT_RADIUS)
    .backgroundColor(this.updateAccentSurface())
    .alignItems(VerticalAlign.Center)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .onClick(() => {
      this.setUpdateDrawerOpen(true);
    })
    .accessibilityText('发现新版本 ' + this.updateTagName() + '，点击查看更新内容')
  }

  /**
   * Live enabled state for one update action. Read INSIDE the @Builder body
   * (never passed by value) so the 检查/重新检查 pill repaints the moment the
   * in-flight check settles instead of freezing its first-render opacity.
   */
  private updateActionEnabled(action: UpdateAction): boolean {
    return action === UpdateAction.CHECK ? !this.isUpdateChecking() : true;
  }

  /** Compact pill action; `action` selects the callback (see UpdateAction). */
  @Builder
  private updateActionButton(labelText: string, primary: boolean, action: UpdateAction) {
    Text(labelText)
      .fontSize(BUTTON_COMPACT)
      .fontWeight(WEIGHT_MEDIUM)
      .fontColor(primary ? '#FFFFFF'
        : (this.updateActionEnabled(action) ? this.palette().textPrimary
          : this.palette().textMuted))
      .textAlign(TextAlign.Center)
      .backgroundColor(primary ? this.palette().accentSolid : this.palette().bgElevated)
      .layoutWeight(1)
      .opacity(this.updateActionEnabled(action) ? 1 : 0.45)
      .height(BUTTON_COMPACT_HEIGHT)
      .borderRadius(BUTTON_COMPACT_RADIUS)
      .padding(COMPACT_INSETS)
      .responseRegion({ x: 0, y: -2, width: '100%', height: 36 })
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .onClick(() => {
        if (!this.updateActionEnabled(action)) {
          return;
        }
        if (action === UpdateAction.CHECK) {
          this.onCheckAppUpdate();
        } else if (action === UpdateAction.DISMISS) {
          this.onDismissAppUpdate(this.updateTagName());
          this.setUpdateDrawerOpen(false);
        } else if (action === UpdateAction.DOWNLOAD) {
          this.onOpenUpdateUrl(this.updateDownloadTarget());
        } else if (action === UpdateAction.OPEN_GITHUB) {
          this.onOpenUpdateUrl(GITHUB_RELEASES_PAGE_URL);
        }
      })
      .accessibilityText(labelText)
  }

  /** Expanded update card: title, version delta, notes and actions. */
  @Builder
  private updateCard() {
    Column() {
      Row() {
        Text(this.updateTitleText())
          .fontSize(TITLE_SECTION)
          .fontWeight(WEIGHT_SEMI)
          .fontColor(this.palette().textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text('收起')
          .fontSize(BUTTON_COMPACT)
          .fontWeight(WEIGHT_MEDIUM)
          .fontColor(this.palette().textTertiary)
          .height(BUTTON_COMPACT_HEIGHT)
          .borderRadius(BUTTON_COMPACT_RADIUS)
          .padding(COMPACT_INSETS)
          .responseRegion({ x: 0, y: -2, width: '100%', height: 36 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
          .onClick(() => {
            this.setUpdateDrawerOpen(false);
          })
          .accessibilityText('收起更新面板')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.updateSubtitleText())
        .fontSize(CAPTION)
        .fontWeight(WEIGHT_REGULAR)
        .fontColor(this.palette().textTertiary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 2 })

      // Recessed notes box: capped height + its own scroll for long bodies.
      Column() {
        Text('更新内容')
          .fontSize(TITLE_ROW)
          .fontWeight(WEIGHT_MEDIUM)
          .fontColor(this.palette().textSecondary)
        Scroll() {
          Column() {
            if (this.updateState.release !== null) {
              Text(this.updateNotesTitle())
                .fontSize(TITLE_ROW)
                .fontWeight(WEIGHT_MEDIUM)
                .fontColor(this.palette().textPrimary)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ bottom: 4 })
            }
            Text(this.updateNotesPreview())
              .fontSize(BODY)
              .fontWeight(WEIGHT_REGULAR)
              .fontColor(this.palette().textSecondary)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .constraintSize({ maxHeight: 132 })
        .scrollBar(BarState.Off)
        .margin({ top: 4 })
      }
      .width('100%')
      .padding(SPACE_SM)
      .borderRadius(CONTROL_RADIUS)
      .backgroundColor(this.palette().bgElevated)
      .alignItems(HorizontalAlign.Start)
      .margin({ top: SPACE_SM })

      Row({ space: SPACE_SM }) {
        if (this.updateState.hasUpdate && this.updateState.release !== null) {
          this.updateActionButton('前往下载', true, UpdateAction.DOWNLOAD)
          this.updateActionButton('忽略此版本', false, UpdateAction.DISMISS)
          this.updateActionButton('重新检查', false, UpdateAction.CHECK)
        } else {
          this.updateActionButton('检查更新', true, UpdateAction.CHECK)
          this.updateActionButton('打开 GitHub', false, UpdateAction.OPEN_GITHUB)
        }
      }
      .width('100%')
      .margin({ top: SPACE_MD })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(CARD_PADDING)
    .backgroundColor(this.palette().panelCard)
    .border({ width: CARD_BORDER, color: this.palette().border })
    .borderRadius(CARD_RADIUS)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private emptySlot() {
    Column() {
      Text('内容加载中...')
        .fontSize(BODY)
        .fontWeight(WEIGHT_REGULAR)
        .fontColor(this.palette().textTertiary)
    }
    .width('100%')
    .padding(SPACE_LG)
  }

  /**
   * Live enabled state for one header nav action. Read INSIDE the @Builder
   * body so the reload glyph dims/undims as the page starts and stops loading
   * instead of freezing its first-render state.
   */
  private navEnabled(cmd: WebNavCommand): boolean {
    return cmd === WebNavCommand.RELOAD ? !this.webLoadState.isLoading : true;
  }

  @Builder
  private navButton(labelText: string, glyph: HubGlyph, cmd: WebNavCommand) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(hubGlyphSymbol(glyph))
        .fontSize(FONT_ICON)
        .fontColor([this.navEnabled(cmd) ? this.palette().textPrimary : this.palette().textMuted])
    }
    .width(HUB_HEADER_BUTTON_VISUAL_VP)
    .height(HUB_HEADER_BUTTON_VISUAL_VP)
    .borderRadius(CONTROL_RADIUS)
    .backgroundColor(this.palette().bgElevated)
    .opacity(this.navEnabled(cmd) ? 1 : 0.45)
    // Same non-overlapping region as HubIconButton: 44vp tall, 38vp wide.
    .responseRegion({
      x: HUB_HEADER_BUTTON_HIT_X_VP,
      y: -7,
      width: HUB_HEADER_BUTTON_HIT_WIDTH_VP,
      height: HUB_HEADER_BUTTON_HIT_HEIGHT_VP
    })
    // Touch-down feedback lands on the tap frame, before any nav work.
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .onClick(() => {
      if (this.navEnabled(cmd)) {
        this.onNavCommand(cmd);
        // D7: 回主页 must also dismiss the Control Hub so the user lands
        // directly on chatgpt.com instead of staring at the still-open sheet.
        if (cmd === WebNavCommand.HOME) {
          this.onClose();
        }
      }
    })
    .accessibilityText(labelText)
  }

  build() {
    Column() {
      // ===== 1. Compact header (one 30vp identity line) =====
      // Avatar badge + account name only, vertically centered on the single
      // 30vp line. The old `🇺🇸 <deviceModel>` fingerprint subline added a
      // second row of clutter (and doubled the header height) for a fact the
      // Accounts tab already shows, so it is gone.
      Row() {
        // Active account avatar + name.
        Row() {
          Text(this.activeProfile.badgeText)
            .fontSize(BADGE)
            .fontWeight(WEIGHT_MEDIUM)
            // Ink follows the badge fill so ANY accent stays AA.
            .fontColor(readableForegroundOn(this.activeProfile.accentColor))
            .textAlign(TextAlign.Center)
            .width(30)
            .height(30)
            .borderRadius(15)
            .backgroundColor(this.activeProfile.accentColor)
            .accessibilityText('当前账号 ' + this.activeProfile.name)

          Text(this.activeProfile.name)
            .fontSize(TITLE_SHEET)
            .fontWeight(WEIGHT_BOLD)
            .fontColor(this.palette().textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ left: SPACE_SM, right: SPACE_SM })
            .layoutWeight(1)
        }
        .alignItems(VerticalAlign.Center)
        .layoutWeight(1)

        // Compact version chip: accent-tinted `新版本 <tag>` while a
        // non-dismissed release is waiting, else a calm `v<version>`. Tapping
        // opens the inline update card so 检查更新 is always reachable.
        Row({ space: 4 }) {
          if (shouldShowUpdateBadge(this.updateState)) {
            Circle()
              .width(5)
              .height(5)
              .fill(this.updateAccentInk())
          }
          Text(this.updateChipText())
            .fontSize(BADGE)
            .fontWeight(WEIGHT_MEDIUM)
            .fontColor(shouldShowUpdateBadge(this.updateState)
              ? this.updateAccentInk() : this.palette().textTertiary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          DropdownChevron({ isOpen: this.updateDrawerOpen, ink: this.palette().textSecondary })
        }
        .height(24)
        .constraintSize({ maxWidth: '28%' })
        .padding({ left: SPACE_SM, right: SPACE_SM })
        .borderRadius(12)
        .backgroundColor(shouldShowUpdateBadge(this.updateState)
          ? this.updateAccentSurface() : this.palette().bgElevated)
        .margin({ right: SPACE_XS })
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
        .onClick(() => {
          this.setUpdateDrawerOpen(!this.updateDrawerOpen);
        })
        .accessibilityText(this.updateDrawerOpen ? '收起更新面板' : shouldShowUpdateBadge(this.updateState)
          ? '有新版本 ' + this.updateTagName() + '，查看更新'
          : '当前版本 ' + this.updateState.currentVersion + '，检查更新')

        // Genuinely useful actions only: system edge-swipe already handles
        // back, so the old greyed-out ‹ / › pair is gone. A ⌂ shortcut
        // appears while a non-home page (e.g. fp_selftest.html) is loaded.
        Row({ space: HUB_HEADER_BUTTON_GAP_VP }) {
          if (shouldShowHomeShortcut(this.webLoadState.currentUrl)) {
            this.navButton('回主页', HubGlyph.HOME, WebNavCommand.HOME)
          }
          this.navButton('刷新当前网页', HubGlyph.RELOAD, WebNavCommand.RELOAD)
          HubIconButton({
            label: '关闭控制中枢',
            glyph: HubGlyph.CLOSE,
            glyphSize: FONT_ICON,
            isDark: this.isDark,
            onTapped: (): void => {
              this.onClose();
            }
          })
        }
        .alignItems(VerticalAlign.Center)
        .margin({ left: SPACE_XS })
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, top: 6, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      // ===== 2. App update: full card when open, one-line banner otherwise =====
      if (this.updateDrawerOpen) {
        Column() {
          this.updateCard()
        }
        .width('100%')
        .padding({ left: SPACE_LG, right: SPACE_LG, top: 2, bottom: 6 })
        .clip(true)
        .transition(dropdownExpandTransition())
      } else if (shouldShowUpdateBadge(this.updateState)) {
        Column() {
          this.updateBanner()
        }
        .width('100%')
        .padding({ left: SPACE_LG, right: SPACE_LG, top: 2, bottom: 6 })
        .clip(true)
        .transition(dropdownExpandTransition())
      }

      // ===== 3. Inset live proxy bar (soft card, no harsh full-width band) =====
      this.proxyBar()

      Tabs({ barPosition: BarPosition.End, index: $$this.currentTab }) {
        TabContent() {
          this.accountsTabBuilder()
        }
        .tabBar(this.accountsStyle)

        TabContent() {
          this.proxyTabBuilder()
        }
        .tabBar(this.proxyStyle)

        TabContent() {
          this.advancedTabBuilder()
        }
        .tabBar(this.advancedStyle)

        TabContent() {
          this.settingsTabBuilder()
        }
        .tabBar(this.settingsStyle)
      }
      .width('100%')
      .layoutWeight(1)
      .vertical(false)
      .scrollable(false)
      .barOverlap(true)
      .barHeight(HUB_BAR_HEIGHT)
      .barFloatingStyle({
        barWidth: {
          smallBarWidth: Math.min(328, this.surfaceWidthVp - 2 * SPACE_LG),
          mediumBarWidth: 328,
          largeBarWidth: 328
        },
        barBottomMargin: HUB_BAR_BOTTOM,
        maskHeight: HUB_BAR_HEIGHT + HUB_BAR_BOTTOM + SPACE_LG,
        maskColor: this.isDark ? '#99111317' : '#CCF4F5F7',
        systemMaterial: HUB_BAR_MATERIAL
      })
    }
    .width('100%')
    .height('100%')
    .borderRadius(this.isPhoneLayout() ? RADIUS_LG : 0)
  }
}

/** Placeholder fingerprint used only before the host supplies a profile. */
function buildPlaceholderFingerprint(): MobileUsFingerprint {
  const brand: SecChBrandVersion = {
    brand: 'Google Chrome',
    majorVersion: '131',
    fullVersion: '131.0.6778.81'
  };
  const brands: Array<SecChBrandVersion> = [brand];
  const fp: MobileUsFingerprint = {
    presetId: 'placeholder',
    deviceLabel: 'GPT Device (US)',
    deviceModel: 'Pixel 8',
    androidVersion: '14',
    buildId: 'UD1A.230803.024',
    chromeMajor: 131,
    chromeFullVersion: '131.0.6778.81',
    isMobile: true,
    userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) ' +
      'Chrome/131.0.0.0 Mobile Safari/537.36',
    brands: brands,
    platform: 'Android',
    platformVersion: '14.0.0',
    screenWidth: 1080,
    screenHeight: 2400,
    devicePixelRatio: 2.625,
    hardwareConcurrency: 8,
    deviceMemory: 8,
    maxTouchPoints: 5,
    webglVendor: 'Qualcomm',
    webglRenderer: 'Adreno (TM) 740',
    timezone: 'America/New_York',
    timezoneOffsetMinutes: 300,
    locale: 'en-US',
    languages: ['en-US', 'en'],
    acceptLanguage: 'en-US,en;q=0.9',
    seed: 123456789,
    fingerprintHash: '00000000',
    canvasNoiseEnabled: true,
    webglNoiseEnabled: true,
    audioNoiseEnabled: true,
    clientRectsNoiseEnabled: true,
    webrtcProtectionEnabled: true,
    hideWebViewArtifacts: true
  };
  return fp;
}

function buildPlaceholderProfile(): MuseAccountProfile {
  const profile: MuseAccountProfile = {
    id: 'placeholder',
    name: 'GPT 账号',
    badgeText: 'G1',
    accentColor: '#0A59F7',
    createdAt: 0,
    lastUsedAt: 0,
    cookieCount: 0,
    lastUrl: '',
    fingerprint: buildPlaceholderFingerprint(),
    isIncognito: false
  };
  return profile;
}

function buildIdleProxySnapshot(): ProxySnapshot {
  const traffic: ProxyTraffic = {
    uploadBytes: 0,
    downloadBytes: 0,
    activeConnections: 0
  };
  const attribution: HopAttributionResult = {
    status: HopAttributionStatus.UNKNOWN,
    chainDelayMs: 0,
    frontDelayMs: 0,
    overheadMs: 0,
    activeChainName: '',
    activeFrontName: '',
    checkedAt: 0
  };
  const snapshot: ProxySnapshot = {
    state: ProxyRuntimeState.IDLE,
    mode: ProxyMode.DIRECT,
    activeSubscriptionId: '',
    activeGroup: '',
    activeNode: '',
    activeDelayMs: 0,
    mixedPort: 0,
    controllerPort: 0,
    traffic: traffic,
    attribution: attribution,
    lastError: ''
  };
  return snapshot;
}

function buildEmptyWebLoadState(): WebLoadState {
  const state: WebLoadState = {
    currentUrl: '',
    title: '',
    progress: 0,
    isLoading: false,
    canGoBack: false,
    canGoForward: false,
    hasError: false,
    errorDescription: ''
  };
  return state;
}
