// SPDX-License-Identifier: GPL-3.0-only
//
// i18n.ets —— 运行时多语言（中 / 繁中(香港) / 英）。
//
// 设计要点：
//   · 字符串以「简体中文原文」作 key，查表返回当前语言的译文；查不到则原样返回中文。
//     —— 这样无需给每个字符串发明英文标识符，也天然向后兼容（新增中文串默认显示中文）。
//   · 响应式：t() 在 ArkUI 的 build() 期间读 AppStorage 的语言档位，组件据此建立联动，
//     切换语言时整树自动重渲染。无需逐个组件挂 @StorageLink。
//   · set_language() 同时调 setAppPreferredLanguage()，让系统层（权限说明、能力描述等
//     resources 里的串）也跟着切；译文不足时这些串仍走 resources 各自的 locale 文件。
//
// 旧版只有「界面语言」选择器却没有实际作用（on_language_changed 只写一句"当前语言不支持"），
// 本文件是它真正落地的机制。

import i18n from '@ohos.i18n';
import { XAML_STRINGS } from './i18n_strings';
import { ZH_TO_KEY } from './i18n_strings/reverse_zh';
import { EN_TO_KEY } from './i18n_strings/reverse_en';

/** 语言档位在 AppStorage 里的键（存的是 0..4 的索引，见 LANGUAGE_TAGS）。 */
export const LANG_INDEX_KEY: string = 'im.langIndex';

/** 0=跟随系统 1=简体 2=繁中(香港) 3=英文 4=繁體中文（台灣）。 */
export const LANGUAGE_TAGS: string[] = ['system', 'zh-CN', 'zh-HK', 'en-US', 'zh-TW', 'ja-JP', 'es-ES'];

/** 选项标签按语言分三套（选择器自身也要本地化）。 */
export const LANGUAGE_LABELS: Record<string, string[]> = {
  'zh-CN': ['跟随系统', '简体中文', '繁體中文（香港）', 'English', '繁體中文（台灣）', '日本語', 'Español'],
  'zh-HK': ['跟隨系統', '簡體中文', '繁體中文（香港）', 'English', '繁體中文（台灣）', '日本語', 'Español'],
  'zh-TW': ['跟隨系統', '簡體中文', '繁體中文（香港）', 'English', '繁體中文（台灣）', '日本語', 'Español'],
  'en-US': ['Follow System', 'Simplified Chinese', 'Traditional Chinese (HK)', 'English', 'Traditional Chinese (Taiwan)', '日本語', 'Español'],
  'ja-JP': ['システムに従う', '簡体字中国語', '繁体字中国語（香港）', '英語', '繁体字中国語（台湾）', '日本語', 'スペイン語'],
  'es-ES': ['Seguir sistema', 'Chino simplificado', 'Chino tradicional (HK)', 'Inglés', 'Chino tradicional (Taiwán)', 'Japonés', 'Español'],
};

/**
 * 解析当前生效语言。
 * 档位 0（跟随系统）时读系统语言：含 zh 且带 hk → zh-HK，带 tw → zh-TW，含 zh 其它 → zh-CN，否则 en-US。
 *
 * ★ 系统语言解析结果必须缓存：t() 在每次整树重渲染里被调用成百上千次，
 *   i18n.System.getSystemLanguage() 是同步系统调用，不缓存的话「跟随系统」档
 *   每次重渲染都要打几百次系统调用 —— 这是切语言卡顿的来源之一。
 *   缓存只在 set_language(0)（改回跟随系统）时失效。
 */
let cached_system_lang: string = '';

/**
 * ★ 已解析出的「生效语言」缓存（1.0.47）。
 *
 * 为什么必须缓存：`t()` 在 build() 里被调用（主窗 362 处、关于窗 119 处…），
 * 而主窗每 500ms 轮询要整树重渲染一次 ⇒ 不缓存时 `active_lang()` 里的
 * `AppStorage.get()` 会被打上**每秒上千次**（AppStorage 是跨组件/跨窗口的全局
 * 存储，读一次要比读普通变量贵得多）。缓存只在 `set_language()` / `init_language()`
 * 里失效，其它任何路径改 AppStorage 都不会绕过它 —— 所以入口必须收在这两个函数上。
 *
 * 空串 = 还没解析过（首次调用时按 AppStorage 的档位算一次）。
 */
let resolved_lang: string = '';

/** 上次语言切换的自身耗时（ms，-1 = 还没切过）。给开发者工具读数用，别靠感觉判断卡不卡。 */
let last_switch_cost_ms: number = -1;

/**
 * 系统层偏好语言是否已在**本进程**同步过。
 * ★ 只调一次：`i18n.System.setAppPreferredLanguage()` 会让应用收到
 *   onConfigurationUpdated、**框架触发整个页面树 rebuild**（官方论坛口径），
 *   社区还有"调用后 App 卡死、异常捕获不到"的报告 —— 这是个昂贵且有风险的调用，
 *   绝不能放在点击回调里，也不该在一个进程里反复打。
 */
let system_lang_synced: boolean = false;

function resolve_system_lang(): string {
  if (cached_system_lang !== '') {
    return cached_system_lang;
  }
  try {
    const sys: string = i18n.System.getSystemLanguage();
    const lower: string = (sys ?? '').toLowerCase();
    if (lower.startsWith('zh')) {
      // ★ 2026-10-23 修：简中系统上这里原来给的是 'en-US'（注释写"含 zh 其它 →
      //   zh-CN"，代码却写 en-US）——「跟随系统」档在简中系统上直接变英文界面，
      //   这就是用户报"切换语言不能完全切换"里最扎眼的一条。
      cached_system_lang = lower.includes('hk') ? 'zh-HK'
        : (lower.includes('tw') ? 'zh-TW' : 'zh-CN');
    if (lower.startsWith('ja')) { cached_system_lang = 'ja-JP'; }
    if (lower.startsWith('es')) { cached_system_lang = 'es-ES'; }
    } else {
      cached_system_lang = 'en-US';
    }
  } catch (e) {
    return 'zh-CN';   // 解析失败不缓存（下次再试），兜底简体
  }
  return cached_system_lang;
}

export function active_lang(): string {
  if (resolved_lang !== '') {
    return resolved_lang;   // ★ 命中缓存：build() 里每秒上千次的调用走这一条
  }
  const idx: number = AppStorage.get<number>(LANG_INDEX_KEY) ?? 1;
  resolved_lang = (idx <= 0) ? resolve_system_lang() : (LANGUAGE_TAGS[idx] ?? 'zh-CN');
  return resolved_lang;
}

