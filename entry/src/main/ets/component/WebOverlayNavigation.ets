const THREAD_URL: RegExp = /^https:\/\/(www\.)?chatgpt\.com(:443)?(\/g\/[^/?#]+)?(\/c\/[^/?#]+)?\/?(\?[^#]*)?$/i;

/** 普通对话、自定义 GPT 与项目对话；设置等带片段的路由沿用网页历史。 */
export function isChatThread(target: string): boolean {
  return THREAD_URL.test(target);
}

const CHAT_MOTION_CONTEXT_JS: string =
  'var mobile=matchMedia("(max-width:767px) and (pointer:coarse)"),'
  + 'reduce=matchMedia("(prefers-reduced-motion:reduce)"),threadUrl=' + THREAD_URL.toString() + ';';

// 网页收到的横滑直接驱动原站侧栏。系统接管的边缘手势由 onBackPress 处理。
const SIDEBAR_SWIPE_JS: string =
  'var drawerSel="#stage-slideover-sidebar,#sidebar,aside",swipe=null;'
  + 'function drawerFor(button){var id=button.getAttribute("aria-controls");'
  + 'return (id&&d.getElementById(id))||d.getElementById("stage-slideover-sidebar")||'
  + 'button.closest(drawerSel)||d.getElementById("sidebar")||d.querySelector("aside nav")?.closest("aside")||'
  + 'd.querySelector("dialog[open] nav,[role=dialog] nav")||button.closest("nav");}'
  + 'function slideAt(progress){return {transform:"translate3d("+((progress-1)*100)+"%,0,0)",translate:"none"};}'
  + 'function settle(panel,from,to){panel.animate([slideAt(from),slideAt(to)],'
  + '{duration:120+100*Math.abs(to-from),easing:"cubic-bezier(.2,.8,.2,1)"});}'
  + 'function openDrawer(button){button.click();if(!mobile.matches||reduce.matches)return;'
  + 'requestAnimationFrame(function(){var panel=drawerFor(button);'
  + 'if(panel&&!panel.getAnimations().length)settle(panel,0,1);});}'
  + 'function beginSwipe(e){if(e.touches.length!==1){endSwipe(true);return;}'
  + 'var t=e.touches[0];if(!mobile.matches||(!last&&t.clientX>48))return;'
  + 'var n=e.target;if(!threadUrl.test(location.href)||!n.closest||'
  + 'n.closest("pre,code,table,.katex,button,textarea,input,[contenteditable],[role=menu],[role=listbox]"))return;'
  + 'var closing=!!n.closest(drawerSel+",nav");'
  + 'if(closing!==!!last)return;'
  + 'if(!closing&&(t.clientX>48||!n.closest("main")||n.closest("a,[role=dialog]")))return;'
  + 'swipe={x:t.clientX,y:t.clientY,closing:closing,dx:0,button:null,motion:null,width:0};}'
  // 仅在确认横滑后读取一次宽度，拖动期只更新动画时间。
  + 'function attachDrawer(s){if(s!==swipe||reduce.matches)return;'
  + 'var panel=drawerFor(s.button);if(!panel)return;'
  + 's.width=panel.offsetWidth;if(!s.width)return;'
  + 's.motion=panel.animate([slideAt(0),slideAt(1)],{duration:220,fill:"both"});'
  + 's.motion.pause();seekDrawer(s);}'
  + 'function seekDrawer(s){var progress=(s.closing?1:0)+s.dx/s.width;'
  + 's.motion.currentTime=220*Math.max(0,Math.min(1,progress));}'
  + 'function moveSwipe(e){var s=swipe;if(!s)return;var t=e.touches[0];'
  + 's.dx=t.clientX-s.x;if(!s.button){var dy=Math.abs(t.clientY-s.y);'
  + 'if(Math.max(dy,Math.abs(s.dx))<12)return;'
  + 'if((s.closing?-s.dx:s.dx)<=dy*1.5||popover()||composer()){swipe=null;return;}'
  + 's.button=s.closing?sidebar():opener();if(!s.button){swipe=null;return;}'
  + 'if(!s.closing&&!reduce.matches)s.button.click();'
  + 'requestAnimationFrame(function(){attachDrawer(s);});}'
  + 'else if(s.motion)seekDrawer(s);}'
  + 'function endSwipe(cancel){var s=swipe;swipe=null;if(!s||!s.button)return;'
  + 'var commit=!cancel&&(s.closing?-s.dx:s.dx)>=Math.min(80,innerWidth*.2);'
  + 'if(reduce.matches){if(commit)s.button.click();return;}'
  + 'var close=s.closing?commit:!commit;'
  + 'if(close){var b=s.closing?s.button:sidebar()||d.querySelector(closeSelector);'
  + 'if(b)b.click();}'
  + 'if(s.motion){var panel=s.motion.effect.target,from=s.motion.currentTime/220;'
  + 's.motion.cancel();settle(panel,from,close?0:1);}schedule();}'
  + 'var touchOptions={capture:true,passive:true};'
  + 'd.addEventListener("touchstart",beginSwipe,touchOptions);'
  + 'd.addEventListener("touchmove",moveSwipe,touchOptions);'
  + 'd.addEventListener("touchend",function(){endSwipe(false);},touchOptions);'
  + 'd.addEventListener("touchcancel",function(){endSwipe(true);},touchOptions);';

// 只响应对话切换；参数更新和发送首条消息时的地址替换保留当前画面。
const THREAD_TRANSITION_JS: string =
  'if(window.navigation)window.navigation.addEventListener("currententrychange",function(e){'
  + 'if(!mobile.matches||reduce.matches||e.navigationType==="replace")return;'
  + 'if(!threadUrl.test(e.from.url)||!threadUrl.test(location.href))return;'
  + 'if(new URL(e.from.url).pathname===location.pathname)return;'
  + 'requestAnimationFrame(function(){var main=d.querySelector("main");'
  + 'if(main)main.animate([{opacity:.72},{opacity:1}],{duration:180,easing:"ease-out"});});});';

/**
 * ChatGPT 真网页的附件菜单与移动侧栏先消费系统返回，避免直接退出应用。
 * 只上报浮层显隐变化；不将此标志放进 ArkUI @State，也不轮询长会话 DOM。
 *
 * 长会话流式输出 / 滚动期间的性能约束：
 *   · childList MutationObserver 回调只做 O(1) 入队（不跑 querySelectorAll、
 *     不遍历已跟踪按钮）；真正的扫描合并到下一帧 / 有界定时器批处理里执行，
 *     并在用户触摸、滚动、输入期间延后。
 *   · 受跟踪控件全部是 <button>：新增子树先用 getElementsByTagName("button")
 *     过滤，只对按钮做 matches(selector)，流式段落 / 文本节点零扫描，
 *     不再对每个新增子树跑 querySelectorAll。
 *   · 消息区（article / data-message-id）与输入区子树直接跳过。
 *   · 按钮清理惰性执行（仅在批量扫描里裁剪断开按钮），属性观测增量挂载，
 *     不再每次变化都 disconnect 重挂全部祖先。
 */
export const WEB_OVERLAY_NAVIGATION_JS: string = '(function(){'
  + 'if(window.top!==window||window.__ohosOverlayNavigation)return;window.__ohosOverlayNavigation=1;'
  + 'var d=document,buttons=[],last=null,reportTimer=0,reportAfter=0,active=null,popovers=[];'
  // 登录态在同一按钮上切换显示/隐藏标签；移动面板还会遮住网页顶部的重复按钮。
  + 'var closeSelector=' + JSON.stringify('button[aria-label="关闭边栏"],button[aria-label="关闭侧边栏"],button[aria-label="Close sidebar" i],button[aria-label="隐藏侧边栏"],button[aria-label="Hide sidebar" i],button[data-testid="close-sidebar-button"]') + ';'
  + 'var openSelector=' + JSON.stringify('button[aria-label="显示侧边栏"],button[aria-label="Show sidebar" i],button[aria-label="打开边栏"],button[aria-label="打开侧边栏"],button[aria-label="Open sidebar" i],button[data-testid="open-sidebar-button"]') + ';'
  + 'var composerSelector=' + JSON.stringify('button[data-composer-navigation-target="add-context"]') + ';'
  + 'var selector=closeSelector+","+composerSelector+","+openSelector;'
  + 'var EDITABLE_SEL=' + JSON.stringify('input,textarea,[contenteditable]:not([contenteditable=false])') + ';'
  + 'var SKIP_SEL=' + JSON.stringify('article,[data-message-id],[data-chatgpt-search-unit-key]') + ';'
  + 'var ATTR_OPTS={attributes:true,attributeFilter:["class","style","hidden","aria-hidden","aria-label","aria-expanded","data-state"]};'
  + 'var MAX_BUTTONS=128,MAX_PENDING=256,ACTIVE_MS=120,SCAN_BUDGET=4,REPORT_DELAY=160;'
  + 'var pending=[],fullRescan=false,prunePending=false,scanQueued=false,deferTimer=0,busyUntil=0,observed=[];'
  + 'function nowMs(){return (window.performance&&performance.now)?performance.now():Date.now();}'
  + 'function markBusy(){busyUntil=nowMs()+ACTIVE_MS;if(reportTimer)schedule();}'
  // Visibility is established by the hit test itself: display:none yields an empty
  // rect, while visibility:hidden / pointer-events:none cannot win elementFromPoint.
  // Avoiding getComputedStyle removes a synchronous style flush from every sidebar
  // report. Most controls hit at the center and now need one hit test; the four edge
  // probes remain only for a backdrop whose center is covered by the drawer.
  + 'function available(n){return n&&n.isConnected&&!n.closest("[hidden],[aria-hidden=true]");}'
  + 'function exposed(n){if(!available(n))return false;'
  + 'var r=n.getBoundingClientRect();'
  + 'if(r.width<=0||r.height<=0||r.right<=0||r.bottom<=0||r.left>=innerWidth||r.top>=innerHeight)return false;'
  + 'var l=Math.max(0,r.left),t=Math.max(0,r.top),'
  + 'w=Math.min(innerWidth,r.right)-l,h=Math.min(innerHeight,r.bottom)-t;'
  + 'var points=[[l+w/2,t+h/2]];'
  + 'for(var i=0;i<points.length;i++){var hit=d.elementFromPoint(points[i][0],points[i][1]);'
  + 'if(hit&&(hit===n||n.contains(hit)))return true;}'
  + 'var dx=Math.min(1,w/2),dy=Math.min(1,h/2),edges=[[l+dx,t+dy],'
  + '[l+w-dx,t+dy],[l+dx,t+h-dy],[l+w-dx,t+h-dy]];'
  + 'for(var j=0;j<edges.length;j++){var edge=d.elementFromPoint(edges[j][0],edges[j][1]);'
  + 'if(edge&&(edge===n||n.contains(edge)))return true;}return false;}'
  // 只检查已知的 [popover] 元素（boot 时收集一次，之后由 toggle 事件补登记），
  // 不再每次 report 都对整棵文档跑 :popover-open 的 querySelectorAll。
  + 'function popover(){for(var i=popovers.length-1;i>=0;i--){var n=popovers[i];'
  + 'if(!n||!n.isConnected)continue;'
  + 'if(n.id&&n.id.indexOf("oai-tooltip-")===0)continue;'
  + 'if(n.getAttribute&&n.getAttribute("role")==="tooltip")continue;'
  + 'try{if(n.matches(":popover-open"))return n;}catch(e){return null;}}return null;}'
  // 登录态附件使用普通 DOM 菜单，精确跟踪原入口的展开状态并由原站切换关闭。
  + 'function composerOpen(n){return n.matches(composerSelector)&&(n.getAttribute("aria-expanded")==="true"||n.getAttribute("data-state")==="open");}'
  + 'function sidebarOpen(n){var expanded=n.getAttribute("aria-expanded");'
  + 'return n.matches(closeSelector)?expanded!=="false":expanded==="true"&&n.matches(openSelector);}'
  + 'function composer(){for(var i=0;i<buttons.length;i++){var n=buttons[i];'
  + 'if(composerOpen(n)&&exposed(n))return n;}return null;}'
  + 'function sidebar(){for(var i=0;i<buttons.length;i++){var n=buttons[i];'
  + 'if(sidebarOpen(n)&&exposed(n))return n;}return null;}'
  + 'function opener(){for(var i=0;i<buttons.length;i++){var n=buttons[i];'
  + 'if(n.matches(openSelector)&&exposed(n))return n;}return null;}'
  // 图片预览和普通菜单由网页自身的关闭控件或 Escape 处理。
  + 'function dismissLayer(){var layers=d.querySelectorAll("dialog[open],[role=dialog],[role=menu],[role=listbox]");'
  + 'for(var i=layers.length-1;i>=0;i--){var layer=layers[i];'
  + 'if(!available(layer)||layer.getAttribute("data-state")==="closed"||!layer.getClientRects().length)continue;'
  + 'var close=layer.querySelector(closeSelector)||layer.querySelector(' + JSON.stringify('button[aria-label="关闭"],button[aria-label="Close" i],button[data-testid="close-button"]') + ');'
  + 'if(close&&exposed(close))close.click();'
  + 'else if(layer.tagName==="DIALOG")layer.close();'
  + 'else layer.dispatchEvent(new KeyboardEvent("keydown",{key:"Escape",code:"Escape",bubbles:true,cancelable:true}));'
  + 'return true;}return false;}'
  + 'function publish(n){active=n;var open=!!active;'
  + 'if(last===open)return;try{if(window.ohosBridge&&window.ohosBridge.onWebOverlayState){'
  + 'window.ohosBridge.onWebOverlayState(open);last=open;}}catch(e){}}'
  + 'function report(){if(reportTimer){clearTimeout(reportTimer);reportTimer=0;}'
  + 'publish(popover()||composer()||sidebar());}'
  // Geometry/hit tests wait for quiet time; actual Back dismissal stays synchronous.
  + 'function runReport(){reportTimer=0;var wait=Math.max(busyUntil,reportAfter)-nowMs();'
  + 'if(wait>0){reportTimer=setTimeout(runReport,Math.ceil(wait));return;}report();}'
  + 'function schedule(){reportAfter=nowMs()+REPORT_DELAY;'
  + 'if(!reportTimer)reportTimer=setTimeout(runReport,REPORT_DELAY);}'
  // Native Back is gated by the bridge flag. Arm it from explicit DOM state without layout.
  + 'function hintButton(n){if(last===false&&available(n)&&(composerOpen(n)||sidebarOpen(n)))publish(n);}'
  // 属性观测：只观察受跟踪按钮及其祖先，增量挂载（已观察过的祖先直接 break）。
  + 'var attrs=new MutationObserver(function(records){schedule();'
  + 'for(var i=0;last===false&&i<records.length;i++){var r=records[i];'
  + 'if(r.attributeName!=="style"&&r.attributeName!=="class"&&r.target.tagName==="BUTTON"'
  + '&&buttons.indexOf(r.target)>=0)hintButton(r.target);}});'
  + 'function observeAncestors(n){for(var p=n;p;p=p.parentElement){'
  + 'if(observed.indexOf(p)>=0)break;observed.push(p);try{attrs.observe(p,ATTR_OPTS);}catch(e){}}}'
  + 'function prunePopovers(){var kept=[];for(var i=0;i<popovers.length;i++)'
  + 'if(popovers[i]&&popovers[i].isConnected)kept.push(popovers[i]);popovers=kept;}'
  + 'function pruneButtons(){var changed=false,rebuild=false,kept=[];'
  + 'for(var i=0;i<buttons.length;i++){var n=buttons[i];'
  + 'if(n&&n.isConnected)kept.push(n);else changed=true;}'
  + 'for(var k=0;k<observed.length;k++)if(!observed[k].isConnected){rebuild=true;break;}'
  + 'if(!changed&&!rebuild)return false;buttons=kept;'
  + 'try{attrs.disconnect();}catch(e){}observed=[];'
  + 'for(var j=0;j<buttons.length;j++)observeAncestors(buttons[j]);return changed;}'
  + 'function track(n){if(buttons.indexOf(n)>=0)return false;'
  + 'if(buttons.length>=MAX_BUTTONS){pruneButtons();if(buttons.length>=MAX_BUTTONS)return false;}'
  + 'buttons.push(n);observeAncestors(n);hintButton(n);return true;}'
  + 'function matchesTracked(n){try{return n.matches(selector);}catch(e){return false;}}'
  // 新增子树扫描：跳过非 Element / 可编辑区 / 消息区；只检查按钮元素。
  + 'function add(root){if(!root||root.nodeType!==1||!root.isConnected)return false;'
  + 'if(root.isContentEditable)return false;'
  + 'if(root.closest&&(root.closest(EDITABLE_SEL)||root.closest(SKIP_SEL)))return false;'
  + 'var changed=false;'
  + 'if(root.tagName==="BUTTON"&&matchesTracked(root)&&track(root))changed=true;'
  + 'if(root.getElementsByTagName){var bs=root.getElementsByTagName("button");'
  + 'for(var i=0;i<bs.length;i++){var b=bs[i];'
  + 'if(matchesTracked(b)&&track(b))changed=true;}}'
  + 'return changed;}'
  + 'function scanAll(){var changed=false;var bs=d.getElementsByTagName("button");'
  + 'for(var i=0;i<bs.length;i++){var b=bs[i];'
  + 'if(matchesTracked(b)&&track(b))changed=true;}return changed;}'
  // 有界批量扫描：交互期间（触摸 / 滚动 / 输入）延后；每帧最多 4ms / 分批处理。
  + 'function runScan(){var t=nowMs();'
  + 'if(t<busyUntil){if(!deferTimer)deferTimer=setTimeout(function(){deferTimer=0;runScan();},'
  + 'Math.min(200,Math.max(16,busyUntil-t+8)));return;}'
  + 'scanQueued=false;var start=nowMs(),changed=false,i;'
  + 'if(fullRescan){fullRescan=false;if(scanAll())changed=true;}'
  + 'if(pending.length){var batch=pending;pending=[];'
  + 'for(i=0;i<batch.length;i++){try{if(add(batch[i]))changed=true;}catch(e){}'
  + 'if((i&7)===7&&nowMs()-start>=SCAN_BUDGET){'
  + 'for(var k=i+1;k<batch.length;k++)pending.push(batch[k]);'
  + 'if(pending.length>MAX_PENDING){pending=[];fullRescan=true;}break;}}}'
  + 'if(prunePending){prunePending=false;if(pruneButtons())changed=true;}'
  + 'if(active&&!active.isConnected)schedule();'
  + 'if(changed)schedule();'
  + 'if(pending.length||fullRescan)scheduleScan();}'
  + 'function scheduleScan(){if(scanQueued)return;scanQueued=true;'
  + 'if(window.requestAnimationFrame){requestAnimationFrame(runScan);}else{setTimeout(runScan,16);}}'
  + 'function collectPopovers(){try{var ps=d.querySelectorAll("[popover]");'
  + 'for(var i=0;i<ps.length;i++)if(popovers.indexOf(ps[i])<0)popovers.push(ps[i]);}catch(e){}}'
  + 'function onToggle(e){var t=e.target;'
  + 'if(t&&t.nodeType===1&&t.isConnected&&t.hasAttribute&&t.hasAttribute("popover")&&popovers.indexOf(t)<0)'
  + 'popovers.push(t);'
  + 'if(!last){var p=popover();if(p)publish(p);}'
  + 'schedule();}'
  + 'function boot(){collectPopovers();add(d.documentElement);report();'
  + 'new MutationObserver(function(records){var added=false,removed=false,anyRemoved=false;'
  + 'for(var i=0;i<records.length;i++){var r=records[i],tgt=r.target;'
  + 'if(tgt&&tgt.isContentEditable){if(popovers.length&&r.removedNodes.length)anyRemoved=true;continue;}'
  + 'var skipped=!!(tgt&&tgt.nodeType===1&&tgt.closest&&'
  + '(tgt.closest(EDITABLE_SEL)||tgt.closest(SKIP_SEL)));'
  + 'for(var j=0;j<r.removedNodes.length;j++){var rm=r.removedNodes[j];'
  + 'if(rm&&rm.nodeType===1){anyRemoved=true;if(!skipped)removed=true;break;}}'
  + 'if(skipped)continue;'
  + 'for(var k=0;k<r.addedNodes.length;k++){var n=r.addedNodes[k];'
  + 'if(!n||n.nodeType!==1)continue;if(n.isContentEditable)continue;'
  + 'if(pending.length>=MAX_PENDING){pending=[];fullRescan=true;}'
  + 'if(!fullRescan)pending.push(n);added=true;}}'
  + 'if(anyRemoved&&popovers.length)prunePopovers();'
  + 'if(active&&!active.isConnected)schedule();'
  + 'if(removed)prunePending=true;'
  + 'if(added||removed)scheduleScan();'
  + '}).observe(d.documentElement,{childList:true,subtree:true});}'
  // 触摸 / 滚动 / 输入期间延后 DOM 批量扫描（被动监听，不阻塞滚动）。
  + 'if(d.addEventListener){["touchstart","touchmove","pointerdown","scroll","keydown","beforeinput","input","compositionstart","compositionupdate","compositionend"].forEach(function(type){'
  + 'd.addEventListener(type,markBusy,{capture:true,passive:true});});}'
  // toggle 不冒泡，使用 capture 接收 HTML Popover API 的显隐事件。
  + 'd.addEventListener("toggle",onToggle,true);'
  + 'd.addEventListener("keydown",function(e){if(e.key==="Escape")schedule();},{capture:true,passive:true});'
  + 'd.addEventListener("transitionend",function(e){for(var i=0;i<buttons.length;i++)'
  + 'if(e.target===buttons[i]||e.target.contains(buttons[i])){schedule();break;}},{capture:true,passive:true});'
  // Tracked attributes/children and Popover toggle events cover state changes;
  // a document-wide click listener would force geometry reads after unrelated taps.
  + 'window.addEventListener("pageshow",schedule,{passive:true});window.addEventListener("resize",schedule,{passive:true});'
  + CHAT_MOTION_CONTEXT_JS
  + SIDEBAR_SWIPE_JS
  + THREAD_TRANSITION_JS
  + 'window.__ohosDismissWebOverlay=function(thread){var p=popover();'
  + 'if(p&&typeof p.hidePopover==="function"){p.hidePopover();schedule();return true;}'
  // A newly mounted drawer can already cover the header while its scan is deferred.
  + 'if(fullRescan)scanAll();else for(var i=0;i<pending.length;i++)add(pending[i]);'
  + 'var b=composer();'
  + 'if(!b&&thread&&dismissLayer()){schedule();return true;}'
  + 'b=b||sidebar();if(b){b.click();schedule();return true;}'
  + 'if(thread&&(b=opener())){openDrawer(b);schedule();return true;}report();return false;};'
  + 'if(d.readyState==="loading")d.addEventListener("DOMContentLoaded",boot,{once:true});else boot();'
  + '})();';

export function webBackScript(thread: boolean, keyboardVisible: boolean): string {
  if (keyboardVisible) {
    return 'document.activeElement.blur();true';
  }
  return 'Boolean(window.__ohosDismissWebOverlay&&window.__ohosDismissWebOverlay(' + String(thread) + '))';
}