/** 简体中文 → 英文。占位符（%d/%s/{0}/·/×）原样保留。 */
const ZH2EN: Record<string, string> = {
  // ── DeviceViewModel ──
  '视频应用投屏': 'Video app casting',
  'AirPlay / DLNA 视频': 'AirPlay / DLNA video',
  '网络媒体投放': 'Network media cast',
  '正在投放视频': 'Video is being cast',
  '型号读取中': 'Reading model',
  '本地网络': 'Local network',
  'AirPlay 已连接': 'AirPlay connected',
  '未连接': 'Disconnected',
  'USB 已连接，等待 Apple 通道': 'USB connected; waiting for Apple channel',
  '已连接': 'Connected',
  '已配对，请解锁设备': 'Paired; unlock the device',
  '已连接并配对': 'Connected and paired',
  '设备连接异常': 'Device connection error',
  // ── About / Update / DeviceBinding / Startup / AppPrompt 等 ──
  '检测到当前视频画面持续为黑屏': 'The current video has remained black',
  '画面恢复后自动关闭': 'Closes when video returns',
  '有音频': 'Audio on',
  '无音频': 'No audio',
  '关闭': 'Close',
  '预览设备': 'Preview device',
  '继续': 'Continue',
  '开发者提示预览': 'Developer prompt preview',
  '检测到另一个 iPhoneMirror 程序正在运行。请选择要保留的窗口。': 'Another iPhoneMirror instance is currently running. Choose which window to keep.',
  '关闭其他窗口': 'Close other window',
  '关闭当前窗口': 'Close this window',
  'iPhoneMirror 无法启动': 'iPhoneMirror could not start',
  '诊断日志': 'Diagnostic log',
  '错误详情': 'Error details',
  '打开日志位置': 'Open log location',
  '以真实设备档案管理 USB、AirPlay 和 Bluetooth 身份绑定。': 'Manage USB, AirPlay, and Bluetooth identities for real device profiles.',
  '查看完整 Release': 'View full release',
  '当前版本': 'Current version',
  '最新版本': 'Latest version',
  '发布时间': 'Published',
  '稍后提醒': 'Remind me later',
  '立即更新': 'Update now',
  '低延迟 iPhone 屏幕投射、录制、直播与虚拟摄像头。': 'Low-latency iPhone mirroring, recording, streaming, and virtual camera output.',
  '更新状态': 'Update status',
  '可随时检查 GitHub Release 更新。': 'Check GitHub Releases for updates at any time.',
  '检查更新': 'Check for updates',
  '更新日志': 'Changelog',
  '许可证信息': 'License information',
  '关于': 'About',
  '更新设置': 'Update settings',
  '诊断': 'Diagnostics',
  '控制后台检查、自动下载、镜像加速和发布通道。': 'Control background checks, automatic downloads, mirror acceleration, and release channels.',
  '启动时检查更新': 'Check for updates at startup',
  '发现更新后自动开始下载': 'Start downloading automatically when an update is found',
  '自动选择最快更新下载线路': 'Automatically select the fastest update route',
  '提醒正式版更新': 'Notify me about stable releases',
  '提醒 Beta 预览版更新': 'Notify me about Beta preview releases',
  // ── 关于页「检查更新」的结果文案（1.0.45 真接入 GitHub Releases API）──
  '正在查询 GitHub Releases…': 'Querying GitHub Releases…',
  '检查中…': 'Checking…',
  '无法检查更新：': 'Unable to check for updates: ',
  '发现新版本': 'A new version is available',
  '预览版': 'Preview',
  '点「更新日志」去 GitHub 下载。': 'Open Changelog to download it from GitHub.',
  '已是最新：本机 ': 'Up to date: this device has ',
  '，GitHub 最新 ': ', latest on GitHub is ',
  '仓库 ': 'Repository ',
  ' 还没有发布任何 Release': ' has no published Release yet',
  '（本机 ': ' (this device: ',
  '日志位置': 'Log location',
  '打开日志目录': 'Open log folder',
  '清理日志和更新缓存': 'Clean logs and update cache',
  '实时日志  ·  Ctrl+L': 'Live log · Ctrl+L',
  '清空视图': 'Clear view',
  '日志视图已清空（不会删除磁盘日志）': 'Log view cleared (the log file was not deleted)',
  '正在等待蓝牙控制连接': 'Waiting for Bluetooth control',
  '设备列表中通常显示为：{0}': 'This PC usually appears in the device list as: {0}',
  '等待 HID 鼠标连接': 'Waiting for HID mouse connection',
  'iPhone：若再次出现配对提示窗口，点击“配对”。': 'iPhone: If another pairing prompt appears, tap Pair again.',
  '蓝牙控制无法启动': 'Bluetooth control could not start',
  '启动失败': 'Startup failed',
  '蓝牙控制需要刷新配对': 'Bluetooth control needs pairing refresh',
  '需要重新配对': 'Re-pair required',
  '我已重新配对': 'I have re-paired',
  '蓝牙反向控制已开启（实验）': 'Bluetooth reverse control enabled (Experimental)',
  '按 {0} 释放鼠标': 'Press {0} to release',
  '{0} 秒后自动关闭': 'Closes automatically in {0} seconds',
  '请确认准备工作后继续': 'Confirm the prerequisites before continuing',
  '启用无线控制前请确认': 'Before enabling wireless control',
  '启用有线控制前请确认': 'Before enabling wired control',
  '投屏未能继续': 'Mirroring could not continue',
  '反控未能继续': 'Reverse control could not continue',
  'USB 投屏配置未完成': 'USB mirroring setup incomplete',
  '投屏已停止': 'Mirroring stopped',
  '请检查设备和连接后重试': 'Check the device and connection, then retry',
  '请重新插拔数据线后重试': 'Reconnect the cable, then retry',
  '重启设备后可再次投屏': 'Restart the device before mirroring again',
  '请重启 iPhone 或 iPad 后再试。': 'Restart the iPhone or iPad, then try again.',
  '请保持设备解锁，重新插拔数据线后再试。': 'Keep the device unlocked, reconnect the cable, then try again.',
  '请停止投屏后重新开始；仍失败时重新连接设备。': 'Stop and start mirroring again. If it still fails, reconnect the device.',
  '只读预览': 'READ-ONLY PREVIEW',
  '工作区页面': 'Workspace pages',
  '快速切换主窗口中的所有工作区状态': 'Jump through every workspace state in the main window',
  '子窗口与弹窗': 'Child windows and dialogs',
  '打开现有窗口的安全预览；网络、设备和破坏性操作已隔离': 'Open safe previews; network, device, and destructive paths are isolated',
  '运行期参数': 'Runtime parameters',
  '参数仅影响当前进程，便于检查主题、缩放和窗口协调': 'Session-only controls for theme, scale, and window coordination',
  '窗口检查器': 'Window inspector',
  '主窗口透明度': 'Main window opacity',
  '主窗口置顶': 'Keep main window on top',
  '窗口预设': 'Window preset',
  '紧凑 1280×700': 'Compact 1280×700',
  '默认 1540×900': 'Default 1540×900',
  '最大化': 'Maximize',
  '重置参数': 'Reset parameters',
  '激活': 'Activate',
  '预览窗口已打开': 'Preview window opened',
  '打开预览失败': 'Preview failed',
  '参数已恢复默认值': 'Parameters restored to defaults',
  '版本': 'Version',
  '区域': 'Culture',
  '主题': 'Theme',
  '文字缩放': 'Text scale',
  '窗口数': 'Window count',
  '我的设备档案': 'My device profiles',
  '添加 AirPlay 设备档案': 'Add AirPlay device profile',
  '重命名档案': 'Rename profile',
  '删除档案': 'Delete profile',
  '选择设备档案': 'Select a device profile',
  '为此档案选择并管理三种连接身份。': 'Choose and manage the three connection identities for this profile.',
  '有线 USB': 'Wired USB',
  'AirPlay': 'AirPlay',
  'Bluetooth': 'Bluetooth',
  '绑定选择设备': 'Bind selected device',
  '连接设备': 'Connect device',
  '未绑定': 'Unbound',
  '已绑定 · 已连接': 'Bound · Connected',
  '已绑定 · 当前镜像': 'Bound · Currently mirrored',
  '已绑定 · 当前不可用': 'Bound · Currently unavailable',
  '已绑定 · 已断开': 'Bound · Disconnected',
  '型号信息待获取': 'Model information unavailable',
  '未命名设备': 'Unnamed device',
  '无法创建设备档案。': 'Could not create the device profile.',
  '输入设备档案名称': 'Enter a device profile name',
  '应用': 'Apply',
  '请先为该档案绑定 USB 或 AirPlay 设备。': 'Bind a USB or AirPlay device to this profile first.',
  '无法启动 Bluetooth HID 连接。请确认电脑蓝牙已开启。': 'Could not start the Bluetooth HID connection. Make sure Bluetooth is enabled on this computer.',
  '设备身份不能为空。': 'A device identity is required.',
  '该设备身份已经绑定到设备档案。': 'This device identity is already bound to a device profile.',
  '该设备身份已绑定到另一台设备档案。': 'This device identity is already bound to another device profile.',
  '设备档案不存在。': 'The device profile was not found.',
  '检测到的设备型号不一致，无法绑定。': 'The detected device model does not match; it cannot be bound.',
  '设备型号一致，需要用户确认。': 'The device model matches, but user confirmation is required.',
  '无法自动验证设备型号，需要用户确认。': 'The device model could not be verified automatically; user confirmation is required.',
  '无法保存 Bluetooth 设备绑定。': 'Could not save the Bluetooth device binding.',
  // ── AboutWindow ──
  '最新': 'Latest',
  '版本更新': "What's New",
  '清理完成：删除 %d 个文件，释放 %s；%d 个正在使用或无权限的文件已跳过。': 'Cleanup complete: deleted %d files, freed %s; skipped %d files in use or without permission.',
  '清理失败：%s': 'Cleanup failed: %s',
  // ── BluetoothClientBinding ──
  '请选择与“{0}”对应的蓝牙手机': 'Choose the Bluetooth phone for “{0}”',
  '解除绑定': 'Unbind',
  '刷新蓝牙客户端': 'Refresh Bluetooth clients',
  '确认绑定': 'Confirm binding',
  '绑定蓝牙手机': 'Bind Bluetooth phone',
  '已刷新：{0} 个蓝牙客户端': 'Refreshed: {0} Bluetooth clients',
  '已清除「{0}」的绑定标记（本移植未做持久化，重启后回到原状）': 'Cleared binding marker for "{0}" (not persisted in this port; reverts after restart)',
  '该条目当前没有绑定标记可清除。': 'This entry has no binding marker to clear.',
  // ── BluetoothConnection ──
  '等待 Bluetooth HID 连接': 'Waiting for Bluetooth HID connection',
  '本设备正在广播 Bluetooth HID 设备': 'This device is broadcasting a Bluetooth HID device',
  '等待设备订阅 HID 服务': 'Waiting for device to subscribe to HID service',
  // ── BluetoothControlNotice ──
  '反向控制期间本机光标会隐藏。': 'The local cursor is hidden during reverse control.',
  // ── DeviceBinding ──
  '确认删除？': 'Confirm deletion?',
  '（没有可选项）': '(no options available)',
  // ── InstanceConflict ──
  '仍有 %d 个 iPhoneMirror 实例未能关闭。': '%d iPhoneMirror instances could not be closed.',
  // ── ShortcutSettings ──
  'Ctrl': 'Ctrl',
  'Alt': 'Alt',
  'Shift': 'Shift',
  '右键': 'Right mouse button',
  '中键': 'Middle mouse button',
  // ── 主窗关键串（Index.ets）──
  '投屏': 'Mirroring',
  '投屏来源': 'Mirroring sources',
  '设置': 'Settings',
  '设备绑定器': 'Device binder',
  '界面语言': 'Interface language',
  '应用主题': 'Application theme',
  '应用模式': 'Application mode',
  '开始投屏': 'Start mirroring',
  '停止投屏': 'Stop mirroring',
  '刷新画面': 'Refresh frame',
  '独立窗口': 'Preview window',
  '调节画面': 'Adjust image',
  '全屏预览': 'Full-screen preview',
  '录制与推流': 'Recording and streaming',
  '敬请期待': 'Coming Soon',

  // ── Index 导航 / 页脚 / 选择器（补充）──
  '投屏控制': 'Mirroring controls',
  '选择投屏来源': 'Choose a mirroring source',
  '投屏设置': 'Projection settings',
  '管理真实设备的 USB、AirPlay 和 Bluetooth 身份绑定': 'Manage USB, AirPlay, and Bluetooth identities for real devices',
  '输出设置': 'Output settings',
  '驱动管理': 'Driver manager',
  '关于与更新': 'About and updates',
  '输出': 'Output',
  '驱动': 'Drivers',
  '高级设置': 'Advanced settings',
  '开发者工具': 'Developer tools',
  '该功能': 'This feature',
  '鸿蒙版尚未实现。': 'Not yet implemented on HarmonyOS.',
  '反控接管时收起指针': 'Hide local cursor while controlling',
  // ── 状态栏（StatsPanel，对齐上游 Strings.xaml 的 *Label）──
  '分辨率': 'Resolution',
  '帧率': 'Frame rate',
  '延迟': 'Latency',
  '端到端': 'End to end',
  '音频': 'Audio',

  // ── 首启向导（FirstRunSetupWindow）──
  '首启向导': 'Setup',
  '欢迎使用 iPhone Mirror': 'Welcome to iPhone Mirror',
  '本向导帮你完成第一次投屏所需的基本设置。': 'This wizard helps you complete the basic setup needed for your first mirroring session.',
  '选择连接方式': 'Choose a connection method',
  'AirPlay 无线投屏': 'AirPlay (wireless)',
  '通过本机与 iPhone 的屏幕镜像连接，无需数据线。': 'Connects via your PC and iPhone screen mirroring — no cable needed.',
  'USB 有线投屏': 'USB (wired)',
  '通过数据线直连 iPhone，不依赖局域网。': 'Connects over a USB cable — no local network needed.',
  '连接指引': 'Connection guide',
  '在 iPhone 上，从右上角向下滑动打开控制中心，点「屏幕镜像」，选择本机名称。': 'On your iPhone, swipe down from the top-right to open Control Center, tap "Screen Mirroring", and choose this PC.',
  '用数据线连接 iPhone 与本机，插上后按提示完成「信任此电脑」即可开始投屏。': 'Connect your iPhone with a USB cable, then confirm "Trust This Computer" when prompted.',
  '权限与提示': 'Permissions & tips',
  '本应用需要本地网络与屏幕镜像系统能力；无需麦克风或相机权限。': 'This app needs local network and the screen-mirroring system capability; no microphone or camera permission required.',
  '已知限制：录制与推流尚未实现。': 'Known limit: live streaming and virtual camera are not yet implemented; recording uses the official system screen capture.',
  '开始使用': 'Get started',
  '上一步': 'Previous',
  '下一步': 'Next',
  '跳过': 'Skip',
  '独立窗口风格': 'Independent Window Style',
  '窗口风格': 'Window Style',
  '调整独立预览窗口的透明度与悬停行为。': 'Adjust the opacity and hover behavior of the independent preview window.',
  '窗口透明度': 'Window opacity',
  '降低透明度可让桌面透出，便于边看投屏边处理其它窗口。': 'Lowering opacity lets the desktop show through, so you can watch the cast while working in other windows.',
  '鼠标移到窗口上时暂时恢复全不透明，移开后再回到设定值。': 'Temporarily restores full opacity while the pointer is over the window, then returns to the set value when it leaves.',
  '重置': 'Reset',
  // ── 键盘映射（KeyboardMappingWindow / KeyboardMappingEditorWindow）──
  '键盘映射': 'Keyboard Mapping',
  '把电脑按键映射成 iPhone 屏幕上的触摸动作（点按/长按/滑动等）。': 'Map a computer key to a touch action on the iPhone screen (tap / long-press / swipe / …).',
  '启用键盘映射': 'Enable keyboard mapping',
  '阻止已映射按键的原始行为': 'Block the original behavior of mapped keys',
  '添加映射': 'Add mapping',
  '暂无映射。点击「添加映射」开始。': 'No mappings yet. Click "Add mapping" to start.',
  '映射已开启': 'Mapping enabled',
  '映射已关闭': 'Mapping disabled',
  '执行说明：本版本反控为蓝牙相对鼠标，尚不能把按键映射成 iPhone 绝对触控；配置已可用，执行待绝对触控后端。': 'Execution note: this build\'s reverse control is Bluetooth relative mouse and cannot map keys to iPhone absolute touch yet; configuration works, execution awaits the absolute-touch backend.',
  '编辑': 'Edit',
  '删除': 'Delete',
  '确定删除该映射？': 'Delete this mapping?',
  '映射动作：点按': 'Tap',
  '映射动作：长按': 'Long press',
  '映射动作：按住直到松开': 'Hold until release',
  '映射动作：双击': 'Double tap',
  '映射动作：滑动': 'Swipe',
  '映射动作：上滑': 'Swipe up',
  '映射动作：下滑': 'Swipe down',
  '映射动作：左滑': 'Swipe left',
  '映射动作：右滑': 'Swipe right',
  'WizardTitleKey': 'Record a key',
  'WizardHintKey': 'Click the area, then press the physical key you want to bind. Esc / Enter are allowed as mapped keys.',
  'WizardTitleAction': 'Choose an action',
  'WizardHintAction': 'Select what the bound key should do on the iPhone screen.',
  'WizardTitleParameters': 'Set parameters',
  'WizardHintParameters': 'Adjust duration / interval / direction for this action.',
  'WizardTitlePosition': 'Set position',
  'WizardHintPosition': 'Enter normalized coordinates (0–100%) for the touch point.',
  'WizardTitleConfirmation': 'Confirm',
  'WizardHintConfirmation': 'Review and finish. Saved mappings appear in the list.',
  'WizardStepKey': 'Key',
  'WizardStepAction': 'Action',
  'WizardStepParameters': 'Parameters',
  'WizardStepPosition': 'Position',
  'WizardStepConfirmation': 'Confirm',
  'WizardNext': 'Next',
  'WizardPrevious': 'Previous',
  'WizardFinish': 'Finish',
  'WizardKeyWaiting': 'Waiting for a key…',
  'WizardKeyStart': 'Click here and press a key',
  'WizardKeySelected': 'Captured',
  '重新录入': 'Re-capture',
  '位置 X (%)': 'Position X (%)',
  '位置 Y (%)': 'Position Y (%)',
  '终点 X (%)': 'End X (%)',
  '终点 Y (%)': 'End Y (%)',
  '滑动距离 (%)': 'Swipe distance (%)',
  '时长 (毫秒)': 'Duration (ms)',
  '间隔 (毫秒)': 'Interval (ms)',
  'MappingPositionManual': 'Live point picking in the preview is not available in this build; enter normalized coordinates directly (0–100%).',
  '保存成功': 'Saved',
  '取消': 'Cancel',
  '反控 开': 'Reverse on',
  '反控 关': 'Reverse off',
  '此动作无需参数。': 'This action needs no parameters.',
  '默认不阻止；没有可用映射目标时也不拦截。': 'By default we do not block; and we will not intercept when there is no usable mapping target.',
  'MappingCaptureHint': 'Capture a key first',
  'MappingUnsupportedKey': 'Unsupported key',
  'MappingUnsupportedAction': 'Unsupported action',
  'MappingInvalidCoordinates': 'Invalid coordinates',
  'MappingInvalidDuration': 'Duration must be 50–10000 ms',
  'MappingInvalidInterval': 'Interval must be 40–1000 ms',
  'MappingInvalidDistance': 'Distance must be 0–100%',
  'MappingInvalidSwipe': 'Invalid swipe endpoints',
  'MappingPickRequired': 'Set a position',
  'WizardDuplicate': 'This key is already mapped',
  'WizardChooseAction': 'Choose an action first',
  '完成': 'Done',
  // ── 1.0.65 补齐：这些串此前只有中文，英文界面会直接显示中文 ──
  '确认退出': 'Confirm exit',
  '投屏正在进行，确认退出？': 'Mirroring is in progress. Exit anyway?',
  '最小化到托盘': 'Minimize to tray',
  '应用信息、更新和诊断': 'App info, updates and diagnostics',
  '查看更新内容并一键完成升级': 'See what is new and upgrade in one tap',
  '刷新检查': 'Refresh check',
  '解绑': 'Unbind',
  'iPhoneMirror 已在运行': 'iPhoneMirror is already running',
  '关闭其他窗口后，当前窗口会继续启动；关闭当前窗口不会影响已经运行的投屏。':
    'The current window keeps starting after the other one is closed; closing this window does not affect mirroring already in progress.',
  '首次使用此投屏设备时，请确认列表中的蓝牙客户端就是当前设备。之后切换选项卡会自动使用此绑定。':
    'When using this mirroring device for the first time, confirm the Bluetooth client in the list is the current device. Switching tabs afterwards applies this binding automatically.',
  '请确认当前视频投放是否正常？': 'Is the current video output working correctly?',
  '统一预览所有页面、弹窗和运行期参数':
    'Preview all pages, dialogs and runtime parameters in one place',
  // ── 开源许可查看器 + 关于页版权声明（2026-11-07 合规补齐）──
  '开源许可': 'Open-source licenses',
  '本应用随包附带的许可证全文与第三方声明。':
    'The full license texts and third-party notices bundled with this app.',
  '正在读取…': 'Loading…',
  '读取失败：%s': 'Failed to read: %s',
  'GPL-3.0（本项目）': 'GPL-3.0 (this project)',
  '本项目许可证全文': 'Full license text of this project',
  '第三方组件声明': 'Third-party notices',
  '各组件的许可与归属': 'Licenses and attribution of each component',
  'Apache-2.0（OpenSSL）': 'Apache-2.0 (OpenSSL)',
  'AFC 的 TLS 运行时': 'TLS runtime for AFC',
  'FDK AAC（Fraunhofer）': 'FDK AAC (Fraunhofer)',
  '音频编码器，无专利授权': 'Audio codec; no patent license granted',
  'MIT（AirPlayServer）': 'MIT (AirPlayServer)',
  'AirPlay 接收端运行时': 'AirPlay receiver runtime',
  'GPL-3.0（PlayFair）': 'GPL-3.0 (PlayFair)',
  'FairPlay 密钥协商': 'FairPlay key exchange',
  'MIT（Fluent System Icons）': 'MIT (Fluent System Icons)',
  '界面图标矢量路径': 'Vector paths for UI icons',
  '许可全文': 'Full license text',
  '许可与版权': 'License and copyright',
  '© 2026 iPhoneMirror contributors · 衍生自 RayrenSX/iPhoneMirror':
    '© 2026 iPhoneMirror contributors · derived from RayrenSX/iPhoneMirror',
  '本作品以 GPL-3.0-only 发布；第三方组件各自保留其原始许可。':
    'This work is released under GPL-3.0-only; third-party components keep their own licenses.',
  '本程序按「现状」提供，不附带任何明示或默示的担保，包括适销性与特定用途适用性的担保。':
    'This program is provided "as is", without warranty of any kind, express or implied, ' +
    'including warranties of merchantability and fitness for a particular purpose.',
};

/** 简体中文 → 繁體中文（香港）。 */
const ZH2HK: Record<string, string> = {
  // ── DeviceViewModel ──
  '视频应用投屏': '影片 App AirPlay 播放',
  'AirPlay / DLNA 视频': 'AirPlay / DLNA 影片投放',
  '网络媒体投放': '網絡媒體投放',
  '正在投放视频': '正在投放影片',
  '型号读取中': '型號讀取中',
  '本地网络': '本機網絡',
  'AirPlay 已连接': 'AirPlay 已連接',
  '未连接': '未連接',
  'USB 已连接，等待 Apple 通道': 'USB 已連接，等待 Apple 通道',
  '已连接': '已連接',
  '已配对，请解锁设备': '已配對，請解鎖裝置',
  '已连接并配对': '已連接並配對',
  '设备连接异常': '裝置連接異常',
  // ── About / Update / DeviceBinding / Startup / AppPrompt 等 ──
  '检测到当前视频画面持续为黑屏': '偵測到目前影片畫面持續為黑畫面',
  '画面恢复后自动关闭': '畫面恢復後自動關閉',
  '有音频': '有音訊',
  '无音频': '無音訊',
  '关闭': '關閉',
  '预览设备': '預覽裝置',
  '继续': '繼續',
  '开发者提示预览': '開發者提示預覽',
  '检测到另一个 iPhoneMirror 程序正在运行。请选择要保留的窗口。': '偵測到另一個 iPhoneMirror 程式正在執行。請選擇要保留的視窗。',
  '关闭其他窗口': '關閉其他視窗',
  '关闭当前窗口': '關閉目前視窗',
  'iPhoneMirror 无法启动': 'iPhoneMirror 無法啟動',
  '诊断日志': '診斷記錄',
  '错误详情': '錯誤詳細資料',
  '打开日志位置': '開啟記錄位置',
  '以真实设备档案管理 USB、AirPlay 和 Bluetooth 身份绑定。': '以真實裝置檔案管理 USB、AirPlay 和 Bluetooth 身份綁定。',
  '查看完整 Release': '查看完整 Release',
  '当前版本': '目前版本',
  '最新版本': '最新版本',
  '发布时间': '發佈時間',
  '稍后提醒': '稍後提醒',
  '立即更新': '立即更新',
  '低延迟 iPhone 屏幕投射、录制、直播与虚拟摄像头。': '低延遲 iPhone 螢幕投射、錄製、直播與虛擬攝影機。',
  '更新状态': '更新狀態',
  '可随时检查 GitHub Release 更新。': '可隨時檢查 GitHub Release 更新。',
  '检查更新': '檢查更新',
  '更新日志': '更新記錄',
  '许可证信息': '許可證資訊',
  '关于': '關於',
  '更新设置': '更新設定',
  '诊断': '診斷',
  '控制后台检查、自动下载、镜像加速和发布通道。': '控制背景更新檢查、自動下載、鏡像加速和發佈通道。',
  '启动时检查更新': '啟動時檢查更新',
  '发现更新后自动开始下载': '發現更新後自動開始下載',
  '自动选择最快更新下载线路': '自動選擇最快更新下載線路',
  '提醒正式版更新': '提醒正式版更新',
  '提醒 Beta 预览版更新': '提醒 Beta 預覽版更新',
  '正在查询 GitHub Releases…': '正在查詢 GitHub Releases…',
  '检查中…': '檢查中…',
  '无法检查更新：': '無法檢查更新：',
  '发现新版本': '發現新版本',
  '预览版': '預覽版',
  '点「更新日志」去 GitHub 下载。': '點「更新日誌」去 GitHub 下載。',
  '已是最新：本机 ': '已是最新：本機 ',
  '，GitHub 最新 ': '，GitHub 最新 ',
  '仓库 ': '倉庫 ',
  ' 还没有发布任何 Release': ' 還沒有發布任何 Release',
  '（本机 ': '（本機 ',
  '日志位置': '記錄位置',
  '打开日志目录': '開啟記錄檔位置',
  '清理日志和更新缓存': '清理記錄和更新快取',
  '实时日志  ·  Ctrl+L': '即時記錄 · Ctrl+L',
  '清空视图': '清除檢視',
  '日志视图已清空（不会删除磁盘日志）': '記錄檢視已清除（不會刪除磁碟上的記錄檔）',
  '正在等待蓝牙控制连接': '正在等待藍牙控制連接',
  '设备列表中通常显示为：{0}': '裝置清單中通常顯示為：{0}',
  '等待 HID 鼠标连接': '等待 HID 滑鼠連接',
  'iPhone：若再次出现配对提示窗口，点击“配对”。': 'iPhone：若再次出現配對提示視窗，點選「配對」。',
  '蓝牙控制无法启动': '藍牙控制無法啟動',
  '启动失败': '啟動失敗',
  '蓝牙控制需要刷新配对': '藍牙控制需要重新配對',
  '需要重新配对': '需要重新配對',
  '我已重新配对': '我已重新配對',
  '蓝牙反向控制已开启（实验）': '藍牙反向控制已開啟（實驗）',
  '按 {0} 释放鼠标': '按 {0} 釋放滑鼠',
  '{0} 秒后自动关闭': '{0} 秒後自動關閉',
  '请确认准备工作后继续': '請確認準備工作後繼續',
  '启用无线控制前请确认': '啟用無線控制前請確認',
  '启用有线控制前请确认': '啟用有線控制前請確認',
  '投屏未能继续': '螢幕鏡像未能繼續',
  '反控未能继续': '反控未能繼續',
  'USB 投屏配置未完成': 'USB 螢幕鏡像設定未完成',
  '投屏已停止': '螢幕鏡像已停止',
  '请检查设备和连接后重试': '請檢查裝置和連線後重試',
  '请重新插拔数据线后重试': '請重新插拔傳輸線後重試',
  '重启设备后可再次投屏': '重新啟動裝置後可再次螢幕鏡像',
  '请重启 iPhone 或 iPad 后再试。': '請重新啟動 iPhone 或 iPad 後再試。',
  '请保持设备解锁，重新插拔数据线后再试。': '請保持裝置解鎖，重新插拔傳輸線後再試。',
  '请停止投屏后重新开始；仍失败时重新连接设备。': '請停止螢幕鏡像後重新開始；仍失敗時重新連接裝置。',
  '只读预览': '唯讀預覽',
  '工作区页面': '工作區頁面',
  '快速切换主窗口中的所有工作区状态': '快速切換主視窗的所有工作區狀態',
  '子窗口与弹窗': '子視窗與對話方塊',
  '打开现有窗口的安全预览；网络、设备和破坏性操作已隔离': '開啟安全預覽；網絡、裝置和破壞性操作已隔離',
  '运行期参数': '執行階段參數',
  '参数仅影响当前进程，便于检查主题、缩放和窗口协调': '只影響目前工作階段，用於檢查主題、縮放和視窗協調',
  '窗口检查器': '視窗檢查器',
  '主窗口透明度': '主視窗透明度',
  '主窗口置顶': '主視窗置頂',
  '窗口预设': '視窗預設',
  '紧凑 1280×700': '緊湊 1280×700',
  '默认 1540×900': '預設 1540×900',
  '最大化': '最大化',
  '重置参数': '重設參數',
  '激活': '啟用',
  '预览窗口已打开': '預覽視窗已開啟',
  '打开预览失败': '開啟預覽失敗',
  '参数已恢复默认值': '參數已還原為預設值',
  '版本': '版本',
  '区域': '地區',
  '主题': '主題',
  '文字缩放': '文字縮放',
  '窗口数': '視窗數量',
  '我的设备档案': '我的裝置檔案',
  '添加 AirPlay 设备档案': '新增 AirPlay 裝置檔案',
  '重命名档案': '重新命名檔案',
  '删除档案': '刪除檔案',
  '选择设备档案': '選擇裝置檔案',
  '为此档案选择并管理三种连接身份。': '為此檔案選擇並管理三種連線身份。',
  '有线 USB': '有線 USB',
  'AirPlay': 'AirPlay',
  'Bluetooth': 'Bluetooth',
  '绑定选择设备': '綁定所選裝置',
  '连接设备': '連接裝置',
  '未绑定': '未繫結',
  '已绑定 · 已连接': '已綁定 · 已連接',
  '已绑定 · 当前镜像': '已綁定 · 目前鏡像',
  '已绑定 · 当前不可用': '已綁定 · 目前不可用',
  '已绑定 · 已断开': '已綁定 · 已中斷連線',
  '型号信息待获取': '型號資料待取得',
  '未命名设备': '未命名裝置',
  '无法创建设备档案。': '無法建立裝置檔案。',
  '输入设备档案名称': '輸入裝置檔案名稱',
  '应用': '套用',
  '请先为该档案绑定 USB 或 AirPlay 设备。': '請先為此檔案綁定 USB 或 AirPlay 裝置。',
  '无法启动 Bluetooth HID 连接。请确认电脑蓝牙已开启。': '無法啟動 Bluetooth HID 連線。請確認電腦藍牙已開啟。',
  '设备身份不能为空。': '裝置身份不可為空。',
  '该设备身份已经绑定到设备档案。': '此裝置身份已綁定到裝置檔案。',
  '该设备身份已绑定到另一台设备档案。': '此裝置身份已綁定到另一個裝置檔案。',
  '设备档案不存在。': '找不到裝置檔案。',
  '检测到的设备型号不一致，无法绑定。': '偵測到的裝置型號不一致，無法綁定。',
  '设备型号一致，需要用户确认。': '裝置型號一致，需要用戶確認。',
  '无法自动验证设备型号，需要用户确认。': '無法自動驗證裝置型號，需要用戶確認。',
  '无法保存 Bluetooth 设备绑定。': '無法儲存 Bluetooth 裝置綁定。',
  // ── AboutWindow ──
  '最新': '最新',
  '版本更新': '版本更新',
  '清理完成：删除 %d 个文件，释放 %s；%d 个正在使用或无权限的文件已跳过。': '清理完成：刪除 %d 個文件，釋放 %s；%d 個正在使用或無權限的文件已跳過。',
  '清理失败：%s': '清理失敗：%s',
  // ── BluetoothClientBinding ──
  '请选择与“{0}”对应的蓝牙手机': '請選擇與「{0}」對應的藍牙手機',
  '解除绑定': '解除綁定',
  '刷新蓝牙客户端': '重新整理藍牙用戶端',
  '确认绑定': '確認綁定',
  '绑定蓝牙手机': '綁定藍牙手機',
  '已刷新：{0} 个蓝牙客户端': '已刷新：{0} 個藍牙客戶端',
  '已清除「{0}」的绑定标记（本移植未做持久化，重启后回到原状）': '已清除「{0}」的綁定標記（本移植未做持久化，重啟後回到原狀）',
  '该条目当前没有绑定标记可清除。': '該條目當前沒有綁定標記可清除。',
  // ── BluetoothConnection ──
  '等待 Bluetooth HID 连接': '等待 Bluetooth HID 連線',
  '本设备正在广播 Bluetooth HID 设备': '本設備正在廣播 Bluetooth HID 設備',
  '等待设备订阅 HID 服务': '等待裝置訂閱 HID 服務',
  // ── BluetoothControlNotice ──
  '反向控制期间本机光标会隐藏。': '反向控制期間本機光標會隱藏。',
  // ── DeviceBinding ──
  '确认删除？': '確認刪除？',
  '（没有可选项）': '（沒有可選項）',
  // ── InstanceConflict ──
  '仍有 %d 个 iPhoneMirror 实例未能关闭。': '仍有 %d 個 iPhoneMirror 實例未能關閉。',
  // ── ShortcutSettings ──
  'Ctrl': 'Ctrl',
  'Alt': 'Alt',
  'Shift': 'Shift',
  '右键': '右鍵',
  '中键': '中鍵',
  // ── 主窗关键串（Index.ets）──
  '投屏': '螢幕鏡像',
  '投屏来源': '螢幕鏡像來源',
  '设置': '設定',
  '设备绑定器': '裝置綁定器',
  '界面语言': '介面語言',
  '应用主题': '應用程式主題',
  '应用模式': '應用模式',
  '开始投屏': '開始螢幕鏡像',
  '停止投屏': '停止螢幕鏡像',
  '刷新画面': '重新整理畫面',
  '独立窗口': '獨立視窗',
  '调节画面': '調節畫面',
  '全屏预览': '全螢幕預覽',
  '录制与推流': '錄製與串流',
  '敬请期待': '敬請期待',

  // ── Index 导航 / 页脚 / 选择器（补充）──
  '投屏控制': '螢幕鏡像控制',
  '选择投屏来源': '選擇螢幕鏡像來源',
  '投屏设置': '螢幕鏡像設定',
  '管理真实设备的 USB、AirPlay 和 Bluetooth 身份绑定': '管理真實裝置的 USB、AirPlay 和 Bluetooth 身份綁定',
  '输出设置': '輸出設定',
  '驱动管理': '驅動程式管理',
  '关于与更新': '關於與更新',
  '输出': '輸出',
  '驱动': '驅動程式',
  '高级设置': '進階設定',
  '开发者工具': '開發者工具',
  '该功能': '該功能',
  '鸿蒙版尚未实现。': '鴻蒙版尚未實現。',
  '反控接管时收起指针': '反控接管時收起指標',
  // ── 状态栏（StatsPanel，对齐上游 Strings.xaml 的 *Label）──
  '分辨率': '解像度',
  '帧率': '幀率',
  '延迟': '延遲',
  '端到端': '端對端',
  '音频': '音訊',

  // ── 首启向导（FirstRunSetupWindow）──
  '首启向导': '首啟精靈',
  '欢迎使用 iPhone Mirror': '歡迎使用 iPhone Mirror',
  '本向导帮你完成第一次投屏所需的基本设置。': '本精靈協助你完成首次螢幕鏡像所需的基本設定。',
  '选择连接方式': '選擇連線方式',
  'AirPlay 无线投屏': 'AirPlay 無線螢幕鏡像',
  '通过本机与 iPhone 的屏幕镜像连接，无需数据线。': '透過本機與 iPhone 的螢幕鏡像連線，無須數據線。',
  'USB 有线投屏': 'USB 有線螢幕鏡像',
  '通过数据线直连 iPhone，不依赖局域网。': '透過數據線直連 iPhone，不依賴區域網絡。',
  '连接指引': '連線指引',
  '在 iPhone 上，从右上角向下滑动打开控制中心，点「屏幕镜像」，选择本机名称。': '在 iPhone 上，從右上角向下滑動開啟控制中心，點「螢幕鏡像」，選擇本機名稱。',
  '用数据线连接 iPhone 与本机，插上后按提示完成「信任此电脑」即可开始投屏。': '用數據線連接 iPhone 與本機，插上後按提示完成「信任此電腦」即可開始螢幕鏡像。',
  '权限与提示': '權限與提示',
  '本应用需要本地网络与屏幕镜像系统能力；无需麦克风或相机权限。': '本應用程式需要本機網絡與螢幕鏡像系統能力；無須麥克風或相機權限。',
  '已知限制：录制与推流尚未实现。': '已知限制：直播串流與虛擬攝影機尚未實現（錄製已改用系統官方螢幕錄製）。',
  '开始使用': '開始使用',
  '上一步': '上一步',
  '下一步': '下一步',
  '跳过': '跳過',
  '独立窗口风格': '獨立視窗風格',
  '窗口风格': '視窗風格',
  '调整独立预览窗口的透明度与悬停行为。': '調整獨立預覽視窗的透明度與懸停行為。',
  '窗口透明度': '視窗透明度',
  '降低透明度可让桌面透出，便于边看投屏边处理其它窗口。': '降低透明度可讓桌面透出，便於邊看投屏邊處理其它視窗。',
  '鼠标移到窗口上时暂时恢复全不透明，移开后再回到设定值。': '滑鼠移到視窗上時暫時恢復全不透明，移開後再回到設定值。',
  '重置': '重設',
  // ── 鍵盤映射（KeyboardMappingWindow / KeyboardMappingEditorWindow）──
  '键盘映射': '鍵盤映射',
  '把电脑按键映射成 iPhone 屏幕上的触摸动作（点按/长按/滑动等）。': '將電腦按鍵映射成 iPhone 螢幕上的觸控動作（點按 / 長按 / 滑動等）。',
  '启用键盘映射': '啟用鍵盤映射',
  '阻止已映射按键的原始行为': '阻擋已映射按鍵的原始行為',
  '添加映射': '新增映射',
  '暂无映射。点击「添加映射」开始。': '尚無映射。點擊「新增映射」開始。',
  '映射已开启': '映射已啟用',
  '映射已关闭': '映射已關閉',
  '执行说明：本版本反控为蓝牙相对鼠标，尚不能把按键映射成 iPhone 绝对触控；配置已可用，执行待绝对触控后端。': '執行說明：本版本的反控為藍牙相對滑鼠，尚無法將按鍵映射成 iPhone 絕對觸控；設定可用，執行待絕對觸控後端。',
  '编辑': '編輯',
  '删除': '刪除',
  '确定删除该映射？': '確定要刪除這條映射？',
  '映射动作：点按': '映射動作：點按',
  '映射动作：长按': '映射動作：長按',
  '映射动作：按住直到松开': '映射動作：按住直到放開',
  '映射动作：双击': '映射動作：雙擊',
  '映射动作：滑动': '映射動作：滑動',
  '映射动作：上滑': '映射動作：上滑',
  '映射动作：下滑': '映射動作：下滑',
  '映射动作：左滑': '映射動作：左滑',
  '映射动作：右滑': '映射動作：右滑',
  'WizardTitleKey': '錄製按鍵',
  'WizardHintKey': '點擊此區域，再按下要綁定的實體按鍵。Esc / Enter 也可作為映射鍵。',
  'WizardTitleAction': '選擇動作',
  'WizardHintAction': '選擇該按鍵在 iPhone 螢幕上要執行的動作。',
  'WizardTitleParameters': '設定參數',
  'WizardHintParameters': '調整此動作的時長 / 間隔 / 方向。',
  'WizardTitlePosition': '設定位置',
  'WizardHintPosition': '輸入歸一化座標（0–100%）作為觸控點。',
  'WizardTitleConfirmation': '確認',
  'WizardHintConfirmation': '檢查並完成。儲存的映射會出現在清單中。',
  'WizardStepKey': '按鍵',
  'WizardStepAction': '動作',
  'WizardStepParameters': '參數',
  'WizardStepPosition': '位置',
  'WizardStepConfirmation': '確認',
  'WizardNext': '下一步',
  'WizardPrevious': '上一步',
  'WizardFinish': '完成',
  'WizardKeyWaiting': '等待按鍵中…',
  'WizardKeyStart': '點此並按下按鍵',
  'WizardKeySelected': '已錄製',
  '重新录入': '重新錄製',
  '位置 X (%)': '位置 X (%)',
  '位置 Y (%)': '位置 Y (%)',
  '终点 X (%)': '終點 X (%)',
  '终点 Y (%)': '終點 Y (%)',
  '滑动距离 (%)': '滑動距離 (%)',
  '时长 (毫秒)': '時長 (毫秒)',
  '间隔 (毫秒)': '間隔 (毫秒)',
  'MappingPositionManual': '本版本不支援在預覽中即時取點；請直接輸入歸一化座標（0–100%）。',
  '保存成功': '已儲存',
  '取消': '取消',
  '反控 开': '反控 開',
  '反控 关': '反控 關',
  '此动作无需参数。': '此動作無需參數。',
  '默认不阻止；没有可用映射目标时也不拦截。': '預設不阻擋；沒有可用映射目標時也不攔截。',
  'MappingCaptureHint': '請先錄製按鍵',
  'MappingUnsupportedKey': '不支援的按鍵',
  'MappingUnsupportedAction': '不支援的動作',
  'MappingInvalidCoordinates': '座標無效',
  'MappingInvalidDuration': '時長須為 50–10000 毫秒',
  'MappingInvalidInterval': '間隔須為 40–1000 毫秒',
  'MappingInvalidDistance': '距離須為 0–100%',
  'MappingInvalidSwipe': '滑動端點無效',
  'MappingPickRequired': '請設定位置',
  'WizardDuplicate': '此按鍵已經被映射',
  'WizardChooseAction': '請先選擇動作',
  '完成': '完成',
  // ── 1.0.65 补齐（与 ZH2EN 同一批） ──
  '确认退出': '確認退出',
  '投屏正在进行，确认退出？': '投屏正在進行，確認退出？',
  '最小化到托盘': '最小化至系統匣',
  '应用信息、更新和诊断': '應用程式資訊、更新與診斷',
  '查看更新内容并一键完成升级': '查看更新內容並一鍵完成升級',
  '刷新检查': '重新整理檢查',
  '解绑': '解除綁定',
  'iPhoneMirror 已在运行': 'iPhoneMirror 已在執行',
  '关闭其他窗口后，当前窗口会继续启动；关闭当前窗口不会影响已经运行的投屏。':
    '關閉其他視窗後，目前視窗會繼續啟動；關閉目前視窗不會影響已經運行的投屏。',
  '首次使用此投屏设备时，请确认列表中的蓝牙客户端就是当前设备。之后切换选项卡会自动使用此绑定。':
    '首次使用此投屏裝置時，請確認清單中的藍牙用戶端就是目前裝置。之後切換分頁會自動使用此綁定。',
  '请确认当前视频投放是否正常？': '請確認目前視訊投放是否正常？',
  '统一预览所有页面、弹窗和运行期参数':
    '統一預覽所有頁面、彈窗與執行期參數',
  // ── 开源许可查看器 + 关于页版权声明（2026-11-07 合规补齐）──
  '开源许可': '開源許可',
  '本应用随包附带的许可证全文与第三方声明。':
    '本應用隨包附帶的許可證全文與第三方聲明。',
  '正在读取…': '正在讀取…',
  '读取失败：%s': '讀取失敗：%s',
  'GPL-3.0（本项目）': 'GPL-3.0（本專案）',
  '本项目许可证全文': '本專案許可證全文',
  '第三方组件声明': '第三方元件聲明',
  '各组件的许可与归属': '各元件的許可與歸屬',
  'Apache-2.0（OpenSSL）': 'Apache-2.0（OpenSSL）',
  'AFC 的 TLS 运行时': 'AFC 的 TLS 執行環境',
  'FDK AAC（Fraunhofer）': 'FDK AAC（Fraunhofer）',
  '音频编码器，无专利授权': '音訊編碼器，無專利授權',
  'MIT（AirPlayServer）': 'MIT（AirPlayServer）',
  'AirPlay 接收端运行时': 'AirPlay 接收端執行環境',
  'GPL-3.0（PlayFair）': 'GPL-3.0（PlayFair）',
  'FairPlay 密钥协商': 'FairPlay 密鑰協商',
  'MIT（Fluent System Icons）': 'MIT（Fluent System Icons）',
  '界面图标矢量路径': '介面圖示向量路徑',
  '许可全文': '許可全文',
  '许可与版权': '許可與版權',
  '© 2026 iPhoneMirror contributors · 衍生自 RayrenSX/iPhoneMirror':
    '© 2026 iPhoneMirror contributors · 衍生自 RayrenSX/iPhoneMirror',
  '本作品以 GPL-3.0-only 发布；第三方组件各自保留其原始许可。':
    '本作品以 GPL-3.0-only 發佈；第三方元件各自保留其原始許可。',
  '本程序按「现状」提供，不附带任何明示或默示的担保，包括适销性与特定用途适用性的担保。':
    '本程式按「現狀」提供，不附帶任何明示或默示的擔保，包括適銷性與特定用途適用性的擔保。',
};

/**
 * 繁體中文（台灣）：以繁中(香港) ZH2HK 為底，套用台灣用語差異生成。
 * 不需要把 ~250 條串逐條重翻 —— HK 繁體已是正確的繁體，只需替換幾處兩岸用語：
 *   網絡→網路 / 軟件→軟體 / 連接→連線 / 鼠標→滑鼠 / 視頻→視訊 / 硬件→硬體 / 字體→字型。
 * t() 裡 ZH2TW[zh] 找不到時再回退簡體原文。
 */
function apply_taiwan_terms(s: string): string {
  return s
    .replace(/網絡/g, '網路')
    .replace(/軟件/g, '軟體')
    .replace(/連接/g, '連線')
    .replace(/鼠標/g, '滑鼠')
    .replace(/視頻/g, '視訊')
    .replace(/硬件/g, '硬體')
    .replace(/字體/g, '字型');
}

function build_zh2tw(): Record<string, string> {
  const out: Record<string, string> = {};
  for (const key of Object.keys(ZH2HK)) {
    out[key] = apply_taiwan_terms(ZH2HK[key]);
  }
  return out;
}

/** 繁體中文（台灣）譯表（模組載入期由 ZH2HK 轉出一次，t() 內零成本）。 */
const ZH2TW: Record<string, string> = build_zh2tw();

/**
 * 主翻译函数。build() 期间调用即建立与语言档位的联动，切语言时所在组件自动重渲染。
 * @param zh 简体中文原文（同时作为 zh-CN 档与查表失败时的兜底）
 */
export function t(zh: string): string {
  const lang: string = active_lang();
  if (lang === 'zh-CN') {
    return zh;
  }
  if (lang === 'zh-TW') {
    if (ZH2TW[zh] !== undefined) return ZH2TW[zh];
    const k0: string = ZH_TO_KEY[zh] ?? '';
    if (k0 !== '') return t_key(k0, zh);
    return zh;
  }
  if (lang === 'zh-HK') {
    if (ZH2HK[zh] !== undefined) return ZH2HK[zh];
    const k: string = ZH_TO_KEY[zh] ?? '';
    return k !== '' ? t_key(k, zh) : zh;
  }
  if (lang === 'en-US' && ZH2EN[zh] !== undefined) {
    return ZH2EN[zh];
  }
  const k: string = ZH_TO_KEY[zh] ?? (EN_TO_KEY[zh] ?? '');
  return k !== '' ? t_key(k, zh) : zh;
}

/** 按上游 XAML 字符串键直接查询当前语言译文（回退 en-US，再回退 fallback 或键名）。 */
export function t_key(key: string, fallback?: string): string {
  const lang: string = active_lang();
  const dict: Record<string, string> = XAML_STRINGS[lang] ?? XAML_STRINGS['en-US'];
  const v: string | undefined = dict[key];
  if (v !== undefined) return v;
  const env: string | undefined = XAML_STRINGS['en-US'][key];
  if (env !== undefined) return env;
  return fallback !== undefined ? fallback : key;
}

/** 按上游 XAML 键取带 {0}/{1} 占位的译文并填充参数。 */
export function t_format(key: string, ...args: string[]): string {
  let text: string = t_key(key);
  for (let i = 0; i < args.length; i++) {
    text = text.split(`{${i}}`).join(args[i]);
  }
  return text;
}

/**
 * 切换语言档位（**这条路径必须保持"只写内存"**）。
 * @param index 0=跟随系统 1=简体 2=繁中(香港) 3=英文 4=繁體中文（台灣）
 *
 * ★★ 卡顿真正的根因（1.0.47）—— 旧实现在这里（哪怕延后 50ms）调了
 *   `i18n.System.setAppPreferredLanguage()`。官方口径：该调用会让应用收到
 *   onConfigurationUpdated，**框架触发整个页面树 rebuild**；社区另有"调用后 App
 *   卡死、异常捕获不到"的报告。
 *   ⇒ 它不是"延后一拍"就能化解的开销，而是**一次全局重建**，且对我们**零收益**：
 *     界面上每一个字都来自本文件的 `t()` 词典，没有任何一处读 `$r()` 资源，
 *     系统层语言偏好改不改，用户看到的字一模一样。
 *   ⇒ 结论：交互路径**不再调用**它。系统层对齐挪到下次启动时（见
 *     `sync_system_language_at_launch()`），那一刻本来就要重建一次 UI，成本为零。
 */
export function set_language(index: number): void {
  const started: number = Date.now();
  AppStorage.setOrCreate<number>(LANG_INDEX_KEY, index);
  if (index <= 0) {
    cached_system_lang = '';              // 改回跟随系统：重新解析一次系统语言
    resolved_lang = resolve_system_lang();
  } else {
    resolved_lang = LANGUAGE_TAGS[index] ?? 'zh-CN';
  }
  last_switch_cost_ms = Date.now() - started;
}

/**
 * 启动时把 AppStorage 里的档位灌进缓存。
 * ★ 必须在 UI 装载之前调（EntryAbility.onCreate）：否则首次 `t()` 会用默认值建缓存，
 *   之后再读存档就变成了"改缓存"（虽然也能生效，但首帧是错的、且少了这次计时）。
 */
export function init_language(): void {
  const index: number = AppStorage.get<number>(LANG_INDEX_KEY) ?? 0;
  set_language(index);
  last_switch_cost_ms = -1;   // 启动不算"用户切换"，别污染读数
}

/**
 * 系统层偏好语言对齐 —— **只在启动时调一次**，绝不在点击回调里调。
 *
 * 为什么还要留这一步：系统提供的那部分界面（系统分享/选择器/日期控件等，若出现）
 * 走的是系统资源，不受我们词典控制；让它们跟用户选的语言一致是合理的。
 * 代价由"启动"承担（那时 UI 还没装载，重建成本为零），而不是由"点击"承担。
 *
 * ★★ 三道闸，缺一不可：
 *   ① `system_lang_synced` —— 一个进程内只调一次；
 *   ② 与 `getAppPreferredLanguage()` 现值比较 —— 已经一致就不写（写相同值也可能触发配置更新）；
 *   ③ try/catch —— 该接口有卡死/异常捕获不到的社区报告，失败必须静默且不影响启动。
 *   档位 0（跟随系统）用官方规定的 `'default'` 清除偏好（官方文档：清除后跟随系统，
 *   且"该特性将在应用重新启动后生效"）。
 */
export function sync_system_language_at_launch(): void {
  if (system_lang_synced) {
    return;
  }
  system_lang_synced = true;
  const index: number = AppStorage.get<number>(LANG_INDEX_KEY) ?? 0;
  const target: string = (index <= 0) ? 'default' : (LANGUAGE_TAGS[index] ?? '');
  if (target === '') {
    return;
  }
  try {
    if (i18n.System.getAppPreferredLanguage() === target) {
      return;   // 已经一致：写一次相同值也可能触发一次全局重建，跳过
    }
    i18n.System.setAppPreferredLanguage(target);
  } catch (e) {
    // 系统层对齐失败只影响"系统提供的那部分界面"，我们自己的 t() 照样生效；
    // 吞掉避免把启动带崩（★ 生命周期里抛出去异常没人接管 ⇒ 整个应用被结束）。
  }
}

/** 上次语言切换自身耗时（ms）；-1 = 本次启动还没切过。用于开发者工具读数。 */
export function language_switch_cost_ms(): number {
  return last_switch_cost_ms;
}
