// SPDX-License-Identifier: GPL-3.0-only
//
// Index.ets —— iPhoneMirror 鸿蒙 PC 主界面
//
// ═══════════════════════════════════════════════════════════════════════════
//  这个文件是上游 WPF 主窗口的**逐项还原**，不是自创布局。
// ═══════════════════════════════════════════════════════════════════════════
//
//  上游是 WPF（net10.0-windows + UseWPF + WPF-UI 4.3.0），XAML 无法在
//  OHOS NEXT 上渲染（鸿蒙没有 .NET 运行时），所以只能按原版**逐项还原**为 ArkTS。
//  上游官方 Linux 版也是这个策略：src/App 的 WPF 工程原样保留，另写 src/LinuxShell
//  （Avalonia），其 csproj 注释自称 "the minimal Linux shell"。
//
//  ── 还原依据（全部逐字对照，不自由发挥） ──────────────────────────────────
//
//    布局   src/App/MainWindow.xaml                        2136 行
//    文案   src/App/Localization/Strings.zh-CN.xaml         747 行
//    配色   src/SharedUI/Themes/DarkTheme.xaml              130 行  →  common/Theme.ets
//    图标   MaterialWindow.xaml 里的 <ui:SymbolIcon Symbol="..."/> 
//           （Fluent System Icons，MIT）                     →  common/FluentIcon.ets
//
//  ── 控件级对照表（原版 XAML → 本文件） ────────────────────────────────────
//
//    ui:NavigationView (LeftMinimal)   → nav_rail()         左侧导航（收起 56 / 展开 208）
//      ├ MenuItems 投屏/投屏来源/设置/设备绑定器
//      │                               → nav_item()          图标 32px + 文字 14px
//      ├ NavigationViewItemSeparator   → Divider()           分组线
//      ├ MenuItems 输出/驱动           → nav_item()
//      └ FooterMenuItems 关于          → nav_item()
//        三个切换项高亮（is_nav_active），四个动作项分别开
//        DeviceBindingWindow / MediaOutputSettingsWindow / AboutWindow
//    HeaderPanel                       → header()           标题 24 + 副标题 12 +
//                                                            状态点 6×6 + CaptureActionButton
//    LeftPanelHost (Width=300)         → left_panel()       DevicePanel / MirroringPanel 互斥
//      ├ DevicePanel                   → device_panel()     投屏来源
//      └ MirroringPanel                → mirroring_panel()  投屏（5 个 ToolButton）
//    CenterPanel                       → center_panel()
//      ├ EnvironmentPanel              → environment_panel() 预览快捷条（6 个按钮）
//      ├ PreviewPanel                  → preview_area()     WaitingForDevice / ReadyToMirror / 画面
//      └ StatsPanel                    → stats_panel()      解码器行 + 四格统计
//    ControlPanel                      → control_panel()    右侧设置（7 张卡片）
//    FooterPanel                       → footer()           本机 USB / AirPlay，无云端中转
//
//  ── 图标：照搬，不替换 ────────────────────────────────────────────────────
//
//    原版 30 处 <ui:SymbolIcon Symbol="X" FontSize="N"/> 全部按 Symbol 名与字号搬用，
//    由 common/FluentIcon.ets 里的 FluentSymbol 组件渲染（矢量路径逐点一致）。
//    另有一处非 SymbolIcon 的手绘轮廓：WaitingForDeviceState 的手机（38×48，Stroke 2），
//    以 FluentSymbol({ iconName: 'DeviceOutline', iconOutline: true }) 还原。
//
//  ── 配色：照搬，不改一个色值 ──────────────────────────────────────────────
//
//    全部颜色来自 common/Theme.ets，该文件逐条对应 DarkTheme.xaml 的 x:Key。
//
//  ── 文案：逐字取用；仅 4 处与平台事实冲突的措辞做了最小替换 ──────────────
//
//    | 原版文案                                     | 本文件          | 为什么 |
//    |----------------------------------------------|-----------------|--------|
//    | 在 Windows 播放声音 (PlayAudioWindows)        | 在本机播放声音   | 鸿蒙上写 Windows 是错的 |
//    | 只限制 Windows 本地渲染… (RenderLimitHelp)    | 只限制本地渲染… | 同上 |
//    | …但 D3D 预览仍会使用 GPU (VideoPipeline…)     | …但鸿蒙预览仍…  | 鸿蒙用 GLES 不是 D3D |
//    | Windows USB 低延迟与 AirPlay 无线投屏 (副标题) | HarmonyOS USB…  | 同上 |
//
//    除此之外（含「投屏来源」「连接后请保持 Apple 设备解锁」「Apple 设备通道已就绪，
//    正在检查采集后端。」等）全部是 Strings.zh-CN.xaml 的原文。
//
//  ── 不做假按钮 ────────────────────────────────────────────────────────────
//
//    尚未在鸿蒙落地的能力（录制推流 / 视频应用投屏）
//    **保留原版的控件与文案**，点击后给出确切原因，绝不静默假装成功。
//    这与 Core 层「任何导出都不得在没做事时报告成功」是同一条纪律。
//
//    蓝牙反控 / 独立窗口 / 截图 / 全屏预览 已从这份清单**移出**：它们现在都有真实实现
//    （蓝牙=GattServer+BLE 广播；独立窗口=StandalonePreviewWindow；截图=
//    componentSnapshot→相册；全屏=window 沉浸切换）。截图有个已知边界：
//    SURFACE XComponent 在个别版本/设备上 componentSnapshot 可能截不到内容（得黑图）。
//
// ═══════════════════════════════════════════════════════════════════════════

import {
  initialize,
  shutdown,
  apiVersion,
  refreshDevices,
  startCaptureWithOptionsAsync,
  stopCaptureAsync,
  airplayStartAsync,
  airplayStopAsync,
  setVideoPreferences,
  stopCapture,
  getCaptureStatus,
  attachPreview,
  detachPreview,
  forcePreviewRefresh,
  setAudioEnabled,
  setAudioVolume,
  setImageAdjustments,
  setPreviewCornerProfile,
  lastError,
  usbDiagnostics,
  pairingStatus,
  pairViaUsbFd,
  getEnvironment,
  airplayStop,
  airplayGetStatus,
  setLogFile,
  DeviceInfo,
  CaptureStatus,
  AirPlayStatus,
  DecoderDiag,
  PreviewRendererDiag,
  StartCaptureOptions,
  EnvironmentDiagnostics,
} from 'libim_core.so';
import { bundleManager } from '@kit.AbilityKit';
import { open_file_manager } from './windows/FileManagerWindow';
import { open_first_run } from './windows/FirstRunSetupWindow';
import airPlayMdns from '../common/AirPlayMdns';
import { BackgroundKeepAlive } from '../common/BackgroundKeepAlive';
import { BluetoothHidPeripheral, HID_LAYOUT_MULTI, HID_LAYOUT_SINGLE } from '../common/BluetoothHidPeripheral';
import {
  DeviceCornerProfile, describe_corner_profile, log_corner_profile,
  looks_like_product_type, resolve_corner_profile_for_frame,
} from '../common/DeviceCornerProfile';
import { ReverseControlInput } from '../common/ReverseControlInput';
import {
  describe_driver_state,
  read_driver_state,
  UsbDriverState,
} from '../common/UsbDriverState';
import { scan_usb_host, UsbHostScan } from '../common/UsbHostProbe';
import {
  open_usb_fd_channel, reset_usb_fd_channel, UsbFdChannel,
  detect_apple_device_now,
} from '../common/UsbManagerHost';
import { check_ddk_usb_permission, DdkPermissionGrant } from '../common/UsbPermission';
import {
  DriverBindState, ensure_usb_driver_bound, reset_usb_driver_bind_retry, usb_driver_bind_state,
} from '../common/UsbDriverBinder';
import window from '@ohos.window';
import display from '@ohos.display';
// 官方沉浸光感下拉（bindMenu 命令菜单 + systemMaterial 玻璃触发器，见 MaterialSelect.ets）。
import { MaterialSelect } from '../common/MaterialSelect';
// 反向控制期间要收起本地系统指针（见 apply_pointer_visibility）。
// setPointerVisibleSync 是 @since 10，低于本工程 compileSdkVersion(23)，可用。
import pointer from '@ohos.multimodalInput.pointer';
import pasteboard from '@ohos.pasteboard';
import common from '@ohos.app.ability.common';
import ConfigurationConstant from '@ohos.app.ability.ConfigurationConstant';
import { BusinessError } from '@ohos.base';
// 截图：截取预览 XComponent（id='preview'）当前画面并存入应用私有目录。
// componentSnapshot 是 @since 10，低于本工程 compileSdkVersion(23)，可用。
import componentSnapshot from '@ohos.arkui.componentSnapshot';
import image from '@ohos.multimedia.image';
import fs from '@ohos.file.fs';
import { FluentSymbol } from '../common/FluentIcon';
import {
  NAV_RAIL_COMPACT,
  NAV_RAIL_OPEN,
  DEVICE_PANEL_WIDTH,
  COLUMN_GAP,
  CAPTURE_ACTION_WIDTH,
  CAPTURE_ACTION_HEIGHT,
  CAPTURE_ACTION_RADIUS,
  ICON_TEXT_GAP_CARD,
  ICON_TEXT_GAP_QUICK,
  RADIUS_CONTROL,
  RADIUS_CARD,
  DARK,
  LIGHT,
  ThemeColors,
} from '../common/Theme';
import { THEME_PREF_KEY, THEME_SCHEME_KEY, recomputeThemeScheme } from '../common/theme_manager';
import {
  WindowServices,
  ImageAdjustmentValues,
  ImageAdjustmentResult,
  STANDALONE_ABILITY,
  STANDALONE_ALIVE_KEY,
  STANDALONE_CLOSE_REQUEST_KEY,
  STANDALONE_CHROME_NOTICE_KEY,
  STANDALONE_NOTICE_KEY,
  REVERSE_CONTROL_DISABLED_KEY,
  HIDE_POINTER_ON_TAKEOVER_KEY,
  DEVELOPER_MODE_KEY,
  APP_WINDOW_VISIBLE_KEY,
  WINDOW_SHADOW_RESULT_KEY,
  PERSIST_READ_RESULT_KEY,
  PERSIST_WRITE_RESULT_KEY,
} from '../common/WindowServices';
import { SecondaryButton, SUBWINDOW_ERROR_KEY, SubWindowHost } from '../common/SubWindow';
import {
  save_hide_pointer_preference,
  save_tray_preferences,
} from '../common/AppPreferences';
import {
  open_image_settings,
  DEFAULT_BRIGHTNESS, DEFAULT_CONTRAST, DEFAULT_SATURATION, DEFAULT_GAMMA,
} from './windows/ImageSettingsWindow';
import { open_advanced_settings, AdvancedSettingsArgs } from './windows/AdvancedSettingsWindow';
import { open_about } from './windows/AboutWindow';
import { open_developer_tools } from './windows/DeveloperToolsWindow';
import { open_device_trust, DEVICE_TRUST_ANSWER_KEY } from './windows/DeviceTrustWindow';
import { open_developer_details, DEV_DETAILS_TEXT_KEY } from './windows/DeveloperDetailsWindow';
import { open_media_output_settings } from './windows/MediaOutputSettingsWindow';
import { open_projection_settings, OUT_KEY_SEPARATE_WINDOW_REQUESTED,
  OUT_KEY_START_REQUESTED, OUT_KEY_STOP_REQUESTED } from './windows/ProjectionSettingsWindow';
import { open_standalone_preview } from './windows/StandalonePreviewWindow';
import { open_shortcut_settings } from './windows/ShortcutSettingsWindow';
import { open_window_style } from './windows/WindowStyleSettingsWindow';
import { open_keyboard_mapping } from './windows/KeyboardMappingWindow';
import {
  open_bluetooth_control_waiting,
  open_bluetooth_control_connected,
  open_bluetooth_control_failure,
  WINDOW_NAME as BLUETOOTH_NOTICE_WINDOW,
} from './windows/BluetoothControlNoticeWindow';
import { open_bluetooth_client_binding, clients_from_hid } from './windows/BluetoothClientBindingWindow';
import { open_device_binding } from './windows/DeviceBindingWindow';
import {
  show_capture_error,
  show_capture_stopped_then,
  is_no_ping_timeout,
} from './windows/CaptureStatusNoticeWindow';
import { open_capture_recovery } from './windows/CaptureRecoveryWindow';
import { open_startup_error } from './windows/StartupErrorWindow';
import { open_usb_projection_mode_info } from './windows/UsbProjectionModeInfoWindow';
import { open_projection_protocol_info } from './windows/ProjectionProtocolInfoWindow';
import { open_preview_toolbar_settings, default_toolbar_draft_json } from './windows/PreviewToolbarSettingsWindow';
import { open_ipa_signing_profiles } from './windows/IpaSigningProfilesWindow';
import { open_transfer_window } from './windows/TransferWindow';
import { open_ocr_workflow } from './windows/OcrWorkflowWindow';
import { open_control_input_mode_info } from './windows/ControlInputModeInfoWindow';
import { open_reverse_control_status, RcStatusSnapshot } from './windows/ReverseControlStatusWindow';
import { open_tray_panel, TrayPanelOptions } from './windows/TrayPanelWindow';
import { open_component_download } from './windows/ComponentDownloadWindow';
import { open_preview_file_transfer } from './windows/PreviewFileTransferWindow';
import { open_preview_ipa_install } from './windows/PreviewIpaInstallWindow';
import { open_preview_ipa_action, PreviewIpaAction } from './windows/PreviewIpaActionWindow';
import {
  UsbProjectionModeOption,
  USB_PROJECTION_MODES,
} from '../common/UsbProjectionMode';
import { save_language_preference, save_theme_preference } from '../common/AppPreferences';
import { t, t_key, t_format, set_language, active_lang, LANGUAGE_LABELS, LANG_INDEX_KEY } from '../common/i18n';
import { preferences } from '@kit.ArkData';
import picker from '@ohos.file.picker';
import { GlowLayer } from '../common/GlowLayer';
import { status_glow_color, status_glow_animation } from '../common/GlowConfig';
import { MINIMIZE_TO_TRAY_KEY } from '../common/WindowServices';
import { TrayManager } from '../common/TrayManager';
import { confirm_prompt } from './windows/AppPromptWindow';
import { SegmentButton, SegmentButtonItemTuple, SegmentButtonOptions } from '@kit.ArkUI';

interface HubMenuActionItem {
  value: string;
  action: () => void;
}


// ───────────────────── 选项（对照原版 ItemsSource / ComboBox） ─────────────────────

// Strings: ResolutionNative / Resolution1080p / Resolution720p / Resolution540p
const RESOLUTION_PRESETS: SelectOption[] = [
  { value: '原生（不限制渲染尺寸）' },
  { value: '1080p（1920×1080）' },
  { value: '720p（1280×720）' },
  { value: '540p（960×540）' },
];
// Strings: RenderLimitFormat "渲染上限 {0}" 的短标签
const RESOLUTION_SHORT: string[] = ['原生', '1080p', '720p', '540p'];
// RESOLUTION_PRESETS 对应的像素值，原样交给 im_set_video_preferences /
// im_start_capture_with_options 的 requested_width/height（0×0 = 不限制本地渲染尺寸）。
const RESOLUTION_WIDTH: number[] = [0, 1920, 1280, 960];
const RESOLUTION_HEIGHT: number[] = [0, 1080, 720, 540];

// Strings: DecoderAuto / DecoderHardwarePreferred / DecoderSoftwareCompatible
const DECODER_PREFERENCE_LABELS: string[] = ['自动（推荐）', '硬件优先', '软件兼容'];
const DECODER_PREFERENCE_OPTIONS: SelectOption[] = [
  { value: '自动（推荐）' },
  { value: '硬件优先' },
  { value: '软件兼容' },
];

// Strings: WirelessProfileMaximum / 1080p / 720p / 540p
const WIRELESS_PROFILE_LABELS: string[] = [
  '原画（最高 5120×2880 · 60 fps）',
  '1080p（推荐 · 60 fps）',
  '720p（流畅 · 30 fps）',
  '540p（弱网 · 30 fps）',
];
const WIRELESS_PROFILE_OPTIONS: SelectOption[] = [
  { value: '原画（最高 5120×2880 · 60 fps）' },
  { value: '1080p（推荐 · 60 fps）' },
  { value: '720p（流畅 · 30 fps）' },
  { value: '540p（弱网 · 30 fps）' },
];

// 原版卡片 3 的 ItemsSource 是 MainViewModel.UsbProjectionModes（UsbProjectionModeOption 列表），
// 每项含 Label / Advantage / Disadvantage / Notice 四段文案，ⓘ 按钮把整项传给
// UsbProjectionModeInfoWindow。所以这里直接用 common/UsbProjectionMode.ets 的同一张表，
// 不再另抄一份只有 Label 的常量（两个真值来源一定会漂移）。

/** 原版 UsbModeInfoButton 样式：18×18 / Padding 0 / 圆角 9 / 边框 1 / 文字 "!" 11 Bold。 */
const USB_MODE_INFO_BUTTON_SIZE: number = 18;
const USB_MODE_INFO_BUTTON_RADIUS: number = 9;
/** 原版 ItemTemplate 里 Label 的 Margin="0,0,20,0"（给 ⓘ 让位）。 */
const USB_MODE_LABEL_RIGHT_MARGIN: number = 20;
/** 原版 UsbModeTabItem 样式：Margin 2 / Padding 7,6 / MinHeight 38 / 圆角 10。 */
const USB_MODE_ITEM_MARGIN: number = 2;
const USB_MODE_ITEM_CORNER: number = 12;

// Strings: ApplicationModeLightweight / ApplicationModeComplete
const APPLICATION_MODE_LABELS: string[] = ['轻量模式', '完整模式'];
const APPLICATION_MODE_OPTIONS: SelectOption[] = [
  { value: '轻量模式' },
  { value: '完整模式' },
];

// Strings: LanguageSystem / LanguageChinese / LanguageTraditionalChineseHongKong / LanguageEnglish
// 上游 MainWindow.xaml 语言下拉顺序：系统、简中、繁港、繁台、英文、西语、日语。
// LANGUAGE_UI_ORDER 把显示位置映射回原有 LANGUAGE_TAGS 索引，老用户已存偏好不受影响。
const LANGUAGE_UI_ORDER: number[] = [0, 1, 2, 4, 3, 6, 5];
function language_options(): SelectOption[] {
  const keys: string[] = [
    'LanguageSystem', 'LanguageChinese', 'LanguageTraditionalChineseHongKong',
    'LanguageTraditionalChineseTaiwan', 'LanguageEnglish', 'LanguageSpanish', 'LanguageJapanese'
  ];
  return keys.map((k: string): SelectOption => ({ value: t_key(k) }));
}
function language_display_index(realIndex: number): number {
  const pos: number = LANGUAGE_UI_ORDER.indexOf(realIndex);
  return pos >= 0 ? pos : 0;
}

function theme_options(): SelectOption[] {
  return ['ThemeSystem', 'ThemeDark', 'ThemeLight'].map((k: string): SelectOption => ({ value: t_key(k) }));
}

// 原版 FrameRates 集合：[120, 60, 30, 24]（降序，含 24fps）
const FRAME_RATE_LABELS: string[] = ['120', '60', '30', '24'];
// 对应的数值，原样交给采集参数（targetFps）。
const FRAME_RATE_VALUES: number[] = [120, 60, 30, 24];
const FRAME_RATE_OPTIONS: SelectOption[] = [
  { value: '120' },
  { value: '60' },
  { value: '30' },
  { value: '24' },
];

// 与 CoreApi.h 的 CaptureState 同值；文案取自 Strings.zh-CN.xaml 的 Capture* 系列。
const STATE_NAMES: string[] = [
  '等待设备',                 // 0 Idle             ← CaptureIdle
  '正在启用 USB 投屏接口…',   // 1 ActivatingUsb    ← CaptureActivating
  '等待 Apple 设备投屏接口…', // 2 WaitingForDevice ← CaptureWaitingDevice
  '正在建立投屏会话…',        // 3 Handshaking      ← CaptureHandshaking
  '正在投屏',                 // 4 Streaming        ← CaptureStreaming
  '正在停止投屏…',            // 5 Stopping         ← CaptureStopping
  '投屏已停止',               // 6 Stopped          ← CaptureStopped
  '投屏出现错误',             // 7 Error            ← CaptureError
];

// ───────────────────────── 导航项 ─────────────────────────

/** 一个导航项：原版 NavigationViewItem 的 Content + Icon + ToolTip。 */
class NavEntry {
  key: string;
  label: string;      // Content
  iconName: string;   // ui:SymbolIcon Symbol
  iconSize: number;   // ui:SymbolIcon FontSize
  tooltip: string;    // ToolTip

  constructor(key: string, label: string, iconName: string, iconSize: number,
    tooltip: string) {
    this.key = key;
    this.label = label;
    this.iconName = iconName;
    this.iconSize = iconSize;
    this.tooltip = tooltip;
  }
}

// 顺序即原版顺序：MenuItems（投屏 / 投屏来源 / 设置 / 设备绑定器）→ Separator →
// （输出 / 驱动）。图标与字号逐条取自 MainWindow.xaml 的 SymbolIcon 声明：
//   MirroringPanelToggle  PhoneDesktop24   20
//   DevicePanelToggle     ProjectionScreen24 20
//   SettingsPanelToggle   Settings24       20
//   DeviceBindingNavButton UsbPlug24       20   ← Content=NavDeviceBinding「设备绑定器」
//   OutputNavButton       VideoRecording20 20
//   DriverManagerButton   DeveloperBoard20 20
function nav_main(): NavEntry[] {
  return [
    new NavEntry('mirroring', t_key('NavMirroring'), 'PhoneDesktop24', 20, t_key('NavMirroringDescription')),
    new NavEntry('devices', t_key('NavDevices'), 'ProjectionScreen24', 20, t_key('NavDevicesDescription')),
    new NavEntry('hub', t_key('DeviceHubPanelTitle'), 'Apps24', 20, t_key('DeviceHubPanelNavHint')),
    new NavEntry('settings', t_key('NavSettings'), 'Settings24', 20, t_key('NavSettingsDescription')),
    new NavEntry('binding', t_key('NavDeviceBinding'), 'UsbPlug24', 20, t_key('NavDeviceBindingDescription')),
    new NavEntry('output', t_key('NavOutput'), 'VideoRecording20', 20, t_key('NavOutputDescription')),
    new NavEntry('driver', t_key('NavDriver'), 'DeveloperBoard20', 20, t_key('NavDriverDescription')),
  ];
}
// 原版在 DeviceBindingNavButton 之后放 <ui:NavigationViewItemSeparator/>，
// 即前 4 项属于 MenuItems 的第一组。
const NAV_SEPARATOR_AT: number = 4;
// FooterMenuItems
function nav_footer(): NavEntry {
  return new NavEntry('about', t_key('NavAbout'), 'Info24', 20, t_key('NavAboutDescription'));
}                           // Strings: NavAbout(NavAboutDescription)

// ───────────────────────── ShellNavigationItem 模板尺寸（MainWindow.xaml:132–244） ─────────────────────────
// 图标列 ColumnDefinition Width="48"（图标在该列内居中）；
// 项根 Grid Height = MinHeight = 44；InteractionBackground Margin="4,0" CornerRadius=7；
// ActiveIndicator 3×18 Margin="4,0,0,0" 垂直居中 CornerRadius=2；
// PaneItemText Margin="8,0,12,0" FontSize=13。
const NAV_ICON_COLUMN: number = 48;
const NAV_ITEM_HEIGHT: number = 44;
const NAV_ITEM_BG_INSET: number = 4;
// 导航项 / 汉堡按钮 hover 高亮的圆角（CONTROL 档 = 10）。
// ★ 2026-10-18 修正：曾被一刀切成 16，40×44 的高亮块被钳成近乎胶囊的圆团，
//   「圆角方块」观感消失（用户反馈）。Apple 侧栏选中态就是**连续的圆角方块**：
//   半径取项高的约 1/4（44/4≈11），拐角柔和但方块感清晰。
const NAV_ITEM_BG_RADIUS: number = 7;
const NAV_ACTIVE_BAR_WIDTH: number = 3;
const NAV_ACTIVE_BAR_HEIGHT: number = 18;
/**
 * 导航栏展开/收起动画时长（ms）。实测 WPF-UI 4.3.0 的 PaneStates Storyboard：
 * PaneGrid Width 40↔OpenPaneLength，Duration 0:0:.16，AccelerationRatio 0.4
 * （先加速后匀速）——这里取 160ms，曲线用 EaseInOut 近似。
 */
const NAV_EXPAND_ANIM_MS: number = 160;
/** 三横线按钮按压缩放：WPF-UI BasePaneButtonStyle 的 IconScaleTransform 1.0→0.66。 */
const NAV_TOGGLE_PRESSED_SCALE: number = 0.66;
/** 三横线按钮按压缩放时长（两个 EventTrigger 各 0:0:0.08）。 */
const NAV_TOGGLE_PRESSED_MS: number = 80;

/**
 * 导航项名称气泡（原版 ToolTip）的时序。原版 XAML 只写了
 * ToolTip="{DynamicResource NavXxxDescription}"，一行时序设置都没有 ——
 * 也就是说走的是 **WPF 内建默认值**（dotnet/wpf 的 ToolTipService.cs 实测）：
 *   InitialShowDelay 默认 1000ms → hover 停留满 1 秒才弹
 *   BetweenShowDelay 默认 100ms  → 上一处 tooltip 刚消失 100ms 内移到下一处则立即弹
 *   ShowDuration     默认 Int32.MaxValue → 鼠标不移开就一直显示
 */
const NAV_TOOLTIP_INITIAL_DELAY_MS: number = 1000;
const NAV_TOOLTIP_BETWEEN_DELAY_MS: number = 100;

/**
 * 气泡样式：逐条取自 WPF-UI 4.3.0 库的 ToolTip.xaml（DefaultToolTipStyle）——
 *   MaxWidth 260 / FontSize 12 / LineHeight 16 / CornerRadius 4 / BorderThickness 1
 *   Border.Padding 8 + ContentPresenter.Margin 4 → 文字距边框 12
 *   配色三键见 common/Theme.ets 的 TOOLTIP_*（库 Theme/Dark.xaml 取值）
 *   阴影 DropShadowEffect BlurRadius 10 / ShadowDepth 5 / Opacity 0.135 / #202020
 * 为什么自绘而不是用 PopupOptions 的 message：message 形式改不了内边距、行高与边框。
 */
const NAV_TOOLTIP_MAX_WIDTH: number = 260;
const NAV_TOOLTIP_RADIUS: number = 16;
const NAV_TOOLTIP_PADDING: number = 12;   // Padding 8 + Margin 4
const NAV_TOOLTIP_FONT_SIZE: number = 12;
const NAV_TOOLTIP_LINE_HEIGHT: number = 16;
/** 阴影色：#202020、Opacity 0.135 → alpha 0x22（ArkUI 用 #AARRGGBB）。 */
const NAV_TOOLTIP_SHADOW_COLOR: string = '#22202020';
const NAV_TOOLTIP_SHADOW_RADIUS: number = 10;
const NAV_TOOLTIP_SHADOW_OFFSET_Y: number = 5;

/**
 * 鸿蒙版尚未落地的工具动作。这些按钮**恒为灰态**，点击只弹「敬请期待」，
 * 不给任何"看起来能用"的假门槛（此前的写法是它们在投屏中会变成可点，点完
 * 只往设置面板写一行字，用户白点一场）。
 *
 * ★ 'media'（录制与推流）已移出：录制已接入鸿蒙官方屏幕录制（AVScreenCaptureRecorder），
 *   点击直接打开「输出设置」窗口；推流与虚拟摄像头在窗口内如实提示尚未实现。
 * 'image'（画面调节）与 'refresh'（刷新画面）是已实现功能，不在此列 ——
 * 它们灰掉只是因为当前还没开始投屏。
 *
 * ★ 'bluetooth'（蓝牙反向控制）已于 1.0.24 从本清单**移出**：鸿蒙侧现在真的实现了
 *   BLE HID 外设（ets/common/BluetoothHidPeripheral.ets，用 GattServer +
 *   startAdvertising 复刻上游的 GattServiceProvider），但它仍是**实验性**（见 1.0.24）。
 *
 * ★ 'window'（独立窗口）已移出：渲染器本来就能重挂 surface
 *   （OhosPreviewRenderer 在渲染线程里 destroy_gl → create_gl 新 id），
 *   加上 pages/windows/StandalonePreviewWindow.ets，它已经是真功能。
 *
 * ★ 'screenshot'（截图）/ 'fullscreen'（全屏预览）本次移出：截图用
 *   componentSnapshot 截预览 XComponent 当前帧并存入相册（见 capture_screenshot，
 *   已知边界：SURFACE XComponent 在个别版本/设备上可能截不到内容，得黑图就是没截到）；
 *   全屏预览用 window.setWindowLayoutFullScreen + 隐藏系统栏切换。两者可用性都改为
 *   "真有画面时可用"，不再是"未实现"。
 */
const NOT_IMPLEMENTED_ACTIONS: string[] = [
];

/** 「敬请期待」浮层的停留时长（ms）。够看清、又不至于挡着后续操作。 */
const COMING_SOON_DURATION_MS: number = 2200;

/**
 * 未实现功能卡片（当前仅剩「视频应用投屏」）整体压暗的不透明度。
 * 与禁用按钮的 0.34 取值不同：卡片里还要读说明文字，压太暗就看不见了。
 *
 * （「蓝牙反控鼠标设置」卡片本次已取消灰化 —— 那项功能真的做出来了。）
 */
const NOT_IMPLEMENTED_CARD_OPACITY: number = 0.55;

/**
 * 反控状态条 / 状态行上的文案（**每个状态都带「（实验）」**）。
 *
 * ★ 为什么要把成熟度写进**每一个**取值里，而不是只在设置卡片里说明一次：
 *   预览快捷条上那颗按钮此前显示「蓝牙反向控制已广播」—— 那只说明 GATT 服务
 *   真的起来了（`isAdvertising()` 为真），**不代表这条链路可用**：iPhone 侧至今
 *   仍可能完全不出现指针。用户看到「已广播」就会读成"功能好了"，然后把
 *   "连上了没反应"当成新 bug 报回来 —— 这是本项目"不许假成功"纪律在**文案**上的
 *   落地：状态可以真，但不能只报好消息。
 *
 * 取值：未启用 / 已广播 / 已连接；三种都拼上（实验）。
 */
function reverse_label(state: string): string {
  return `蓝牙反控（实验）${state}`;
}

/**
 * 窗口三键（最小化 / 最大化 / 关闭）由**系统**绘制在窗口右上角。
 * 本项目隐藏了窗口装饰栏（沉浸式标题栏，对应上游 WPF ExtendsContentIntoTitleBar），
 * 系统仍会在右上角画三键，且它会浮在应用内容之上 —— 所以应用内容必须在右侧把这块
 * 让出来，否则状态点 / 「开始投屏」按钮会被三键压住。
 * 鸿蒙 PC 三键每个约 46vp，三个 + 右边距按 144vp 预留。
 */
const TITLE_BUTTON_RESERVED_WIDTH: number = 144;
// 标题栏高度：**必须与 EntryAbility 的 setWindowDecorHeight(56) 保持一致**。
// ★ 2026-10-17 对齐三键（用户要求"标题块中心和三键持平"）：系统三键在装饰带内
//   垂直居中，装饰带 56 ⇒ 三键中心在 y=28；header 内容行只要也占满 56 并自身
//   垂直居中，中心同为 28 ⇒ 标题块中心与三键严格持平。
//   （此前 60 与装饰带 56 不等，且内容行被 TopStart 顶在 header 顶部，
//   中心落在 ~22vp，比三键中心高了约 6vp。）
// 必须显式给出——header 的 Stack 里有一层 height('100%') 的边缘辉光 GlowLayer，
// 不给固定高度会形成"100% 引用未定高父级"的循环测量，实测辉光层会把 header
// 撑到整列可用高度（布局塌陷）。
const HEADER_HEIGHT: number = 56;
// 系统标题栏/三键区高度（与 EntryAbility.setWindowDecorHeight 一致）。
// ★ 2026-10-17 修正（用户反馈"顶上往下了，应该往上移"）：此前这里又加了 56 的顶部
//   内边距，与 EntryAbility 里 setWindowDecorHeight(56) **已经**为系统三键预留的那
//   一段重复叠加 ⇒ 自绘标题被整体推到 y≈112，窗口顶部空出一大片。
//   三键区的纵向让位由 setWindowDecorHeight 负责，横向让位由 header 右侧的
//   TITLE_BUTTON_RESERVED_WIDTH 负责 ⇒ 这里改回 0，标题回到窗口最顶端。
const TITLE_BAR_TOP_PADDING_VP: number = 0;

/**
 * 设备枚举周期。原版是 MainWindow 里 2 秒一次的 DispatcherTimer → RefreshAsync
 * （MainWindow.xaml.cs:356 `_refreshTimer.Interval = TimeSpan.FromSeconds(2)`）；
 * 本移植的界面心跳是 500ms，攒够 4 次即 2 秒跑一轮。
 */
const DEVICE_POLL_TICKS: number = 4;

/** 在设备列表里按 udid 找回同一个来源；没有则返回 null（原版按 UdidEquals 匹配）。 */
function find_device(list: DeviceInfo[], udid: string): DeviceInfo | null {
  if (udid.length === 0) {
    return null;
  }
  for (let i = 0; i < list.length; i++) {
    if (list[i].udid === udid) {
      return list[i];
    }
  }
  return null;
}

/**
 * 设备清单的指纹（本轮枚举到的 udid 序列）。
 * 设备每 2 秒枚举一次，但 @State 数组每次赋新对象都会触发一次重渲染，
 * 所以只有指纹变了才写回 devices。
 */
function device_signature(list: DeviceInfo[]): string {
  let out: string = '';
  for (let i = 0; i < list.length; i++) {
    out += `${list[i].udid}|`;
  }
  return out;
}

// ───────────────────────── 复用样式 ─────────────────────────

// @Extend 必须定义在文件顶层。这里只做「无参样式」，可变的显隐/使能状态在调用处叠加。

/** 原版 WorkspaceCardBorder：设备面板 / 投屏面板 / 统计面板的外壳。
 *  圆角走 RADIUS_SURFACE(16)：这是撑满主界面分区的「面板容器」（Theme.ets 分级里
 *  SURFACE 档的定义就是面板容器），与窗口同级，不是容器内的卡片。 */
@Extend(Column)
function workspace_card(colors: ThemeColors) {
  .backgroundColor(colors.CARD)
  .borderRadius(16)
  .border({ width: 1, color: colors.BORDER_SOFT })
}

/** 原版 ControlSectionCard：设置面板里的卡片。
 *  圆角走 RADIUS_CARD(12)：容器内的内容卡片档。本文件中 36±4 高的按钮 / 输入框 /
 *  分段项统一走 RADIUS_CONTROL(10)，设备行 / 设置分区走 RADIUS_CARD(12)，
 *  只有面板外壳 / 预览画布 / tooltip 等窗口级容器保留 16（见 Theme.ets 圆角阶梯）。 */
@Extend(Column)
function control_card(colors: ThemeColors) {
  .width('100%')
  .padding(12)
  .backgroundColor(colors.CARD)
  .borderRadius(RADIUS_CARD)
  .border({ width: 1, color: colors.BORDER_SOFT })
  .margin({ bottom: 10 })
}

// 兜底调色板：仅在 DARK / LIGHT 因增量构建缓存或旧包异常为 undefined 时使用，
// 保证首屏不崩。正常路径下 T 始终返回 common/Theme.ets 的 DARK / LIGHT。
// 必须与 ThemeColors 接口逐字段对齐（ArkTS 禁止无类型对象字面量 / any / unknown）。
const FALLBACK_COLORS: ThemeColors = {
  ACCENT: '#FF69B1F8',
  ACCENT_HOVER: '#FF8CC6FF',
  APP_BACKGROUND: '#E61F1F1F',
  BACKGROUND: '#FF1F1F1F',
  BORDER: '#24FFFFFF',
  BORDER_SOFT: '#14FFFFFF',
  CAPTURE_ACTION_TEXT: '#FFFFFFFF',
  CAPTURE_START: '#FF0A67D0',
  CAPTURE_START_BORDER: '#FF78BAFF',
  CAPTURE_START_HOVER: '#FF0A5FAF',
  CAPTURE_STOP: '#FFC9363E',
  CAPTURE_STOP_BORDER: '#FFFF979C',
  CAPTURE_STOP_HOVER: '#FFB92F38',
  CARD: '#A6292929',
  CARD_HOVER: '#C42E2E2E',
  COMBO_BACKGROUND: '#14FFFFFF',
  COMBO_BORDER_HOVER: '#52FFFFFF',
  COMBO_HOVER: '#20FFFFFF',
  COMBO_ITEM_HOVER: '#20FFFFFF',
  COMBO_ITEM_SELECTED: '#28FFFFFF',
  COMBO_ITEM_SELECTED_HOVER: '#38FFFFFF',
  COMBO_OPEN: '#2AFFFFFF',
  COMBO_POPUP: '#F2292929',
  CONTROL_DIVIDER: '#26FFFFFF',
  CONTROL_FILL: '#14FFFFFF',
  CONTROL_HOVER: '#33FFFFFF',
  CONTROL_PRESSED: '#45FFFFFF',
  DANGER: '#FFC9363E',
  DANGER_BORDER: '#FFFFAAA5',
  DANGER_BUTTON_TEXT: '#FFFFFFFF',
  DANGER_HOVER: '#FFD13D45',
  DANGER_HOVER_BORDER: '#FFFFCBC8',
  DANGER_PRESSED: '#FFA82830',
  DANGER_PRESSED_BORDER: '#FFFF8E87',
  DIALOG_SURFACE: '#F2242424',
  ERROR: '#FFFF6961',
  ERROR_SURFACE: '#22FF6961',
  FOCUS_STROKE: '#FF69B1F8',
  ICON_BUTTON_HOVER: '#1FFFFFFF',
  ICON_BUTTON_PRESSED: '#33FFFFFF',
  MEDIA_OVERLAY: '#E6222226',
  MEDIA_OVERLAY_TEXT: '#FFF7F7F8',
  MUTED: '#FFB7B7BC',
  MUTED_TEXT: '#FFB7B7BC',
  ON_ACCENT: '#FF0F1419',
  OVERLAY: '#D91F1F22',
  PANEL: '#B3242424',
  PANEL_ALT: '#D1292929',
  PREVIEW_BORDER: '#FF3C3C40',
  PREVIEW_CHROME: '#EE0B0B0C',
  PREVIEW_MUTED_TEXT: '#FFB8B8BD',
  PREVIEW_PANEL_ALT: '#FF111113',
  PREVIEW_TEXT: '#FFF5F5F7',
  PRIMARY_ACTION: '#FF479EF5',
  PRIMARY_ACTION_BORDER: '#FF9BCEFF',
  PRIMARY_ACTION_DISABLED: '#FF3A3A3D',
  PRIMARY_ACTION_DISABLED_TEXT: '#FFB8B8BD',
  PRIMARY_ACTION_FOCUS: '#FF0F1419',
  PRIMARY_ACTION_HOVER: '#FF62ABF5',
  PRIMARY_ACTION_HOVER_BORDER: '#FFC4E1FF',
  PRIMARY_ACTION_PRESSED: '#FF2886DE',
  PRIMARY_ACTION_PRESSED_BORDER: '#FF79BDF8',
  PRIMARY_ACTION_TEXT: '#FF0F1419',
  SCROLL_THUMB: '#70FFFFFF',
  SCROLL_THUMB_HOVER: '#94FFFFFF',
  SCROLL_THUMB_PRESSED: '#A6FFFFFF',
  SCROLL_TRACK: '#00FFFFFF',
  SCROLL_TRACK_HOVER: '#24FFFFFF',
  SELECTION: '#24FFFFFF',
  SHORTCUT_CLEAR_ICON: '#FFFFFFFF',
  SIDEBAR: '#C41F1F1F',
  SLIDER_THUMB_BORDER: '#FF479EF5',
  SLIDER_THUMB_FILL: '#FFF5F5F7',
  SLIDER_THUMB_HOVER: '#FFFFFFFF',
  SLIDER_TRACK: '#3DFFFFFF',
  STATUS_APPLIED: '#FF6CCB8F',
  STATUS_FAILED: '#FFFF6961',
  STATUS_PENDING: '#FFFFC55C',
  SUCCESS: '#FF6CCB8F',
  SUCCESS_SURFACE: '#226CCB8F',
  TEXT: '#FFF5F5F7',
  TEXT_SELECTION: '#805CAFFB',
  TOOLTIP_BACKGROUND: '#FF2C2C2C',
  TOOLTIP_BORDER: '#33000000',
  TOOLTIP_FOREGROUND: '#FFFFFFFF',
  WARNING: '#FFFFC55C',
  WARNING_SURFACE: '#22FFC55C',
  WINDOW_BACKGROUND: '#FF1F1F1F',
  WORKSPACE_CARD: '#00FFFFFF',
  WORKSPACE_CARD_HOVER: '#14FFFFFF',
  WORKSPACE_ITEM_SELECTED: '#28479EF5',
  WORKSPACE_ITEM_SELECTED_BORDER: '#FF69B1F8',
};

// ═══════════ 状态驱动的按钮 / 统计格 / 设备行（@Component，不是 @Builder） ═══════════
//
// ★ 为什么这几处必须是 @Component —— 这就是用户报的「这些按钮不能实时刷新」的根因。
//
//   ArkUI 对 @Builder 的刷新有两条硬规定（state-management/arkts-builder）：
//     ·「@Builder 传入的参数是**两个或两个以上**，且未使用按回调传递参数，
//        不会触发动态渲染 UI。」
//     ·「**按值传递**参数时，当传递的参数为状态变量时，状态变量的改变**不会**
//        引起 @Builder 函数内的 UI 刷新。」（只有「仅一个参数 + 直接传对象字面量」
//        才走按引用传递、才会刷新）
//
//   而原来这几处恰好全踩中：**凡"会变的东西"都是经参数传进去的**。
//     · tool_button / quick_button  5 个参数（含可用性 usable 与文案 label）
//     · stat_cell                   3 个参数（含分辨率/帧率/延迟/音频的值）
//   ⇒ 这两类**确定**冻在首帧，症状就是用户截图那两条：投屏已经开始了，
//     「独立窗口」「刷新画面」还是灰的；蓝牙连上了，状态条上还写着「蓝牙反向控制未启用」。
//     （截图里唯一亮着的「调节画面」恰好是把可用性写死 true 的那个 —— 这条判据自证。）
//
//   device_row 属**另一类**：1 个参数（device），参数本身不变，会变的是 body 内部
//   读的 this.selectedUdid。这一类的刷新行为官方文档没有直说（"按值传参不刷新"讲的
//   是参数变化），本工程也拿不到反例，所以**不宣称它坏了**；但它与上面几处一样是
//   不可依赖的 —— 改成 @Prop 下发后行为变成确定的，代价为零，故一并做掉。
//   凡"选中态 / 可用性 / 动态文案"一律不走 @Builder 参数，这条规矩比个案结论可靠。
//
//   @Prop 是 ArkUI 里「父组件给新值 ⇒ 子组件一定重建」的稳定通道，本工程已有先例
//   （BluetoothClientBindingWindow 的 RefreshIconButton、AboutWindow 的 SettingsToggle）。
//   故这几处一律：**会变的东西走 @Prop 下发，不变的东西走普通字段；主题由子组件自己
//   订阅 @StorageLink（theme_manager.ets 的设计即如此，不必把调色板层层传下去）。**
//   代价是父组件每轮 poll_status 重建时子组件也跟着重建 —— 主界面本来就是 500ms
//   整体重算一次，不额外增加负担。
//
// ⚠️ 命名：@Prop 有几个保留名（enabled / background / borderColor …），
//    所以可用性字段叫 usable / selected，不叫 enabled。

/** 「投屏」面板里的一条 ToolButton（整行宽：图标 + 文字 + 右侧留白）。 */
@Component
struct ToolPanelButton {
  @StorageLink(THEME_SCHEME_KEY) scheme: string = 'dark';
  @Prop btnLabel: string = '';
  @Prop iconName: string = '';
  @Prop iconSize: number = 16;
  @Prop usable: boolean = false;
  on_action: () => void = (): void => {};
  on_blocked: () => void = (): void => {};

  private palette(): ThemeColors {
    const p: ThemeColors | undefined = this.scheme === 'dark' ? DARK : LIGHT;
    return p ?? FALLBACK_COLORS;
  }

build() {
    Row() {
      Row() {
        FluentSymbol({
          iconName: this.iconName,
          iconSize: 18,
          iconColor: this.usable ? this.palette().TEXT : this.palette().MUTED_TEXT,
        })
      }
      .width(24)
      .justifyContent(FlexAlign.Start)

      Text(this.btnLabel)
        .fontSize(13)
        .fontColor(this.usable ? this.palette().TEXT : this.palette().MUTED_TEXT)
        .margin({ left: 10 })
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(44)
    .padding({ left: 12, right: 12, top: 9, bottom: 9 })
    .borderRadius(12)
    .backgroundColor(Color.Transparent)
    .opacity(this.usable ? 1.0 : 0.4)
    .margin({ bottom: 4 })
    .hoverEffect(HoverEffect.Highlight)
    .onClick((): void => {
      if (this.usable) {
        this.on_action();
      } else {
        this.on_blocked();
      }
    })
  }
}

/** 预览快捷条（EnvironmentPanel / PreviewQuickActions）上的一颗按钮（紧凑、无整行宽）。 */
@Component
struct QuickBarButton {
  @StorageLink(THEME_SCHEME_KEY) scheme: string = 'dark';
  @Prop btnLabel: string = '';
  @Prop iconName: string = '';
  @Prop iconSize: number = 16;
  @Prop usable: boolean = false;
  on_action: () => void = (): void => {};
  on_blocked: () => void = (): void => {};

  private palette(): ThemeColors {
    const p: ThemeColors | undefined = this.scheme === 'dark' ? DARK : LIGHT;
    return p ?? FALLBACK_COLORS;
  }

build() {
    Row() {
      FluentSymbol({
        iconName: this.iconName,
        iconSize: this.iconSize,
        iconColor: this.usable ? this.palette().PREVIEW_TEXT : this.palette().MUTED_TEXT,
      })
      if (this.btnLabel.length > 0) {
        Text(this.btnLabel)
          .fontSize(12)
          .fontColor(this.usable ? this.palette().PREVIEW_TEXT : this.palette().MUTED_TEXT)
          .margin({ left: 6 })
          .maxLines(1)
      }
    }
    .constraintSize({ minWidth: 36, minHeight: 36 })
    .height(36)
    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
    .borderRadius(12)
    .backgroundColor(this.palette().CONTROL_FILL)
    .border({ width: 1, color: this.palette().PREVIEW_BORDER })
    .opacity(this.usable ? 1.0 : 0.4)
    .margin({ left: 3, right: 3 })
    .hoverEffect(HoverEffect.Highlight)
    .onClick((): void => {
      if (this.usable) {
        this.on_action();
      } else {
        this.on_blocked();
      }
    })
  }
}

/** StatsPanel 里的一格（分辨率 / 帧率 / 延迟 / 音频）。 */
@Component
struct StatCell {
  @StorageLink(THEME_SCHEME_KEY) scheme: string = 'dark';
  @Prop showDetail: boolean = true;
  @Prop cellLabel: string = '';
  @Prop cellValue: string = '';
  @Prop cellDetail: string = '';

  private palette(): ThemeColors {
    const p: ThemeColors | undefined = this.scheme === 'dark' ? DARK : LIGHT;
    return p ?? FALLBACK_COLORS;
  }

build() {
    Column() {
      Text(this.cellLabel)
        .fontSize(12)
        .fontColor(this.palette().MUTED_TEXT)
        .maxLines(1)
      Text(this.cellValue)
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette().TEXT)
        .margin({ top: 4 })
        .maxLines(1)
      if (this.showDetail && this.cellDetail.length > 0) {
        Text(this.cellDetail)
          .fontSize(11)
          .fontColor(this.palette().MUTED_TEXT)
          .margin({ top: 2 })
          .maxLines(1)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 13, right: 13, top: 13, bottom: 13 })
  }
}

/**
 * 设备列表里的一行（原版 ListBox ItemTemplate）。
 *
 * 这里传的全是**拆开的字符串**而不是整个 DeviceInfo：@Prop 对普通对象做的是深拷贝，
 * 而 DeviceInfo 是接口类型，拆成原始值最省事也最不容易踩坑（字段都是只读展示）。
 */
@Component
struct DeviceRow {
  @StorageLink(THEME_SCHEME_KEY) scheme: string = 'dark';
  @Prop devName: string = '';
  @Prop devModel: string = '';
  @Prop devOs: string = '';
  @Prop devStatus: string = '';
  @Prop selected: boolean = false;
  on_pick: () => void = (): void => {};

  private palette(): ThemeColors {
    const p: ThemeColors | undefined = this.scheme === 'dark' ? DARK : LIGHT;
    return p ?? FALLBACK_COLORS;
  }

  build() {
    Row() {
      Column() {
        Circle({ width: 3, height: 3 })
          .fill(this.selected ? this.palette().ACCENT : this.palette().MUTED_TEXT)
          .margin({ top: 4 })
      }
      .width(32)
      .height(48)
      .borderRadius(16)   // 32×48 竖胶囊（半径 = 短边一半，手机轮廓暗示），正圆特例，保留
      .border({ width: 2, color: this.selected ? this.palette().ACCENT : this.palette().MUTED_TEXT })
      .alignItems(HorizontalAlign.Center)

      Column() {
        Text(this.devName)                                        // DisplayName
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette().TEXT)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.devModel)                                       // ModelDisplay
          .fontSize(11)
          .fontColor(this.palette().MUTED_TEXT)
          .margin({ top: 4 })
          .width('100%')
        Text(this.devOs)                                          // OsDisplay
          .fontSize(11)
          .fontColor(this.palette().MUTED_TEXT)
          .width('100%')
        Text(this.devStatus)                                      // StatusDisplay
          .fontSize(10)
          .fontColor(this.palette().SUCCESS)
          .margin({ top: 4 })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 10 })
    }
    .width('100%')
    .padding(8)
    .borderRadius(RADIUS_CARD)
    .backgroundColor(this.selected ? this.palette().SELECTION : Color.Transparent)
    .hoverEffect(HoverEffect.Highlight)
    .onClick((): void => {
      this.on_pick();
    })
  }
}

/**
 * 两个状态快照是否**逐字段相同**（用于轮询时的"无事发生就不重建"）。
 *
 * ★ 为什么需要它（1.0.47）：`poll_status()` 每 500ms 把 `this.airplay` /
 *   `this.capture` 换成 napi 返回的新对象。对 @State 来说**换了对象引用就等于变了**，
 *   哪怕每个字段都一模一样，ArkUI 也会把这一页整棵树重渲染一遍 ——
 *   主窗 362 处 `t()` + 全部布局测量，每秒两次，永不停止。空闲时（没在投屏）
 *   这些字段确实一个都不变，却照样在重建，这就是"整个软件发闷"的底噪。
 *
 * ★ 为什么用 JSON 比：这两个对象是 napi 现造的普通对象，字段列表会随版本加，
 *   手写逐字段比较漏一个就会让某个读数**永久冻结**（比多重建几次更糟，
 *   因为它静默）。序列化比一次整树重建便宜两个数量级。
 *
 * ★ 比较失败（抛异常）时返回 false ⇒ 走"照旧赋值"的保守分支，宁可多重建也不冻屏。
 */
function status_snapshot_equal(a: Object | null, b: Object | null): boolean {
  if (a === null || b === null) {
    return a === null && b === null;
  }
  try {
    return JSON.stringify(a) === JSON.stringify(b);
  } catch (error) {
    return false;
  }
}

@Entry
@Component
struct Index {
  @StorageLink(THEME_SCHEME_KEY) scheme: string = 'dark';
  private themePalette(): ThemeColors {
    const palette: ThemeColors | undefined = this.scheme === 'dark' ? DARK : LIGHT;
    return palette ?? FALLBACK_COLORS;
  }

  /**
   * SelectOption.value 的类型是 ResourceStr（string | Resource），
   * 这里把字面量字符串那一支取出来，Resource 那一支退化成空串。
   */
  private optionLabel(value: ResourceStr): string {
    return typeof value === 'string' ? value : '';
  }

  /**
   * 把应用当前主题同步给系统（ApplicationContext.setColorMode）。
   *
   * 为什么必须调：窗口三键（最小化/最大化/关闭）是**系统**画的，它的图标颜色由系统
   * 依据应用的 colorMode 推导。本项目此前只改了 AppStorage 里的应用内主题，没告诉系统，
   * 于是出现「应用内容已经是深色、系统三键还是按浅色画」——深色标题区上三键几乎看不见。
   * 调了 setColorMode 之后系统三键才会跟着深浅色一起换色。
   *
   * themeIndex: 0=跟随系统 → COLOR_MODE_NOT_SET；1=深色；2=浅色。
   */
  private sync_system_color_mode(): void {
    try {
      if (this.appContext === null) {
        return;
      }
      const appCtx: common.ApplicationContext = this.appContext.getApplicationContext();
      let mode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
      if (this.themeIndex === 1) {
        mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      } else if (this.themeIndex === 2) {
        mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      }
      appCtx.setColorMode(mode);
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror setColorMode failed:', failure.message);
    }
  }

  // ── Core（逻辑层：来自逐字移植的上游 Core，经 NAPI 暴露） ──
  @State devices: DeviceInfo[] = [];
  @State selectedUdid: string = '';
  @State selectedName: string = '';
  @State selectedModel: string = '';
  @State selectedOs: string = '';
  @State selectedConnection: string = '';
  @State capture: CaptureStatus | null = null;
  @State audioEnabled: boolean = true;
  @State volume: number = 100;
  @State hint: string = '';
  /**
   * 选中设备最近一次的完整记录。
   *
   * 用途与上游 ReconcileDevices 里的 activeCard 相同：正在投屏的手机在 QuickTime
   * 配置生效后会暂时离开 usbmux，设备列表刷新到空时不能把它的卡片与选中一起丢掉，
   * 否则画面还在投、左边却显示"未选择设备"。
   */
  private selectedSnapshot: DeviceInfo | null = null;
  /**
   * 待重启：有线投屏协议切换时，原版会对活动会话走 RestartUsbSessionAsync
   * （MainViewModel.cs:918-928）。单会话 ABI 必须先停稳再起，所以先记下目标模式，
   * 等轮询看到 Stopped(6) 再按新协议重新开始。
   */
  private pendingRestartMode: number = -1;
  /**
   * 最近一次"保存"成功的画面调节值，归一化到 ABI 刻度
   * （brightness∈[-1,1]、contrast/saturation/gamma∈[0,2]；初始即 Core 的结构体默认值）。
   *
   * 采集开始时必须重新推一次：`im_start_capture_with_options` 会把 Core 的采集偏好
   * **整份替换**（CoreApi.cpp:995 `capture_preferences = preferences`），而
   * preferences_from_options 造出来的结构体里 brightness/contrast/... 是默认值 ——
   * 旧的 im_start_capture 路径沿用的是已经带调节值的 capture_preferences，能保住它们。
   * 上游也是这个顺序：先建会话、再 SetDeviceImageAdjustments（MainViewModel.cs:4965）。
   */
  private appliedAdjustments: number[] = [0, 1, 1, 1];

  /**
   * 「敬请期待」浮层的当前文案（空 = 不显示）。
   *
   * 为什么需要它：未实现的功能按钮此前有两类糟糕表现 —— 灰态按钮在 onClick 里
   * 被 `if (enabled)` 静默吞掉（点了完全没反应），部分按钮则只往设置面板里写一行
   * 没人看得见的字。用户无从判断"暂时不可用"还是"根本没做"。这里统一给一个显式、
   * 短暂、不打断操作的反馈。
   */
  @State comingSoonText: string = '';
  private comingSoonTimer: number = -1;
  /** 设备清单指纹，用于避免每 2 秒一次的轮询反复写 @State（见 device_signature）。 */
  private inventorySignature: string = '';
  /** 500ms 心跳的计数，攒够 DEVICE_POLL_TICKS 次做一轮设备枚举（= 原版的 2 秒）。 */
  private devicePollTicks: number = 0;

  // ── 界面状态（对照原版各控件的可见性绑定） ──
  /** NavigationView.IsPaneOpen —— 原版默认 False（收起成 48px 图标条） */
  @State navExpanded: boolean = false;
  /**
   * 导航栏当前渲染宽度（vp）。navExpanded 是「是否展开」的逻辑真值，宽度动画
   * 由这个数值驱动：点击三横按钮时用 animateTo 把 48↔208 做平滑过渡，还原原版
   * Fluent NavigationView 内建的 pane 展开/收起动效（左滑展开、右滑收起）。
   * 为什么不能直接用 navExpanded 三目表达式做动画：布尔翻转是瞬时的，animateTo
   * 需要在一个数值上做插值，所以把宽度独立成一个连续量。
   */
  @State navRailWidth: number = NAV_RAIL_COMPACT;
  /** 三横线按钮是否被按下（按下时图标横向压缩到 0.66，复刻 WPF-UI 按压反馈）。 */
  @State navTogglePressed: boolean = false;
  /** 三横线按钮是否被悬停（自绘圆角高亮用，替代系统 hoverEffect 的灰色方框）。 */
  @State navToggleHover: boolean = false;
  /**
   * 当前正在显示名称气泡的导航项 key（'' = 不显示）。
   *
   * 原版每个 ui:NavigationViewItem 都设了 ToolTip，hover 时由 WPF 内建弹出；
   * 这里用一个 key 表示"哪一项的气泡开着"，配合 nav_item 上的 bindPopup 实现。
   */
  @State navTipKey: string = '';
  /** 当前 hover 高亮的导航项 key（'' = 无）。用于自绘圆角 hover 背景，替代系统方框。 */
  @State hoverNavKey: string = '';
  /** 气泡延迟显示的计时器 id（-1 = 无）。 */
  private navTipTimer: number = -1;
  /** 上一次气泡消失的时刻（Date.now），用于复刻 BetweenShowDelay；0 = 尚未显示过。 */
  private navTipLastHideMs: number = 0;
  /**
   * 导航高亮不单独存状态：原版 ApplyWorkspacePanelState() 里只把三个**切换型**
   * 导航项（MirroringPanelToggle / DevicePanelToggle / SettingsPanelToggle）的
   * IsActive 与面板可见性对齐，另外三个（设备绑定器 / 输出 / 驱动）是动作按钮，
   * IsActive 恒为 false。所以高亮由 is_nav_active() 从下面三个面板状态算出。
   */
  /** DevicePanel.Visibility */
  @State showDevicePanel: boolean = true;
  /** MirroringPanel.Visibility */
  @State showMirroringPanel: boolean = false;
  /** ControlPanel 的展开（原版由 Width 0→300 的动效实现） */
  @State showControlPanel: boolean = true;
  @State showDeviceHubPanel: boolean = false;
  @State deviceHubTab: number = 0;
  @State hideInterfaceDescriptions: boolean = false;
  @State isMaximized: boolean = false;
  private winStatusCb: ((status: window.WindowStatusType) => void) | null = null;
  private winSizeCb: ((size: window.Size) => void) | null = null;
  private maximizeSyncWin: window.Window | null = null;
  private preMaximizeRect: window.Rect | null = null;
  @State sourceCardFieldVis: boolean[] = [true, true, true, true, true, true];
  @State wirelessAutoStart: boolean = true;
  @State wirelessRaopPort: string = '5001';
  @State fileDropBehavior: number = 0;
  @State networkProxyMode: number = 0;
  @State networkProxyAddress: string = '';
  @State frameInterpolationEnabled: boolean = false;
  @State interpolationModeIdx: number = 0;
  @State bluetoothObsEnabled: boolean = false;
  @State usbAutoMirroring: boolean = false;
  @State usbAutoPreview: boolean = false;
  @State usbAutoVirtualCamera: boolean = false;
  @State independentLayoutMode: number = 0;
  @State previewFrameButtons: boolean = true;
  @State previewBackgroundInput: boolean = false;
  @State clipboardAutoSync: boolean = false;
  @State clipboardImageCopy: boolean = false;
  @State bluetoothPointerMode: number = 0;
  @State mousePortraitDir: number = 0;
  @State mouseLandscapeDir: number = 0;
  @State mouseReverseH: boolean = false;
  @State mouseReverseV: boolean = false;
  @State bluetoothWheelSensitivity: number = 100;
  @State wheelZoomEnabled: boolean = false;
  @State mainPreviewRoundedCorners: boolean = true;
  @State mainPreviewPhoneFrame: boolean = false;
  @State projectionFrameColorIdx: number = 0;
  @State projectionAudioRoute: number = 0;
  @State projectionLipSync: boolean = true;
  @State nativeKeyboardShown: boolean = false;
  @State appFilterIndex: number = 0;
  @State appIncludeHidden: boolean = false;
  @State appSearchText: string = '';
  @State logSearchText: string = '';
  @State logFollowEnabled: boolean = true;
  @State hubFileRoot: number = 0;
  @State hubFilePath: string = '/';
  @State layoutXText: string = '';
  @State layoutYText: string = '';
  @State layoutWText: string = '';
  @State layoutHText: string = '';
  /**
   * 开发者模式（调试入口）：在「关于」子窗口里连点版本号 7 次开启，再点一次关闭。
   * 开启后预览区右下角常驻「开发者详细信息」浮层（设备信息 / 投屏读数 / 有线链路
   * 诊断），等待设备、已连接、投屏中三种状态都可见；
   * 方便排查"识别不到 Apple 设备"的问题。2026-10-31 起持久化（用户原话：
   * "开启后就保持开启，重开应用需要再开一遍，太麻烦了"），由 AppPreferences
   * 在启动期读回。由 AppStorage 经 @StorageLink 跨窗口（关于子窗 ↔ 主窗）联动。
   */
   @StorageLink(DEVELOPER_MODE_KEY) devMode: boolean = false;

  /** 信任状态确认弹窗的回传（DeviceTrustWindow 写，这里 @Watch 消费）。 */
  @Watch('on_device_trust_answer')
  @StorageLink(DEVICE_TRUST_ANSWER_KEY) deviceTrustAnswer: string = '';
   /** 开发者详细信息浮层是否展开（默认展开：开这个模式就是为了看信息）。 */
   @State devDetailsExpanded: boolean = true;
  /**
   * 主窗口当前是否可见（EntryAbility 订阅 windowStageEvent 写入）。
   * ★ 不可见时**彻底停掉** 500ms 心跳 —— 见 APP_WINDOW_VISIBLE_KEY 的注释。
   */
  @Watch('on_window_visible_changed')
  @StorageLink(APP_WINDOW_VISIBLE_KEY) windowVisible: boolean = true;
  // ★ 2026-10-18 删除「光感效果」总开关与「光感强度」弱/中/强档位（用户原话：
  //   "删除光感效果的开关，这个本来就没有用"）。此前这里的 glowEnabled /
  //   glowStrength 两个 @StorageLink 随之删除——辉光本身并不受影响：
  //   GlowLayer 自己 @StorageLink 读 AppStorage（由 AppPreferences 初始化与落盘），
  //   强度档位保持用户上次选中的值继续生效，只是设置页不再提供这两个控制入口。
  //   背景：沉浸光感的强度在鸿蒙上是**系统设置**（设置 > 桌面和个性化 > 沉浸光感），
  //   App 侧没有任何调节接口（已核对官方文档），UI 上放开关/档位只会误导用户。
  /** 最小化到托盘开关（投屏中关窗→隐藏，未投屏→退出）。 */
  @StorageLink(MINIMIZE_TO_TRAY_KEY) minimizeToTray: boolean = true;
  /** HeaderPanel 的状态文本（原版 Binding DriverState） */
  @State driverState: string = '正在检查 Apple USB 环境…';   // Strings: StatusCheckingEnvironment
  /** 各卡片下方的操作结果行（原版 SettingsStatus） */
  @State settingsStatus: string = '';
  /** 原版 BluetoothControlActionText；未启用时为 BluetoothControlOff。
   *  ★ 三个状态一律带「（实验）」—— 见 reverse_label() 的说明。 */
  @State bluetoothControlText: string = reverse_label('未启用');
  /**
   * 当前 HID 布局的可读文本（'单特征' / '多特征'）。见 BluetoothHidPeripheral
   * 文件头的「HID 布局模式」—— 鸿蒙只能按 UUID 发通知，5 个共用 0x2A4D 的 Report
   * 特征会让投递落点不可控，所以默认走单特征。这里把它显示出来并给一个切换入口，
   * 是为了让"到底是布局问题还是别的问题"能靠一次切换直接判定。
   */
  @State hidLayoutText: string = '单特征';
  /** 布局切换进行中（要重建 GATT 服务，期间禁用按钮，避免连点）。 */
  @State hidLayoutSwitching: boolean = false;
  /** 蓝牙反控总开关（真实状态，不是 UI 假象） */
  @State bluetoothOn: boolean = false;

  /**
   * 本地系统指针当前是否被我们收起来了。
   *
   * 只记"我们改过没有"，**不记"应该是什么"** —— 应该是什么每轮从
   * ReverseControlInput 的真实接管态重算一次（见 apply_pointer_visibility）。
   * 这两件事分开放，是为了让任何一条漏掉的退出路径都能在 500ms 内自愈。
   */
  private pointerHidden: boolean = false;
  /** 指针可见性接口不可用时置位（能力不支持），之后不再反复重试与刷日志。 */
  private pointerHideUnsupported: boolean = false;

  /**
   * 反控接管期间**要不要**收起本地指针。
   *
   * ★ 默认 false = 保持可见。见 WindowServices 里 HIDE_POINTER_ON_TAKEOVER_KEY
   *   的说明：上游之所以敢藏，是因为它那边对端指针一定能动；这边蓝牙 HID 反控
   *   还是实验性的，藏掉本地指针等于把用户唯一的位置反馈也拿走。用户明确要求
   *   「反控时鼠标不要消失」，所以默认可见，想要原版行为的人自己在设置里打开。
   */
  @State hidePointerOnTakeover: boolean =
    AppStorage.get<boolean>(HIDE_POINTER_ON_TAKEOVER_KEY) ?? false;

  /**
   * 蓝牙外设正在启动中。
   *
   * 必须有这个标记：start(ctx) 是异步的（内部要先弹权限框），完成之前
   * isAdvertising() 一直是 false —— 只看 isAdvertising 的话，鼠标在画面上
   * 多划两下就会重复触发启动流程，弹出第二个权限框。
   */
  private bluetoothStarting: boolean = false;
  /**
   * 蓝牙反控的一行详细状态：广播中/已连接哪个客户端/已发多少报表/发送失败数。
   *
   * 与「解码器状态」行同理 —— 反控"点了没反应"时，只有把这些计数摆出来才能
   * 分清是没广播出去、没人连、还是连上了但报表发不出去。
   */
  @State bluetoothStatus: string = '';
  /**
   * ★ 短摘要：蓝牙反控卡片里最关键的三段（"主机 读N 写N 订阅S + 配对命中W"）
   *   单独抽出来做成一行显眼字，让"iPhone 端配置 vs 投递问题"一眼可分。
   *   旧版把它塞进长串里、用 fontSize 9 单行 Text 显示 ⇒ 截断后等于看不到。
   *   这一行的优先级高于下面的长串诊断。
   */
  @State reverseShortDiag: string = '';
  /**
   * 蓝牙鼠标灵敏度（百分比）—— 对应上游 AppliedBluetoothMouseSensitivity。
   *
   * 100% 的语义：鼠标在预览区横划过一个画面宽度 ⇒ iPhone 光标走一整屏。
   * 换算成 HID 相对位移的公式在 ReverseControlInput 里，这里只管取值。
   */
  @State bluetoothSensitivity: number = 100;
  /**
   * 独立预览窗口是否开着（上游 `_secondaryMirrors.IsOpen(device)`）。
   *
   * 它是一个**派生**状态：真实来源是 WindowServices.standalone_preview_open +
   * 窗口是否真的还存在，由每轮 poll_status 的 sync_standalone_state() 同步过来。
   * 这么做的原因：子窗口可能被系统或其它路径直接销毁，只靠"我们点过打开按钮"记
   * 一个布尔，会让主窗口的预览区永远停在「已在独立窗口打开」。
   */
  @State standaloneOpen: boolean = false;
  /**
   * 独立窗口报上来的**详细**异常说明（占位区显示）。
   *
   * 两条不同来源，刻意分两个键（后写的不会盖掉先写的）：
   *   · chromeNotice —— Ability 写的：系统标题栏/系统三键区有没关干净；
   *   · standaloneNotice —— 独立窗口页面写的：比例锁、圆角、最小化是否成功。
   * 独立窗口自己那条栏只有窗口宽度的 8% 高，写不下整句，只能放短徽标
   * （用户 2026-09-21 反馈：一句话就把栏占满、把画面压掉了）。
   */
  @StorageLink(STANDALONE_CHROME_NOTICE_KEY) standaloneChromeNotice: string = '';
  @StorageLink(STANDALONE_NOTICE_KEY) standaloneNotice: string = '';
  /**
   * 有线（USB）链路最近几步的原话，每轮 poll_status 刷新。
   *
   * 存在的原因：原生日志落在应用沙箱里，进程外读不到、用户也打不开，所以
   * "有线采集卡在哪一步"必须由原生层回传到这里显示。空串 = 没有任何记录，
   * 此时界面不显示这一行（不编造）。
   */
  @State usbDiagnostic: string = '';

  /**
   * 配对（"信任此电脑"）的用户可见状态，一句中文；空串 = 没有配对在进行。
   *
   * 与 usbDiagnostic 分开的原因：usbDiagnostic 是给排障的人看的原始事实、只在
   * 开发者模式下显示；而"请在 iPhone 上点「信任此电脑」"是**要用户动手**的
   * 指令，必须在普通界面就看得见 —— 弹窗弹出来的那一刻，界面上没有这句话，
   * 用户就不知道还要不要等；超时之后界面也没有交代，用户只会以为没反应。
   */
  @State pairingHint: string = '';

  /**
   * 最近一次子窗口打开失败的原因（取不到就空串）。
   *
   * 与 usbDiagnostic 同样存在的理由：子窗口是**独立窗口**，它失败的原因原本只有
   * hilog 里有，而 hilog 在应用进程外读不到。于是 SubWindowHost.open() 把失败原因
   * 写进 AppStorage（SUBWINDOW_ERROR_KEY），这里每轮轮询读出来显示在预览区。
   * 没有这条通道时，"点一下闪退/闪一下"就只能靠猜。
   */
  @State windowError: string = '';
  /** 已经显示过的那条，避免同一条反复刷（AppStorage 里的值在下次成功开窗前不清）。 */
  private shownWindowError: string = '';

  /**
   * 环境诊断：为什么看不到设备。Core 的 ohos_probe::probe() 原话，每 2 秒刷新一次
   * ——**但只在没有采集会话时**（见 refresh 里的说明）。
   *
   * 存在的理由与 usbDiagnostic 相同，只是颗粒度更大：usbDiagnostic 说的是"这一轮
   * 采集卡在哪一步"，而这一条回答的是"设备根本没出现，是权限没放行、还是驱动配置
   * 里没有 Apple VID"。两者都是进程外读不到的原生事实，不让它们出来，用户就只能猜。
   */
  @State environmentDiagnostic: string = '';
  /** 环境诊断自身的返回码。非 0 时 diagnostic 必为空串，界面改显示 lastError()。 */
  @State environmentStatus: number = 0;
  /**
   * 扩展外设驱动（DriverExtensionAbility）的落盘状态。
   *
   * `OH_Usb_GetDevices` 只返回"驱动配置信息里 vid 匹配"的设备，而那份配置来自
   * 本扩展在 module.json5 里声明的 vid/pid、且**要等它被 bind 之后才生效**。
   * 所以"驱动扩展有没有被系统拉起来"是排查识别不到设备时的第一手证据 ——
   * 它写文件（跨 VM 可读），这里读出来显示。
   *
   * （注：早期注释在这句前面还有"USB DDK 只在驱动扩展生命周期内可用"，那条
   * 文档措辞在本机实测不成立 —— 入口 Ability 里 OH_Usb_Init() 返回 0。别再据此
   * 把 DDK 调用点搬进扩展。）
   */
  @State usbDriverNote: string = '';
  /** 驱动扩展是否已经落盘（present=true）。用来决定上面那条要不要标成待处理。 */
  @State usbDriverReady: boolean = false;
  /**
   * **不经过 USB DDK** 的系统 USB 视图（@ohos.usbManager.getDevices）。
   *
   * 它是判别"谁挡住了设备"的关键旁证：系统看得到 Apple 设备而 DDK 枚举为空 ⇒ 卡在
   * 驱动注册或 ACL；系统也看不到 ⇒ 问题在线材/供电/iPhone 那一侧。
   */
  @State usbHostSummary: string = '';
  /** 系统视图里的 Apple 设备台数。0 且查询成功时，上面那条要标成待处理。 */
  @State usbHostAppleCount: number = 0;
  @State usbHostOk: boolean = false;
  /**
   * ACCESS_DDK_USB 的授予状态（问系统令牌账本，不是问推断）。
   *
   * 单独一条的理由：`OH_Usb_Init()` 只会失败在两个码上 —— 201（权限检查失败）与
   * 27400002（连不上 DDK 服务）。有了这一行，"到底是哪个"就不需要再猜：权限已授予
   * 却仍失败 ⇒ 问题不在权限（见 UsbPermission.ets 的说明）。
   */
  @State usbPermissionNote: string = '';
  @State usbPermissionGranted: boolean = false;
  @State usbPermissionOk: boolean = false;
  /**
   * 外部设备驱动扩展的绑定状态（@ohos.driver.deviceManager.bindDevice）。
   *
   * 单独一条的理由：驱动是**懒加载**的（launchOnBind），没有客户端 bind 就永远
   * 不启动；而 module.json5 里那套 vid/pid「驱动配置信息」要等它被 bind 之后才
   * 生效 —— 于是"枚举不到设备"里有一半原因要到这里来找，光看权限与 vid/pid 是
   * 看不出来的。
   */
  @State usbDriverBindNote: string = '';
  @State usbDriverBindOk: boolean = false;

  // ── usbManager 备用通道（fd → 原生配对）──
  /** 最近一次通道尝试的状态（成功带 fd、失败带原因）；诊断区可见。 */
  @State usbFdChannelNote: string = '';
  /** DDK 枚举到的 Apple 设备数；-1 = 环境诊断还没刷出来（未知）。 */
  @State ddkAppleCount: number = -1;
  /** open_usb_fd_channel 的在飞标志：Promise 未落定前不叠开新一轮。 */
  private usbFdAttemptBusy: boolean = false;
  /** 失败后的冷却截止时间（Date.now() 毫秒）；冷却期内心跳不再发起。 */
  private usbFdRetryAt: number = 0;
  /** 上一次插入检测看到的 Apple 设备名；用于识别「新插入」事件。 */
  private lastPluggedApple: string = '';
  private captureTransitioning: boolean = false;
  private airplayTransitioning: boolean = false;
  private stopQueuedAfterStart: boolean = false;
  private lastEnvAppleCount: number = -1;
  private lastEnvProbeMs: number = 0;
  private lastDriverBindEnsureMs: number = 0;
  /** 普通失败（连接失败、fd 无效等）的冷却时长。 */
  // 原为 25 秒，理由是怕诊断窗口被新记录冲掉；现在诊断已做重复折叠，
  // 且插线即时检测会主动清冷却，25 秒只会让「第一次尝试失败后」白等。
  // 缩到 4 秒：设备刚插入时偶尔还没就绪，几秒后重试即可。
  private static readonly USB_FD_RETRY_MS: number = 4000;
  // 配对**成功拿到 fd** 之后的再试间隔。
  //
  // 为什么成功分支也要冷却：native 侧只在"正在跑"时去重，一轮配对失败后
  // 很快结束（秒级），2 秒心跳就会立刻再发起一轮 —— 每轮都是一次新的
  // VERSION 握手 + 5 次 SYN 重试，等于不停骚扰设备（真机上观察到几小时内
  // 打到第 6 轮）。留出 8 秒间隔，用户也有时间解锁手机。
  private static readonly USB_FD_PAIR_COOLDOWN_MS: number = 8000;
  /** 授权被拒后的冷却时长：用户刚点过"不允许"，秒级重试等于骚扰。 */
  private static readonly USB_FD_RETRY_DENIED_MS: number = 60000;

  // ── 设置项（对照原版各 ComboBox / Slider 的绑定） ──
  @State appMode: number = 1;
  @State appModeTray: boolean = false;
  @State settingsCategory: string = 'projection';
  @State appVersionLabel: string = 'v1.8.6-pre3';
  @State
  @Watch('on_settings_tab_index_change')
  settingsTabIndexes: number[] = [0];
  @State settingsTabOptions: SegmentButtonOptions = SegmentButtonOptions.capsule({
    buttons: [
      { text: t_key('SettingsCategoryProjection') },
      { text: t_key('SettingsCategoryControl') },
      { text: t_key('SettingsCategoryApplication') },
    ] as SegmentButtonItemTuple,
    multiply: false,
    fontColor: '#FFB7B7BC',
    selectedFontColor: '#FFF5F5F7',
    selectedBackgroundColor: '#FF479EF5',
  });
  @State mirroringAutoControlMode: number = 0;
  @State controlInputModeIdx: number = 0;
  @State statusBarItems: string[] = ['Resolution', 'FrameRate', 'PreviewRate', 'Latency', 'Audio', 'Battery', 'Temperature'];
@State toolbarCustomized: boolean = false;
@State toolbarItems: string[] = [];
@State toolbarIconsOnly: boolean = false;
@State hidePreviewToolbar: boolean = false;
@State hidePreviewStatusBar: boolean = false;
  @State resolutionPreset: number = 0;
  @State frameRateIndex: number = 1;
  @State decoderPreference: number = 0;
  @State wirelessProfile: number = 1;
  @State wirelessName: string = 'Mirract AirPlay';
  /** AirPlay 接收端状态（每轮 poll_status 刷新）；null = 还没查过。 */
  @State airplay: AirPlayStatus | null = null;
  /** AirPlay 实测解码帧率（fps，EMA 平滑；0 = 无样本）。UI 显示用，见 poll_status。 */
  @State airplayFps: number = 0;
  // 上轮轮询的 decodedFrames / 时间戳（fps 差分用，不参与渲染故不加 @State）。
  private prevAirplayDecoded: number = -1;
  private prevAirplayPollMs: number = 0;
  // ★ 2026-10-11 视频诊断：收包率（基于 videoFrames 差分），用来一眼分清
  //   "iPhone 源端 30 fps"（已拿满） vs "源端 60 fps 但我们丢了一半"。
  //   airplayFps 量的是解码器真出帧，videoRxRate 量的是 iPhone 实际发来多少；
  //   两者相等 = 解码器跟得上、丢帧不在我们侧；差很多 = 我们侧丢帧（队列太浅）。
  @State videoRxRate: number = 0;
  private prevAirplayVideoFrames: number = -1;
  private prevAirplayVideoMs: number = 0;
  @State usbMode: number = 1;
  /**
   * 界面语言档位。
   *
   * ★★ 2026-10-23 从 @State 改 @StorageProp（用户报"切换语言不能完全切换"）：
   *   t() 的译文来自 i18n 模块里的缓存（为性能），切语言只更新缓存 + 写
   *   LANG_INDEX_KEY —— 而原来这个 @State 只在**构造时**读了一次 AppStorage，
   *   之后与该键毫无关系 ⇒ 全项目没有任何组件订阅语言键，切语言后只有
   *   "恰好被 500ms 心跳重渲染"的节点换了词，静态文本（导航标签、标题等）
   *   永远停在旧语言。这就是"部分切换"的结构性根子。
   *   @StorageProp 让本组件真正订阅该键；build() 根容器的 key 绑定它
   *   （见 build 里 root 的 .key），语言一变整树重建一次，所有 t() 重求值
   *   —— 一次性的整页重建（同系统切语言的常见实现），预览 XComponent 也会
   *   重建并重新走 attach 流程，画面闪一下属预期。
   */
  @StorageProp(LANG_INDEX_KEY) languageIndex: number = 0;
  @State langRevision: number = 0;
  /**
   * 主题偏好（0=跟随系统 1=深色 2=浅色）。
   *
   * ★ 1.0.65：从 @State 改成 @StorageLink。
   *   原实现的问题有两层：① 偏好从不落盘，重启回到「跟随系统」；
   *   ② aboutToAppear 里把本地默认值 **反写** 进 AppStorage，主窗一旦重建
   *   （语言切换整树重建、从托盘唤回）就把开发者工具里设过的主题覆盖回 0。
   *   改成 @StorageLink 后本页与 AppStorage 双向同步，启动时的磁盘值由
   *   EntryAbility 在 UI 装载前读入（load_theme_preference）。
   */
  @StorageLink(THEME_PREF_KEY) themeIndex: number = 0;

  private xcController: XComponentController = new XComponentController();
  private statsTimer: number = -1;
  /** mDNS pump 定时器：与 AirPlay 接收端生命周期绑定，独立于窗口可见性。 */
  private mdnsTimer: number = -1;
  private surfaceAttached: boolean = false;
  /**
   * 上一次成功挂载的 surfaceId。
   *
   * 为什么不能只用一个布尔：XComponent 的 surface 会被系统销毁重建（窗口最大化/
   * 还原、DPI 变化、后台切回等），此时 onLoad 会带着**新的** surfaceId 再触发一次。
   * 早期实现用 `surfaceAttached` 直接短路，于是新 surface 永远不会被挂载，而渲染器
   * 手里的 EGLSurface 指向一个已经失效的窗口 —— 表现就是「解码一直在出帧、画面全黑、
   * 没有任何报错」。改成按 id 比对，换了 surface 就重挂。
   */
  private attachedSurfaceId: string = '';
  /**
   * **主窗口** XComponent 当前有效的 surfaceId（与 attachedSurfaceId 分开记）。
   *
   * 为什么要分开：独立预览窗口开着的时候，渲染器挂的是**它**的 surface，
   * 主窗口的 surface 暂时没人挂。此时若系统重建了主窗口的 surface（最大化/DPI
   * 变化/切回前台），on_surface_ready 会带着新 id 进来 —— 那一刻**绝不能**去挂它，
   * 否则画面会被从独立窗口抢回主窗口。所以主窗口的 surfaceId 单独记，等独立窗口
   * 关掉之后再按它接回去。
   */
  private mainSurfaceId: string = '';
  /**
   * 连续多少轮 poll 没在窗口管理器里找到独立预览窗口。
   *
   * 用途：窗口被**别的路径**销毁时（不走我们注册的关窗钩子），标志位会一直挂着
   * true，主窗口的预览区就永远停在占位。这里连续两轮（≈1 秒）都找不到窗口才判定
   * "它没了"，把画面接回来 —— 留一轮余量是因为刚开窗时窗口对象还没进管理器，
   * 那一瞬间找不到是正常的，不能当成关闭。
   */
  private standaloneMissingTicks: number = 0;
  /**
   * 是否**见过**独立窗口对象。
   *
   * 为什么需要这个额外的布尔量：窗口管理器里"窗口还没创建完"和"窗口已经被销毁"在
   * `findWindow` 眼里是一模一样的（都找不到）。只数缺失轮次的话，"开窗慢一点"
   * 就会被自己判死、把画面抢回主窗口 —— 而窗口随后又冒出来了。
   * 所以只在**先见过一次**之后才开始数缺失轮次：那时"找不到"就真的只可能是被销毁了
   * （真正"从没开起来"的情况由 `WindowServices.standalone_preview_open` 那侧负责，
   *  `SubWindowHost.open` 的 catch 会把它清掉）。
   */
  private standaloneSeen: boolean = false;
  /**
   * 上一次 poll 时 BLE 客户端是否连着。
   *
   * 用途：识别「刚连上」这个跃迁 —— 上游在那一刻调
   * `BluetoothControlNoticeWindow.ShowConnected`（MainViewModel.cs:1746），
   * 把「等待连接」那个提示窗口切成「已连接」并开始倒计时自动关闭。
   */
  private lastBluetoothConnected: boolean = false;
  /** 本 UIAbility 的 Context，子窗口开窗时作为宿主传给 SubWindowHost.open。 */
  private appContext: common.Context | null = null;
  /**
   * 后台保活失败原因。App 一进后台进程被冻结的话，mDNS 响应器会立刻哑掉，
   * 而"已应答 N 次"是累计值、回到前台还挂着 —— 必须把保活失败说出来，
   * 否则这个故障会一直静默。
   */
  @State keepAliveError: string = '';
  /** 上一次采集状态，用于检测状态跃迁（投屏错误 / 流中意外停止）。 */
  private lastCaptureState: number = -1;
  /**
   * 用户主动点「停止」时为 true，避免在主动停止时也弹「投屏已停止」提示。
   * 仅在观察到位 Stopped 跃迁后复位（见 poll_status）。
   */
  private userInitiatedStop: boolean = false;

  // ───────────────────────── 生命周期 ─────────────────────────

  aboutToAppear(): void {
    this.register_window_chrome_sync();
    // themeIndex 已是 @StorageLink：它的真值来自 AppStorage（启动时由
    // EntryAbility 从磁盘读入，见 load_theme_preference），这里只按它算一次方案，
    // **不要**再回写 —— 回写会用本地默认值把已保存的偏好覆盖掉。
    recomputeThemeScheme();
    this.appContext = getContext(this);
    this.load_v186_prefs_sync();
    this.refresh_segment_tab_options();
    this.load_app_version_label();
    // mDNS 广播需要 UIAbilityContext（@ohos.net.mdns 的 addLocalService 要它）。
    // getContext(this) 在 UIAbility 里拿到的就是 UIAbilityContext。
    airPlayMdns.attach(this.appContext as common.UIAbilityContext);
    // 首屏就把应用主题同步给系统，系统三键颜色跟着一致。
    this.sync_system_color_mode();

    // 画面调节：把预览/保存/回滚三个委托接到原生预览渲染器。
    // 不接的话 ImageSettingsWindow 的 apply 会落到 null 分支返回假成功，
    // 正好踩中工程「不许假成功」的纪律。
    const applyImageAdjustments = (values: ImageAdjustmentValues): ImageAdjustmentResult => {
      // 滑杆是 0-100/0-200 刻度，原生 ABI 要的是 [-1,1]/[0,2] 归一化值。
      const normalized: number[] = [
        values.brightness / 100, values.contrast / 100,
        values.saturation / 100, values.gamma / 100,
      ];
      const code: number = setImageAdjustments(
        normalized[0], normalized[1], normalized[2], normalized[3]);
      if (code === 0) {
        // 记下来：下一次开始采集后要重新推给新会话，否则会被换成默认值。
        this.appliedAdjustments = normalized;
        return { success: true, message: '' };
      }
      return { success: false, message: lastError() };
    };
    WindowServices.register_image_adjustments(
      applyImageAdjustments, applyImageAdjustments, applyImageAdjustments);

    const result: number = initialize();
    if (result === 0) {
      // Strings: EnvironmentReadyApple
      this.driverState = 'Apple 设备通道已就绪，正在检查采集后端。';
      this.refresh();
    } else {
      this.driverState = `核心加载失败：${lastError()}`;   // Strings: CoreLoadFailedFormat
      this.show_startup_error(lastError());
    }
    // ★ 心跳改为"只在窗口可见时跑"（见 start_stats_timer 的注释）。
    this.start_stats_timer();
  }

  /**
   * 启动 500ms 心跳（状态轮询 + 每 2 秒一轮设备枚举）。
   *
   * ★ 只在窗口**可见**时启动。最小化之后这条心跳原本照跑（每秒两次 mDNS pump、
   *   接管态重算、蓝牙状态、指针可见性自愈……），纯属空转；更要命的是用户点开
   *   恢复的那一刻，这批 JS 工作正好和系统的窗口恢复动画抢 CPU，
   *   表现就是"打开动画明显比其他软件掉帧"。
   */
  private start_stats_timer(): void {
    if (this.statsTimer >= 0) {
      return;                                  // 已在跑，不重复建
    }
    if (!this.windowVisible) {
      return;                                  // 不可见 → 不跑
    }
    this.statsTimer = setInterval((): void => {
      this.poll_status();
      // ★ 插线即时响应 ★
      // 不等 2 秒那轮 refresh：getDevices() 是廉价只读调用，500ms 内就能
      // 发现新插入的 Apple 设备。设备「从无到有」时清掉上一轮的失败冷却
      // 并立刻开 fd 通道，让「信任此电脑」弹窗在插线瞬间就发出去。
      if (this.devicePollTicks % 2 === 0) {
        const plugged: string = detect_apple_device_now();
        if (plugged !== this.lastPluggedApple) {
          this.lastPluggedApple = plugged;
          if (plugged.length > 0 && !this.has_capture_session()) {
            this.usbFdRetryAt = 0;
            this.attempt_usb_fd_channel();
          }
        }
      }
      // 设备清单：原版 2 秒一次。插上数据线后界面必须在这个周期内认出设备 ——
      // 认不出就没有选中项，「开始投屏」会一直是灰的（原版靠同一个定时器刷新）。
      this.devicePollTicks += 1;
      if (this.devicePollTicks >= DEVICE_POLL_TICKS) {
        this.devicePollTicks = 0;
        // report_empty = false：自动轮询不写 hint，免得把用户刚看到的失败原因冲掉。
        this.refresh(false);
      }
    }, 500);
  }

  private stop_stats_timer(): void {
    if (this.statsTimer >= 0) {
      clearInterval(this.statsTimer);
      this.statsTimer = -1;
    }
  }

  /**
   * 启动 mDNS pump 定时器：与 AirPlay 接收端生命周期绑定，独立于窗口可见性。
   * ★ 先停旧实例保证幂等：AirPlay 启停路径可能重复调用。
   * ★ airplay_running() 为 false 时不启动：避免接收端没开时也在空转。
   */
  private start_mdns_pump_timer(): void {
    this.stop_mdns_pump_timer();
    if (!this.airplay_running()) {
      return;
    }
    this.mdnsTimer = setInterval((): void => {
      try {
        airPlayMdns.pump();
      } catch (error) {
        const failure = error as BusinessError;
        console.warn('iPhoneMirror mDNS pump failed:', failure.message);
      }
    }, 500);
  }

  private stop_mdns_pump_timer(): void {
    if (this.mdnsTimer >= 0) {
      clearInterval(this.mdnsTimer);
      this.mdnsTimer = -1;
    }
  }

  /**
   * windowVisible 变化回调（@Watch）：
   *   不可见 → 停心跳（最小化后不再空转，也不抢恢复动画的 CPU）；
   *   重新可见 → 重启心跳。
   */
  on_window_visible_changed(): void {
    if (this.windowVisible) {
      this.start_stats_timer();
    } else {
      this.stop_stats_timer();
    }
  }

  aboutToDisappear(): void {
    this.unregister_window_chrome_sync();
    // 退出前两件收尾，顺序不能颠倒：
    //   ① 先退出接管 —— 它会把按下的鼠标键/键盘帽全部放掉，否则 iPhone 侧
    //      会以为用户还按着不放（一直拖动）；
    //   ② 再把本地指针放回来 —— 藏指针是全局状态，留在这里不管的话，
    //      用户下次开应用会发现鼠标是看不见的。
    try {
      ReverseControlInput.shared().setHoverSource('main', false);
    } catch (error) {
      console.warn('iPhoneMirror takeover release failed:', (error as BusinessError).message);
    }
    this.restore_pointer_visibility();
    if (this.statsTimer >= 0) {
      clearInterval(this.statsTimer);
      this.statsTimer = -1;
    }
    // 「敬请期待」浮层的定时器：不收的话页面销毁后它仍会写 comingSoonText。
    if (this.comingSoonTimer >= 0) {
      clearTimeout(this.comingSoonTimer);
      this.comingSoonTimer = -1;
    }
    // 导航栏提示的定时器同理（navTipKey 也是 @State，销毁后写它就是踩已销毁组件）。
    if (this.navTipTimer >= 0) {
      clearTimeout(this.navTipTimer);
      this.navTipTimer = -1;
    }
    this.surfaceAttached = false;
    this.attachedSurfaceId = '';
    detachPreview();
    stopCapture();
    // 页面销毁时把 AirPlay 接收端也停掉，否则 RTSP/HTTP 端口一直被占着，
    // 下次进入应用再启动会失败。
    airplayStop();
    airPlayMdns.clear();
    this.stop_mdns_pump_timer();
    // ★ 后台长时任务（DATA_TRANSFER）也必须在这里释放：申请它的唯一理由是
    //   "切到后台时 AirPlay/mDNS 线程还要跑"，而这里采集与接收端都已经停了，
    //   留着它只会把常驻通知一直挂在状态栏、并占着系统的长时任务名额。
    //   以前只在 apply_wireless() 里手动停接收端时才会释放，
    //   "启动过接收端 → 直接退出应用"这条路径从来没释放过。
    this.stop_keep_alive();
    shutdown();
  }

  /**
   * 子窗口统一开窗入口：拿到宿主 Context 后回调 opener，避免每个按钮都写一遍空判断。
   * 对应原版各 MainWindow 命令里 `new XxxWindow(owner, ...)` 后 `Show()` 的那段。
   */
  private launch_subwindow(opener: (ctx: common.Context) => void): void {
    if (this.appContext !== null) {
      opener(this.appContext);
    }
  }

  // ───────────────────────── 核心交互 ─────────────────────────

  /**
   * 设备列表刷新 + 选中回落。
   *
   * 上游是 MainWindow 里 2 秒一次的 DispatcherTimer → RefreshAsync →
   * ReconcileDevices → StableDeviceSelection.ChooseUdid（MainWindow.xaml.cs:356、
   * MainViewModel.cs:2914、StableDeviceSelection.cs:29），回落顺序逐条照搬：
   *   本轮可见顺序 → 仍可见的旧选中 → 正在投屏的那台 → 第一个 → 都没有则清空。
   *
   * 「清空」这一步不能省：设备拔掉后原版 SelectedDevice 变成 null，
   * CaptureActionButton 的 Command 随之 CanExecute=false ⇒ 按钮变灰。此前这里
   * 只在 selectedUdid 为空时才选第一个、从不回退，于是拔线后按钮仍然是亮的。
   *
   * @param report_empty 清单为空时是否写 hint。启动 / 手动刷新传 true（用户按了按钮，
   *   要给明确答复）；2 秒一次的自动轮询传 false，否则状态行每 2 秒被"未发现设备"
   *   淹一次，会把用户刚看到的失败原因冲掉。
   */
  refresh(report_empty: boolean = true): void {
    if (report_empty) {
      // 用户主动刷新（或启动）：绑驱动的重试计数清零，让他能立刻把上一轮的失败结论
      // 推翻一次，而不是等到设备重插、deviceId 变了才重来。
      reset_usb_driver_bind_retry();
    }
    // 环境诊断先刷：它回答的是"设备为什么根本没出现"，而那正是下面这段清单回落
    // 走到"空"时用户会问的问题。只在没有采集会话时探：ohos_probe 会 OH_Usb_Init
    // 并对每台 Apple 设备读一次设备描述符，会话期间每 2 秒来一遍是没必要的打扰
    // （也违背 Core 里"环境轮询应当只读且无副作用"的约定）。
    this.refresh_usb_environment(!this.has_capture_session());

    const capturing: boolean = this.has_capture_session();
    let list: DeviceInfo[] = this.devices;
    if (!capturing) {
      // 有线会话活着时**不重新枚举 usbmux**。上游 RefreshAsync 明确关掉了这条
      // （MainViewModel.cs:2464「must not reopen usbmux and introduce a visible
      // preview hitch」）—— 重开 usbmux 会让预览可见地卡一下，而正在投屏的手机
      // 本来也已经离开普通 usbmux。
      list = refreshDevices();
      // 系统 USB 已明确看不到 Apple 设备时，native 注册表 / 驱动扩展可能还残留
      // 幽灵 USB 记录（真机拔线后 DDK 枚举有缓存延迟）。以系统枚举为准清掉
      // USB 项，避免「拔线后列表不消失」；查询本身失败时不介入，防止误清。
      if (this.usbHostOk && this.usbHostAppleCount === 0 && list.length > 0) {
        list = list.filter((d: DeviceInfo): boolean => d.connectionType !== 'USB');
      }
    }

    // StableDeviceSelection.ChooseUdid 的三段回落，顺序照搬。
    let retained: DeviceInfo | null = find_device(list, this.selectedUdid);
    let next: DeviceInfo[] = list;
    if (retained === null && capturing) {
      // 会话还活着但清单里没有它：把上一轮那张卡片留着（上游 ReconcileDevices 的
      // activeCard 分支），否则会在画面还在投的时候显示成"未选择设备"。
      const snapshot: DeviceInfo | null = this.selectedSnapshot;
      if (snapshot !== null) {
        retained = snapshot;
        next = list.concat([snapshot]);
      }
    }
    // 每 2 秒跑一遍：清单没变就不写 @State，省掉一次无意义的重渲染。
    const signature: string = device_signature(next);
    if (signature !== this.inventorySignature) {
      this.inventorySignature = signature;
      this.devices = next;
    }

    if (retained === null && list.length > 0) {
      retained = list[0];                    // 前两段都没命中 ⇒ 取第一个可见设备
    }
    if (retained === null) {
      // 清单彻底空下来：清空选中（原版 SetSelectedDevice(null)）⇒ 「开始投屏」随之变灰。
      this.clear_selection();
      // 鸿蒙没有 Windows 上的 Apple Mobile Device Service；「需要启动 Apple
      // 设备服务」是上游 WPF Strings 逐字搬来的，纯误导（真机现场：系统 USB
      // 与 DDK 全绿、设备却进不了列表）。这里如实区分「看得到但枚举不到」
      // 与「真的没插线」两种情况。
      this.driverState = this.usbHostAppleCount > 0
        ? '系统 USB 已发现 iPhone，但设备列表为空（详见开发者详细信息）。'
        : '未发现设备：请连接 iPhone 或 iPad 并解锁。';
      if (report_empty) {
        this.hint = `未发现设备：${lastError()}`;
      }
      return;
    }
    this.select_device(retained);
    this.driverState = 'USB 采集就绪';                     // Strings: DriverCaptureReady
  }

  /**
   * usbManager 备用通道：开 fd → 交给 native 发起配对。
   *
   * 为什么在 UI 里包一层而不直接在心跳里调 open_usb_fd_channel：
   *   · open_usb_fd_channel 会弹系统授权窗（仅首次），绝不能被 2 秒心跳反复
   *     触发 —— 这里用冷却时间节流（失败后 USB_FD_RETRY_MS 内不再试）；
   *   · pairViaUsbFd 原生侧有自己的去重（60 秒窗口内只跑一轮），但 ArkTS
   *     侧先把 fd 拿好，避免无效的 connectDevice 调用。
   *
   * 方法是异步的、绝不抛出：所有失败都记进 fdChannelNote（诊断区可见）。
   */
  private attempt_usb_fd_channel(): void {
    if (this.usbFdAttemptBusy) {
      return;
    }
    const now: number = Date.now();
    if (now < this.usbFdRetryAt) {
      return;
    }
    this.usbFdAttemptBusy = true;
    open_usb_fd_channel().then((channel: UsbFdChannel): void => {
      this.usbFdAttemptBusy = false;
      if (channel.ok) {
        // fd 交给 native：后台线程跑 usbmux/lockdownd 配对（去重在原生侧）。
        const accepted: boolean = pairViaUsbFd(channel.fd);
        this.usbFdChannelNote = accepted
          ? channel.summary
          : `fd 通道配对被拒（fd=${channel.fd} 无效）`;
        // 成功拿到 fd 也要冷却：别让心跳把配对打成连珠炮。
        this.usbFdRetryAt = now + Index.USB_FD_PAIR_COOLDOWN_MS;
        if (!accepted) {
          // fd 无效多半是设备刚拔掉：把缓存清掉，下轮重新走完整流程。
          reset_usb_fd_channel();
        }
        return;
      }
      // 失败：记录并冷却。授权被拒时冷却更久 —— 用户刚点过"不允许"，
      // 秒级重试等于骚扰。
      this.usbFdChannelNote = channel.summary;
      const denied: boolean = channel.stage === 'authorized';
      this.usbFdRetryAt = now + (denied
        ? Index.USB_FD_RETRY_DENIED_MS : Index.USB_FD_RETRY_MS);
    }).catch((error: BusinessError): void => {
      this.usbFdAttemptBusy = false;
      this.usbFdChannelNote =
        `usbManager 通道异常（${error.code}）：${error.message}`;
      this.usbFdRetryAt = now + Index.USB_FD_RETRY_MS;
    });
  }

  /**
   * 刷新 USB 环境诊断与驱动扩展状态。
   * probe=true 时向 Core 要一次环境探测结论；false 时只更新驱动扩展那条（读一个
   * 小文件，很便宜）。之所以让调用方决定，是因为探测本身会 OH_Usb_Init 并对每台
   * Apple 设备读一次设备描述符 —— 会话期间不该按 2 秒的节奏来一遍。
   */
  refresh_usb_environment(probe: boolean): void {
    const ctx: common.Context | null = this.appContext;
    if (ctx !== null) {
      const state: UsbDriverState = read_driver_state(ctx.filesDir);
      // 把当前的绑定阶段一并传进去：状态文件里的记录会跨进程存活，绑定失败时那条
      // 「已拉起」必然来自更早的一次运行，需要由这句话主动说明，否则两句会互相矛盾。
      const note: string = describe_driver_state(state, usb_driver_bind_state().phase);
      if (note !== this.usbDriverNote) {
        this.usbDriverNote = note;
      }
      if (state.present !== this.usbDriverReady) {
        this.usbDriverReady = state.present;
      }
    }

    // 系统侧视图：不经过 DDK，不受驱动框架与 ACL 影响，所以它永远要在（否则
    // "DDK 里没有设备"就分不清是系统也没认到，还是只对我们不可见）。
    const host: UsbHostScan = scan_usb_host();
    if (host.summary !== this.usbHostSummary) {
      this.usbHostSummary = host.summary;
    }
    if (host.appleCount !== this.usbHostAppleCount) {
      this.usbHostAppleCount = host.appleCount;
    }
    if (host.ok !== this.usbHostOk) {
      this.usbHostOk = host.ok;
    }

    // ★ usbManager 备用通道：插线即响应的第一梯队 ★
    //
    // ★ 2026-10-31 改序：fd 通道从"DDK 失败后的兑底"提为**先发** ★
    //   之前让它等 ddkAppleCount===0，代价是等驱动扩展冷启动（bindDevice
    //   需要已插入设备的 deviceId，没法预热）—— 信任弹窗慢 3~5 秒全耗在
    //   这里。现在 fd 的 bulk 已走 URB 路径（SELinux 白名单内），不依赖
    //   扩展，第一条心跳（≤2s）就能把 Pair 请求发出去。native 侧有
    //   fd_pairing_active() 互斥：fd 配对在跑时 DDK 自动配对会让路，
    //   不会两路同时抢设备。
    //   触发条件：系统 USB 看得到 Apple 设备、当前无采集会话、超过冷却期。
    //   内部去重由 UsbManagerHost 负责（channelBusy + fd 缓存）。
    if (this.usbHostOk && this.usbHostAppleCount > 0 &&
        !this.has_capture_session()) {
      this.attempt_usb_fd_channel();
    }

    // fd 配对发生在**没有采集会话**的时候 —— poll_status 不跑，上面两条只在
    // 会话期刷新的线路（usbDiagnostic / pairingHint）对它全是瞎的。这里补：
    // 无会话时每轮心跳顺手拉一次（两条都是读进程内字符串的廉价 NAPI 调用）。
    // 纪律与 poll_status 一致：原生诊断"有内容才覆盖"，配对状态无条件覆盖。
    if (!this.has_capture_session()) {
      const fdDiag: string = usbDiagnostics();
      if (fdDiag.length > 0 && fdDiag !== this.usbDiagnostic) {
        this.usbDiagnostic = fdDiag;
      }
      const fdPairing: string = pairingStatus();
      if (fdPairing !== this.pairingHint) {
        this.pairingHint = fdPairing;
      }
    }

    // 权限授予状态：同样与 DDK 无关（问的是令牌账本），所以无条件刷。
    // 它回答的是"OH_Usb_Init 失败到底是 201 还是 27400002"里的前一半。
    const grant: DdkPermissionGrant = check_ddk_usb_permission();
    if (grant.summary !== this.usbPermissionNote) {
      this.usbPermissionNote = grant.summary;
    }
    if (grant.granted !== this.usbPermissionGranted) {
      this.usbPermissionGranted = grant.granted;
    }
    if (grant.ok !== this.usbPermissionOk) {
      this.usbPermissionOk = grant.ok;
    }

    // 驱动绑定状态：纯读一次（真正的绑定请求只在空闲态发起，见下）。
    const bind: DriverBindState = usb_driver_bind_state();
    if (bind.summary !== this.usbDriverBindNote) {
      this.usbDriverBindNote = bind.summary;
    }
    if ((bind.phase === 'bound') !== this.usbDriverBindOk) {
      this.usbDriverBindOk = bind.phase === 'bound';
    }

    if (!probe) {
      return;
    }

    // 空闲、且系统 USB 服务确实看得到 Apple 设备时，才去请求绑定外部设备驱动。
    // 调用是幂等的，重复调不会重复绑定。
    //
    // 绑定的意义，按 2026-09-19 的实测重新表述（原先这里照抄文档措辞，写的是
    // "USB DDK 只在驱动扩展的生命周期内可用"，那句话把两件事混成了一件）：
    //   · "驱动扩展是懒加载的、没有客户端 bind 就不会起来" —— **成立**，且已被
    //     证实：onConnect 的时间戳正好落在第一次 bind 之后。
    //   · "DDK 只能在扩展里用" —— **不成立**：入口 Ability 里 OH_Usb_Init() 返回 0
    //     （USB_DDK_SUCCESS），从来没有出现过文档/注释里预告的 27400002。
    // 所以绑定真正的作用是让 module.json5 里声明的 VID/PID「驱动配置信息」生效，
    // 使 OH_Usb_GetDevices 不再把 iPhone 过滤掉。别再把 DDK 调用点往扩展里搬。
    if (this.usbHostOk && this.usbHostAppleCount > 0) {
      // try/catch 是**第三道防线**，不是为了替 binder 兜它的错误：
      // 2026-09-19 10:14:58 那次崩溃就是 bindDevice 同步抛 BusinessError，异常从这里
      // 一路冒到 aboutToAppear，框架判定 uncatchable ⇒ 进程被杀（寿命 1 秒）。这里
      // 保的是"任何 UI 心跳路径上的异常都不许杀死 App"，具体原因仍由 binder 记账。
      const nowBindMs: number = Date.now();
      if (nowBindMs - this.lastDriverBindEnsureMs >= 5000) {
        this.lastDriverBindEnsureMs = nowBindMs;
        try {
          ensure_usb_driver_bound();
        } catch (error) {
          const failure: BusinessError = error as BusinessError;
          // Strings: DriverBindCrashGuard
          this.usbDriverBindNote =
            `绑定外部设备驱动时抛出未捕获异常（${failure.code}）：${failure.message}`;
        }
      }
    }
    // DDK 枚举与描述符读取走同步 USB IPC：仅在 Apple 设备插拔数量变化或每 10s 兜底重读，
    // 避免每 2s 在 UI 线程阻塞读取 USB 描述符造成周期性卡顿。
    const nowEnvMs: number = Date.now();
    if (this.usbHostAppleCount === this.lastEnvAppleCount &&
      nowEnvMs - this.lastEnvProbeMs < 10000) {
      return;
    }
    this.lastEnvAppleCount = this.usbHostAppleCount;
    this.lastEnvProbeMs = nowEnvMs;
    const environment: EnvironmentDiagnostics = getEnvironment();
    if (environment.status !== 0) {
      // 取不到就说取不到。把空串当"没问题"显示，正是这类诊断最容易犯的假成功。
      const text: string = `环境诊断失败（${environment.status}）：${lastError()}`;
      if (text !== this.environmentDiagnostic) {
        this.environmentDiagnostic = text;
      }
      this.environmentStatus = environment.status;
      this.ddkAppleCount = -1;
      return;
    }
    if (environment.diagnostic !== this.environmentDiagnostic) {
      this.environmentDiagnostic = environment.diagnostic;
    }
    this.environmentStatus = 0;
    if (environment.appleDevices !== this.ddkAppleCount) {
      this.ddkAppleCount = environment.appleDevices;
    }
  }

  select_device(device: DeviceInfo): void {
    this.selectedUdid = device.udid;
    this.selectedName = device.name.length > 0 ? device.name : device.udid;
    this.selectedModel = device.productType;
    this.selectedOs = `iOS ${device.osVersion}`;
    // ConnectionState：0 Offline、1 Usb、2 Network（见 CoreApi.h）
    // Strings: ConnectionDisconnected / ConnectionConnected
    this.selectedConnection = device.state === 0 ? '未连接' : '已连接';
    this.selectedSnapshot = device;
  }

  /**
   * 对齐原版 SetSelectedDevice(null)：设备消失后选中一并清空。
   * 三个回落值取上游 SelectedName/SelectedModel/SelectedOs/SelectedConnection
   * 的空值分支（MainViewModel.cs:718-722）。
   */
  clear_selection(): void {
    this.selectedUdid = '';
    this.selectedName = '';            // → 界面显示 NoDeviceSelected「未选择设备」
    this.selectedModel = '—';
    this.selectedOs = '—';
    this.selectedConnection = 'USB';
    this.selectedSnapshot = null;
  }

  /** 信任状态确认弹窗：用户回答后立刻重新枚举，别让反馈只停在文案上。 */
  on_device_trust_answer(): void {
    const answer: string = this.deviceTrustAnswer;
    if (answer.length === 0) {
      return;
    }
    // 先清空再处理，避免 @Watch 递归；清空那次回调会在上面直接 return。
    AppStorage.setOrCreate<string>(DEVICE_TRUST_ANSWER_KEY, '');
    this.hint = answer === 'trusted'
      ? '已确认：出现信任提示并已点击「信任」，正在重新枚举设备'
      : '已确认：此前已信任此电脑，正在重新枚举设备';
    this.refresh();
  }

  poll_status(): void {
    // 开发者详细信息独立窗口的数据源：只在 devMode 开启时生成，避免每轮
    // 白白拼几十行文本。AppStorage 跨窗口联动，那边 @StorageLink 实时读。
    if (this.devMode) {
      AppStorage.setOrCreate<string>(DEV_DETAILS_TEXT_KEY, this.developer_details_text());
    }

    // 子窗口打开失败的原因（由 SubWindowHost.open 写进 AppStorage）。放在最前面：
    // 它与采集状态无关，不能被下面任何早退（state 缺失 / state < 0）吞掉。
    this.sync_window_error();

    // 蓝牙反控：同样放在所有早退之前 —— 它是独立于投屏链路的开关，
    // 不该因为"还没投屏"就停止上报（否则广播失败的原因永远看不见）。
    this.refresh_bluetooth_status();
    this.sync_reverse_control_source();
    // 本窗口此刻有没有可操控的画面（两个条件都要）：两条投屏链路都要算
    // （USB 采集 + 无线镜像），且画面已挪到独立窗口时这里只剩占位图。
    // 每轮报一次，是为了让"鼠标已停在画面上、画面随后才出现"也能自动接管。
    ReverseControlInput.shared().setPictureAvailable(
      'main', this.has_preview_picture() && !this.standaloneOpen);
    // 通道状态与画面状态随时可能被别处改掉（iPhone 断开、绑定器停了外设、
    // 画面被挪到独立窗口），每轮重算一次接管态，避免停在一个过期值上
    // （该释放不释放 / 该接管不接管）。
    ReverseControlInput.shared().refreshChannel();
    // 本地指针可见性自愈：必须排在 refresh_bluetooth_status 之后 —— 后者会把
    // 「通道被别处停掉」这类情况下的接管态复位，藏/显要按复位后的真实状态算。
    this.apply_pointer_visibility();
    // 键盘焦点自愈：与"藏指针"同一套纪律 —— 只在"进入接管时抢一次"是不够的，
    // 焦点被别的窗口夺走、或因标识写法失效而从未拿到时，键盘会永久哑掉且无提示。
    // 每轮重算：还在接管又没拿到焦点，就再要一次。（requestFocus 失败不抛异常，
    // 只返回 false，所以必须看返回值 —— 见 focus_preview_input。）
    if (ReverseControlInput.shared().isTakingOver()
      && !ReverseControlInput.shared().keyboardFocusOk()) {
      this.focus_preview_input();
    }
    // 独立预览窗口：同样放在早退之前。它要处理两种"窗口没了"的路径（我们关的、
    // 被别处销毁的），以及投屏设置窗口发来的开窗请求 —— 都不该受采集状态影响。
    this.sync_standalone_state();
    // 投屏设置窗口的「开始 / 停止投屏」：只写不读的话按钮点了没有任何反应
    // （按钮状态行会写成「命令总线未接通」，那是如实报告缺口，不是功能）。
    this.sync_projection_commands();


    // ★ 只在快照**真的变了**时才换 @State 的引用：换了引用 = 整树重渲染，
    //   而空闲时（没在投屏）这一整包字段一个都不会变，没必要每秒重建两次。
    const apFresh: AirPlayStatus | null = this.airplayTransitioning ? this.airplay : airplayGetStatus();
    if (!status_snapshot_equal(this.airplay, apFresh)) {
      this.airplay = apFresh;
    }

    // AirPlay 实测解码帧率：相邻两轮轮询的 decodedFrames 差分（500ms 轮询周期，
    // EMA 平滑抗抖动）。分辨率/延迟直接取状态里的实测值，只有帧率需要本地算。
    {
      const apNow: AirPlayStatus | null = apFresh;
      if (apNow !== null && apNow.running !== 0 && apNow.clients > 0) {
        const nowMs: number = Date.now();
        if (this.prevAirplayDecoded >= 0 && this.prevAirplayPollMs > 0) {
          const dtSec: number = (nowMs - this.prevAirplayPollMs) / 1000;
          if (dtSec >= 0.2) {
            const instant: number = (apNow.decodedFrames - this.prevAirplayDecoded) / dtSec;
            if (instant >= 0 && instant < 240) {
              const emaFps: number = this.airplayFps > 0
                ? (this.airplayFps * 0.7 + instant * 0.3)
                : instant;
              this.airplayFps = Math.round(emaFps * 10) / 10;
            }
            // ★ 收包率：videoFrames 差分 = iPhone 实际发来多少。与 airplayFps 对比：
            //   两者相等 ⇒ 已拿满；videoRxRate > airplayFps ⇒ 我们侧丢帧。
            const rxInstant: number = (apNow.videoFrames - this.prevAirplayVideoFrames) / dtSec;
            if (rxInstant >= 0 && rxInstant < 240) {
              const emaRx: number = this.videoRxRate > 0
                ? (this.videoRxRate * 0.7 + rxInstant * 0.3)
                : rxInstant;
              this.videoRxRate = Math.round(emaRx * 10) / 10;
              this.apply_mirroring_auto_control();
            }
          }
        }
        this.prevAirplayDecoded = apNow.decodedFrames;
        this.prevAirplayPollMs = nowMs;
        this.prevAirplayVideoFrames = apNow.videoFrames;
        this.prevAirplayVideoMs = nowMs;
      } else {
        this.airplayFps = 0;
        this.prevAirplayDecoded = -1;
        this.prevAirplayPollMs = 0;
        this.videoRxRate = 0;
        this.prevAirplayVideoFrames = -1;
        this.prevAirplayVideoMs = 0;
      }
    }
    // 同上：USB 采集状态空闲时也不变，别用"新对象"骗 ArkUI 重建整棵树。
    const capFresh: CaptureStatus | null = this.captureTransitioning ? this.capture : getCaptureStatus();
    if (!status_snapshot_equal(this.capture, capFresh)) {
      this.capture = capFresh;
    }
    const status: CaptureStatus | null = capFresh;
    // 状态查询本身失败（state < 0 是 JsGetCaptureStatus 如实给的 -1）不做跃迁判定。
    if (status === null || status.state < 0) {
      return;
    }
    const prevState: number = this.lastCaptureState;
    const state: number = status.state;
    // 系统托盘：每轮把采集状态同步给托盘通知（TrayManager 内部按状态去重）。
    TrayManager.shared().updateIconState(state);
    // 有线诊断：只在原生侧**真的有记录**时才覆盖。
    //
    // ★ 2026-10-23 修掉一个把失败现场抹掉的写法：这里原先是
    //     `state === 0 ? '' : usbDiagnostics()` —— 会话一回到 Idle 就清空。
    //   而「点了开始投屏、异步失败」恰恰会回到 Idle，于是屏幕上**一行诊断都没有**，
    //   排障无从下手（本轮现场就是这么丢的：iPhone 不弹信任框，失败后诊断区空白）。
    //   原意图（"不要把上一轮的记录当成本次结果"）是对的，但清空的时机选错了：
    //   该在**发起新一轮时**清，而不是在"当前没有会话"时清。见 start()。
    const diag: string = this.captureTransitioning ? this.usbDiagnostic : usbDiagnostics();
    if (diag.length > 0) {
      this.usbDiagnostic = diag;
    }
    // 配对状态：每轮无条件覆盖。
    //
    // 为什么不像 usbDiagnostic 那样"有内容才覆盖"：配对状态是**要用户动手**的
    // 指令，它必须随原生侧的进展实时变化（"正在请求…" → "请点信任" → "已信任"）。
    // 用"有内容才覆盖"的话，配对结束后那句结论会一直留在界面上，看起来像
    // 还在等；而新一轮配对开始时上一轮的结论也赖着不走。
    const pairing: string = this.captureTransitioning ? this.pairingHint : pairingStatus();
    if (pairing !== this.pairingHint) {
      this.pairingHint = pairing;
    }
    // 有线投屏协议切换：排队中的重启。必须在状态跃迁处理之前做掉，
    // 否则「刚停稳又被当成意外停止」的告警会先弹出来。
    if (this.pendingRestartMode >= 0) {
      if (state === 6) {
        // 停稳了：按新模式重新开始（原版 RestartUsbSessionAsync 的效果）。
        this.pendingRestartMode = -1;
        this.start();
      } else if (state === 7) {
        // 停不下来：不硬来，如实说明新模式没接上。
        this.pendingRestartMode = -1;
        this.settingsStatus = `未能按新模式重新连接：${status.message}`;
      }
    }
    if (state === 7 && prevState !== 7) {
      // CaptureState::Error：采集失败跃迁，弹错误提示（no-ping 超时再弹专属向导）。
      this.on_capture_error(status.message);
    } else if (state === 6 && prevState !== 6) {
      // CaptureState::Stopped：仅当「流中（Streaming/Stopping）意外结束」且非用户主动停止才提示。
      if (!this.userInitiatedStop && (prevState === 4 || prevState === 5)) {
        this.on_capture_stopped();
      }
      this.userInitiatedStop = false;
    }
    this.lastCaptureState = state;
  }

  /**
   * 把"子窗口打开失败"的原因从 AppStorage 提到界面上。
   *
   * 这条通道是必须的：子窗口失败时只会在 hilog 里留一行，而 hilog 读不到，
   * 用户看到的就是"点一下闪退/闪一下"。开窗成功时 SubWindowHost 会清掉这个键，
   * 所以这里只要读到非空且与上次显示的不同，就更新一行。
   */
  private sync_window_error(): void {
    let text: string = '';
    try {
      text = AppStorage.get<string>(SUBWINDOW_ERROR_KEY) ?? '';
    } catch (error) {
      text = '';
    }
    if (text !== this.shownWindowError) {
      this.shownWindowError = text;
      this.windowError = text;
    }
  }

  /** 采集失败：依诊断决定弹「错误提示」还是「连接超时」向导，二者都不假成功。 */
  private on_capture_error(diagnostic: string): void {
    if (this.appContext === null) {
      return;
    }
    const ctx: common.Context = this.appContext;
    if (is_no_ping_timeout(diagnostic)) {
      // 原版 CaptureRecoveryWindow.ShowRecovery()：no-ping 超时走专属向导。
      open_capture_recovery(ctx, true);
    } else {
      // 原版 CaptureStatusNoticeWindow.ShowError(title, body, diagnostic, reverseControl)。
      // 把有线链路的原生诊断接在概括性异常文案后面：这条链路上连续几步都可能是
      // 失败点（认领接口 / 0x52 / 重枚举 / 端点），只给结论等于让人去猜。
      const usb: string = this.usbDiagnostic.length > 0
        ? `\n\nUSB 链路：${this.usbDiagnostic}`
        : '';
      show_capture_error(ctx, '投屏错误', '', `${diagnostic}${usb}`, false);
    }
  }

  /** 流中意外停止：对应原版 CaptureStatusNoticeWindow.ShowStoppedThen()。 */
  private on_capture_stopped(): void {
    if (this.appContext === null) {
      return;
    }
    show_capture_stopped_then(this.appContext, '投屏已停止',
      '检测到投屏会话已结束，可重新选择设备开始投屏。', (): void => {
        // 意外停止后预览 surface 已失效，下一帧重建时再挂载。
        this.surfaceAttached = false;
        this.attachedSurfaceId = '';
      });
  }

  /** 启动失败：对应原版 StartupErrorWindow（原生组件加载失败等）。 */
  private show_startup_error(detail: string): void {
    if (this.appContext === null) {
      return;
    }
    open_startup_error(this.appContext, {
      summary: '',
      detail: detail,
      logPath: '',
      nativeLoadFailure: true,
    });
  }

  /**
   * 组装这次采集要用的全部设置。
   *
   * 必须一次带全：im_start_capture_with_options 会把 Core 里的采集偏好**整份替换**
   * （CoreApi.cpp:983 的 preferences_from_options），没带的字段会被重置成 0。
   * 上游也是整份传的（MainViewModel.CaptureSessionStartSettings:4931 →
   * CreateDeviceSession → im_session_create，NativeCore.cs:754）。
   */
  private capture_options(): StartCaptureOptions {
    const volume_percent: number = this.volume < 0 ? 0
      : (this.volume > 100 ? 100 : this.volume);
    const options: StartCaptureOptions = {
      requestedWidth: RESOLUTION_WIDTH[this.resolutionPreset],
      requestedHeight: RESOLUTION_HEIGHT[this.resolutionPreset],
      targetFps: FRAME_RATE_VALUES[this.frameRateIndex],
      playAudio: this.audioEnabled ? 1 : 0,
      audioVolume: volume_percent / 100.0,
      // 高级模式的自定义 HPD1 尺寸：界面还没有那个入口（原版要先连点版本号 5 次），
      // 按"未开高级模式"传 0/0。
      usbWidth: 0,
      usbHeight: 0,
      usbProjectionMode: this.usbMode,          // 卡片 3「有线投屏协议」
      decoderPreference: this.decoderPreference,
      // 色彩输出偏好：界面还没有这个选项，取 1 = SDR tone-map —— 既是 Core 里
      // CapturePreferences 的默认值（ForceSdrToneMap，ICaptureSession.h:92），
      // 也是上游写死的那个 1（NativeCore.cs 的 CreateDeviceSession(..., 1U)）。
      // 传 0（自动）会与默认行为不一致。
      colorOutputPreference: 1,
    };
    return options;
  }

  start(): void {
    if (this.captureTransitioning) {
      return;
    }
    if (!this.can_start()) {
      // 按钮此时是灰的（原版 Command CanExecute=false 连点都点不动）。真走到这里
      // 只能说明状态与按钮不同步，如实说出原因，不写"已请求开始投屏"。
      this.hint = this.selectedUdid.length === 0
        ? '请先选择设备'                                   // Strings: 无对应键，沿用原版语义
        : '当前已有投屏会话，请先停止投屏';
      return;
    }
    // 新一轮开始：先把上一轮的有线诊断清掉，免得把旧记录当成本次结果。
    // 清空时机放在这里（发起时）而不是 poll_status 里（见那里 2026-10-23 的注释）——
    // 放在"会话不在时清空"会把失败现场一起抹掉。
    this.usbDiagnostic = '';
    // 走 with_options 而不是 startCapture(udid)：有线投屏模式、解码器偏好、色彩偏好
    // 在 C ABI 里只有这一条入口（没有对应 setter），不带就等于没选。
    // USB 配对与 QuickTime 握手在 NAPI worker 线程异步执行，UI 线程立即返回不冻结。
    this.captureTransitioning = true;
    startCaptureWithOptionsAsync(this.selectedUdid, this.capture_options())
      .then((result: number): void => {
        this.captureTransitioning = false;
        if (result === 0) {
          this.hint = '已请求开始投屏';                        // Strings: StartRequested
          this.usbDiagnostic = usbDiagnostics();
          setImageAdjustments(this.appliedAdjustments[0], this.appliedAdjustments[1],
            this.appliedAdjustments[2], this.appliedAdjustments[3]);
        } else {
          this.hint = `开始投屏失败：${lastError()}`;          // Strings: StartFailedFormat
          this.usbDiagnostic = usbDiagnostics();
          this.launch_subwindow((ctx: common.Context): void => { show_capture_error(ctx, t_key('CaptureNoticeErrorBadge'), '', this.hint + ' ' + this.usbDiagnostic, false); });
        }
        const queuedStop: boolean = this.stopQueuedAfterStart;
        this.stopQueuedAfterStart = false;
        if (queuedStop) {
          this.stop();
        } else {
          this.poll_status();
        }
      })
      .catch((): void => {
        this.captureTransitioning = false;
        this.stopQueuedAfterStart = false;
        this.hint = `开始投屏失败：${lastError()}`;
      });
  }

  /** 停止采集。返回 ABI 的 Result 码（0 = Ok）—— 「切模式重启」那条路径要拿它判断。 */
  stop(): number {
    this.userInitiatedStop = true;
    if (this.captureTransitioning) {
      this.stopQueuedAfterStart = true;
      return 0;
    }
    // 停机线程 join 与 USB 配置恢复放到 NAPI worker 线程，期间 poll_status 不抢锁。
    this.captureTransitioning = true;
    stopCaptureAsync()
      .then((result: number): void => {
        this.captureTransitioning = false;
        if (result === 0) {
          this.hint = '投屏已停止，会话资源已释放';            // Strings: StopSessionReleased
        } else {
          this.hint = `停止投屏失败：${lastError()}`;          // Strings: StopFailedFormat
        }
        this.poll_status();
      })
      .catch((): void => {
        this.captureTransitioning = false;
        this.hint = `停止投屏失败：${lastError()}`;
      });
    return 0;
  }

  /** XComponent onLoad 时 surface 已就绪，surfaceId 由 controller 同步取回。 */
  on_surface_ready(): void {
    const surfaceId: string = this.xcController.getXComponentSurfaceId();
    if (surfaceId.length === 0) {
      this.hint = '未取到 surfaceId';
      return;
    }
    // 先无条件记录：这是主窗口**当前**有效的 surface，独立窗口关掉之后要靠它接回来。
    this.mainSurfaceId = surfaceId;
    // 独立窗口开着的时候画面归它 —— 此刻绝不许把主窗口的 surface 挂上去，
    // 那等于把画面从独立窗口抢回来（系统重建 surface 时会走到这里）。
    if (this.standaloneOpen) {
      return;
    }
    this.attach_main_preview();
  }

  /**
   * 把预览接回**主窗口**的 surface（幂等）。
   *
   * 什么时候会被调到：① 正常 onLoad 挂载；② 独立预览窗口关闭之后
   * （上游对应 OnIndependentPreviewClosed → QueueMainPreviewHostSync）。
   * 幂等是靠 attachedSurfaceId 比对做到的 —— 已经挂着同一个 surface 就什么都不做，
   * 否则渲染器会把 EGL 上下文销毁重建一遍（画面会闪一下）。
   */
  private attach_main_preview(): void {
    const surfaceId: string = this.mainSurfaceId;
    if (surfaceId.length === 0) {
      return;
    }
    // 同一个 surface 重复 onLoad 不必重挂；换了 surface（上面的重建场景）
    // 必须重挂，否则渲染器还握着一个已失效的 EGLSurface。
    if (surfaceId === this.attachedSurfaceId) {
      return;
    }
    const result: number = attachPreview(surfaceId);
    if (result === 0) {
      this.attachedSurfaceId = surfaceId;
      this.surfaceAttached = true;
    } else {
      // 挂载失败时清掉记录：下次 onLoad 还有机会重试，不会被 id 比对挡掉。
      this.attachedSurfaceId = '';
      this.hint = `挂载预览失败：${lastError()}`;
    }
  }

  /**
   * 标题区域的窗口拖动。
   * 上游是 WPF 的自绘标题栏（ExtendsContentIntoTitleBar="True" + WindowChrome），
   * 鸿蒙对应 window.startMoving()；由 EntryAbility 关掉系统窗口装饰后生效。
   */
  async start_window_drag(): Promise<void> {
    try {
      const ctx: common.Context = this.getUIContext().getHostContext() as common.Context;
      const win: window.Window = await window.getLastWindow(ctx);
      await win.startMoving();
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror start_window_drag failed:', failure.message);
    }
  }

  /**
   * 自绘标题栏的「最小化」：标准最小化到任务栏（不是隐藏到托盘）。
   */
  minimize_window(): void {
    try {
      this.get_main_window().then((win: window.Window): void => {
        win.minimize().catch((error: BusinessError): void => {
          console.warn('iPhoneMirror minimize failed:', error.message);
        });
      }).catch((error: BusinessError): void => {
        console.warn('iPhoneMirror getLastWindow failed:', error.message);
      });
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror minimize_window failed:', failure.message);
    }
  }

  /**
   * 自绘标题栏的「关闭」：按「最小化到托盘」偏好 + 投屏状态决定行为。
   *   投屏中 + 偏好开启 → 隐藏窗口到托盘（投屏继续）；
   *   未投屏（或偏好关闭）→ 走退出（投屏中先弹确认，见 exit_app）。
   */
  on_custom_close(): void {
    const minimizeToTray: boolean = AppStorage.get<boolean>(MINIMIZE_TO_TRAY_KEY) ?? true;
    if (this.has_capture_session() && minimizeToTray) {
      TrayManager.shared().hideMainWindow();
      return;
    }
    this.exit_app();
  }

  /**
   * 退出应用：投屏中先弹确认对话框，用户确认后才真正退出；未投屏直接退出。
   */
  exit_app(): void {
    if (this.has_capture_session()) {
      const ctx: common.Context | null = this.appContext;
      if (ctx === null) {
        return;
      }
      confirm_prompt(ctx, t('确认退出'), t('投屏正在进行，确认退出？'),
        (confirmed: boolean): void => {
          if (confirmed) {
            this.terminate_ability();
          }
        });
      return;
    }
    this.terminate_ability();
  }

  /** 结束本 UIAbility（应用退出）。 */
  private terminate_ability(): void {
    try {
      const ctx: common.Context | undefined = this.getUIContext().getHostContext();
      if (ctx === undefined || ctx === null) {
        return;
      }
      const abilityCtx: common.UIAbilityContext = ctx as common.UIAbilityContext;
      abilityCtx.terminateSelf().catch((error: BusinessError): void => {
        console.warn('iPhoneMirror terminateSelf failed:', error.message);
      });
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror terminate_ability failed:', failure.message);
    }
  }

  // ───────────────────────── 派生显示值 ─────────────────────────

  /** CaptureState::Streaming == 4；@State 空值收窄不跨方法调用成立，先取局部变量。 */
  is_streaming(): boolean {
    const status: CaptureStatus | null = this.capture;
    return status !== null && status.state === 4;
  }

  /**
   * 原版 HasCaptureSession（MainViewModel.cs:673 = 会话句柄 != 0）。
   *
   * 本移植用的是单会话 ABI（im_start_capture / im_stop_capture），没有句柄可查，
   * 于是按状态映射：ActivatingUsb(1)/WaitingForDevice(2)/Handshaking(3)/
   * Streaming(4)/Stopping(5) 都算"已有会话"，Idle(0)/Stopped(6)/Error(7) 不算。
   * 这条决定了按钮显示「开始投屏」还是「停止投屏」—— 原版一旦建了会话就显示停止，
   * 不再等画面出来。
   */
  has_capture_session(): boolean {
    const status: CaptureStatus | null = this.capture;
    if (status === null) {
      return false;
    }
    const state: number = status.state;
    return state >= 1 && state <= 5;
  }

  /** 原版 CanStopCurrentCapture：HasSession && !IsStopping ⇒ Stopping(5) 时按钮变灰。 */
  can_stop(): boolean {
    const status: CaptureStatus | null = this.capture;
    if (status === null) {
      return false;
    }
    const state: number = status.state;
    return state >= 1 && state <= 4;
  }

  /**
   * 原版 StartCommand.CanExecute（MainViewModel.cs:1164）：
   *   SelectedDevice is not null && !HasCaptureSession && !IsCapturing &&
   *   !IsMediaCasting && CanQueueSessionLifecycleOperation(SelectedDevice)
   * 后三项（IsCapturing / IsMediaCasting / 会话生命周期串行闸）给的都是"已有会话或
   * 正在忙"的情形，在本移植里已被 has_capture_session()（1..5）覆盖 —— 不另造状态。
   * 于是剩下的一条就是：有选中的设备、且当前没有会话。
   */
  can_start(): boolean {
    return this.selectedUdid.length > 0 && !this.has_capture_session();
  }

  /** 原版 WaitingForDeviceState 的可见条件：SelectedDevice == null */
  has_device(): boolean {
    return this.selectedUdid.length > 0;
  }

  device_count_text(): string {
    return `${this.devices.length} 个来源`;                // Strings: DeviceCountFormat
  }

  capture_status_text(): string {
    const status: CaptureStatus | null = this.capture;
    if (status === null || status.state < 0 || status.state >= STATE_NAMES.length) {
      return STATE_NAMES[0];
    }
    return STATE_NAMES[status.state];
  }

  /**
   * 分辨率：USB 走 CaptureStatus；AirPlay 只认解码器 OnStreamChanged 上报的
   * **实际流尺寸**（first-hand），拿不到就显示「—」。
   *
   * ★ 2026-10-04：原来这里有一层回落 `d.lastStreamWidth : p.lastFrameWidth`
   *   （渲染帧尺寸），已去掉。理由：渲染帧尺寸在 decoded_width_ 为 0 时取的是
   *   `format_.width` —— 那是 **Configure 的配置尺寸**（ProcessMirrorPacket 里
   *   甚至硬编码传的是 1920×1080 提示值），不是码流真实尺寸。回落显示出来的
   *   数字看着有值、实则可能是配置值或窗口/显示器尺寸（曾出现过把 21:9
   *   显示器尺寸 3440×1440 读成"视频分辨率"的情况），会把排查带偏。
   *   宁可显示「—」，也不要给一个不标注来源的数字。
   */
  resolution_value(): string {
    const status: CaptureStatus | null = this.capture;
    if (status !== null && status.width > 0) {
      return `${status.width}×${status.height}`;
    }
    const ap: AirPlayStatus | null = this.airplay;
    if (ap !== null && ap.running !== 0 && ap.clients > 0) {
      const d: DecoderDiag = ap.decoderDiag;
      if (d.lastStreamWidth > 0 && d.lastStreamHeight > 0) {
        return `${d.lastStreamWidth}×${d.lastStreamHeight}`;
      }
      // 解码器还没上报流尺寸。这是**有信息量的状态**而不是"没数据"：
      // 说明要么码流还没开始解码，要么解码器没走 OnStreamChanged。
      return d.pushedInputs > 0 ? '解码中' : '—';
    }
    return '—';
  }

  fps_value(): string {
    const status: CaptureStatus | null = this.capture;
    if (status !== null && status.state === 4) {
      return `${status.fps.toFixed(1)} fps`;
    }
    // AirPlay：轮询差分实测的解码帧率（见 poll_status 的 airplayFps）。
    if (this.airplayFps > 0) {
      return `${this.airplayFps.toFixed(1)} fps`;
    }
    return '—';
  }

  latency_value(): string {
    const status: CaptureStatus | null = this.capture;
    if (status !== null && status.state === 4) {
      return `${status.latencyMs.toFixed(1)} ms`;
    }
    // AirPlay：C++ 侧实测「收包入队 → 解码出帧」的 EMA 延迟（不含 iPhone
    // 编码与网络前段 —— 那段只有发送端知道，如实按这个口径展示）。
    const ap: AirPlayStatus | null = this.airplay;
    if (ap !== null && ap.videoLatencyMs > 0) {
      return `${ap.videoLatencyMs} ms`;
    }
    return '—';
  }

  /** "48000Hz/2ch/16bit" → "48 kHz · 2 ch"（解析失败返回空串）。 */
  parse_audio_short(format: string): string {
    const match: RegExpMatchArray | null = format.match(/(\d+)Hz\/(\d+)ch/);
    if (match === null) {
      return '';
    }
    const khz: number = Number(match[1]) / 1000;
    const ch: number = Number(match[2]);
    return `${khz.toFixed(khz % 1 === 0 ? 0 : 1)} kHz · ${ch} ch`;
  }

  /**
   * 音频：真值优先 —— 渲染器在播且拿到格式串时显示实测格式；
   * 没在播就如实「—」（此前的"开关开着就恒显 48 kHz·2 ch"是假数据）。
   */
  audio_value(): string {
    const ap: AirPlayStatus | null = this.airplay;
    if (ap !== null && ap.running !== 0 && ap.audioRendererActive === 1
      && ap.audioFormat.length > 0) {
      const short: string = this.parse_audio_short(ap.audioFormat);
      if (short.length > 0) {
        return short;
      }
      return ap.audioFormat;
    }
    return '—';
  }

  target_resolution_text(): string {
    return `渲染上限 ${RESOLUTION_SHORT[this.resolutionPreset]}`;  // Strings: RenderLimitFormat
  }

  target_fps_text(): string {
    return `本地上限 ${FRAME_RATE_LABELS[this.frameRateIndex]} fps`; // Strings: TargetFpsFormat
  }

  /**
   * 收包是否还在走 —— 「已收 N 帧」是**累计值**，停住不动时彻底分不清
   * "iPhone 不发了"与"我们的收包路径死了"。这一格直接回答"距最后一个视频包多久"。
   *
   * 为什么必须单独有它（1.0.52 的教训）：那次 `已收 204 帧`后再无进展、
   * 解码器 0 输出，我第一反应是"参数集/喂帧问题"，翻了三轮才发现根因是
   * **上游 NAL 改写循环死循环**，收包线程整个卡住 —— 而这只要看一眼
   * "多久没收到包了"就能立刻定案。
   *
   *   -1       = 本会话还没收到过视频包（连了但 iPhone 没推，或推了但没到这层）
   *   >3000ms  = 收包停滞：iPhone 停发（锁屏/切走）或我们的收包线程卡死
   */
  airplay_rx_stale_text(ap: AirPlayStatus): string {
    if (ap.videoRxStaleMs < 0) {
      return ' · 尚未收到视频包';
    }
    if (ap.videoRxStaleMs > 3000) {
      return ` · ★收包已停滞 ${(ap.videoRxStaleMs / 1000).toFixed(1)}s（iPhone 停发或收包线程卡死）`;
    }
    return ` · ${ap.videoRxStaleMs}ms 前收包`;
  }

  decode_status_text(): string {
    // 完全照搬上游 MainViewModel.GetCaptureStatusText(status, wireless) 的状态键映射。
    const ap: AirPlayStatus | null = this.airplay;
    const status: CaptureStatus | null = this.capture;
    if (ap !== null && ap.running !== 0 && ap.clients > 0) {
      if (ap.videoDecodeErrors > 0) {
        return t_key('CaptureError');
      }
      // upstream: status.IsVideoFramePending -> CaptureWaitingFirstFrame
      if (ap.decodedFrames === 0) {
        return t_key('CaptureWaitingFirstFrame');
      }
      // upstream: "AirPlay video paused" / "AirPlay video stalled"
      if (ap.videoRxStaleMs > 5000) {
        return t_key('WirelessVideoStalled');
      }
      // upstream: Streaming + wireless -> WirelessStreaming
      return t_key('WirelessStreaming');
    }
    if (status === null) {
      return t_key('CaptureIdle');
    }
    switch (status.state) {
      case 1: return t_key('CaptureActivating');      // ActivatingUsb
      case 2: return t_key('CaptureWaitingDevice');   // WaitingForDevice
      case 3: return t_key('CaptureHandshaking');     // Handshaking
      case 4: return t_key('CaptureStreaming');       // Streaming
      case 5: return t_key('CaptureStopping');        // Stopping
      case 6: return t_key('CaptureStopped');         // Stopped
      case 7: return t_key('CaptureError');           // Error
      case 0:
      default: return t_key('CaptureIdle');           // Idle
    }
  }

  // 本地详细解码/渲染诊断账本：仅供开发者详情与开发者模式诊断查看，不进原版状态栏。
  decode_debug_detail_text(): string {
    // AirPlay 路径：用视频帧/解码帧/错误数三个指标判断，USB 路径才看 capture.state。
    const ap: AirPlayStatus | null = this.airplay;
    if (ap !== null && ap.running !== 0 && ap.clients > 0) {
      if (ap.videoDecodeErrors > 0) {
        // Strings: DecoderStatusAirPlayErrorFormat "AirPlay 解码器已失败：OnError×{0}（{1}）"
        return `AirPlay 解码器已失败：OnError×${ap.videoDecodeErrors}（${ap.videoDecoderLastError}）`;
      }
      if (ap.videoFrames > 0 && ap.decodedFrames === 0) {
        const d: DecoderDiag = ap.decoderDiag;
        // 三种情况分别给一行诊断：根因不同。
        let why = '';
        if (d.pushedInputs === 0) {
          why = `配置后未收到 input_buffer（pushed=0）`;
        } else if (d.outputCallbacks === 0) {
          // 推了帧但零输出回调：策略链会自动换档（硬件+编码尺寸 → 硬件+显示尺寸
          // → 软件解码器）。上一轮四档全试完仍 callback=0，说明根因不在"宽高口径"
          // 而在四档共用的**喂帧方式**，所以这里把喂帧方式的每个可疑点单独亮出来：
          // push 是否真成功、有没有关键帧、参数集有没有 in-band、缓冲够不够大。
          const cfgSrc: string = d.spsParseFailures > 0 ? '回退提示值!' : 'SPS真值';
          const spsText: string = d.lastSpsEncWidth > 0
            ? `SPS=${d.lastSpsEncWidth}x${d.lastSpsEncHeight}→显${d.lastSpsDispWidth}x${d.lastSpsDispHeight}`
            : 'SPS未解析成功';
          const head: string = '首帧头=' +
            d.firstInputB03.toString(16).padStart(8, '0') + ' ' +
            d.firstInputB47.toString(16).padStart(8, '0');
          // 参数集本体，与首帧头分开看：首帧头是"参数集 + 首帧"拼完的样子，
          // 集头才是 Configure 真正用的那一段（判断 SPS 在不在就看它）。
          const cfgHead: string = '集头=' +
            d.configHeadB03.toString(16).padStart(8, '0') + ' ' +
            d.configHeadB47.toString(16).padStart(8, '0') +
            (d.configures > 1 ? `(换了${d.configures}次)` : '');
          const feed: string =
            `真推${d.pushedInputs}(IDR${d.idrFrames}/标记${d.syncFlagged}/参数集${d.inbandParamSets})` +
            (d.pushFailures > 0 ? `、推送失败${d.pushFailures}(err${d.lastPushError})` : '') +
            (d.setattrFailures > 0 ? `、属性失败${d.setattrFailures}` : '') +
            `、末帧${d.lastInputSize}B/容量${d.inputCapacity}B`;
          why = `已推 ${d.pushedInputs} 帧、callback=0、cfg=${d.lastConfigWidth}x${d.lastConfigHeight}(${cfgSrc})、${spsText}、${feed}、${head}、${cfgHead}、` +
            `解码器=${d.decoderName || '未创建'}·档${d.strategy}/4·切换${d.strategySwitches}` +
            (d.inputTooLarge > 0 ? `、过大丢弃=${d.inputTooLarge}` : '');
        } else if (d.outputWithPixels === 0) {
          const need = Math.ceil(d.lastOutputWidth * d.lastOutputHeight * 3 / 2);
          why = `callback=${d.outputCallbacks}、pushed=${d.pushedInputs}、` +
            `${d.outputNoPixels - d.outputTooSmall} 个空像素 / ${d.outputTooSmall} 个 size 不够 ` +
            `(w=${d.lastOutputWidth} h=${d.lastOutputHeight} size=${d.lastAttrSize} need≥${need})` +
            (d.inputTooLarge > 0 ? `、过大丢弃=${d.inputTooLarge}` : '');
        }
        return `AirPlay 解码器未产出像素：${why}`;
      }
      if (ap.decodedFrames > 0) {
        const d: DecoderDiag = ap.decoderDiag;
        // 解码已通 → 断点只可能在「解码帧 → 上屏」这一段。渲染器那条链上的
        // 失败原本全是静默的，这里把每个分支都亮出来，一眼分辨是
        // "surface 没挂上" 还是 "挂了但每帧被丢" 还是 "画了但 EGL 层没生效"。
        const p: PreviewRendererDiag = ap.previewDiag;
        const render: string = `渲染=${p.attached === 1 ? '已挂载' : '未挂载'}` +
          `·present${p.presentCalls}·draw${p.drawCalls}/成${p.drawOk}` +
          (p.dropNoDisplay > 0 ? `、无surface丢${p.dropNoDisplay}` : '') +
          (p.dropNotNv12 > 0 ? `、非NV12丢${p.dropNotNv12}` : '') +
          (p.dropEmpty > 0 ? `、空数据丢${p.dropEmpty}` : '') +
          (p.dropZeroDim > 0 ? `、零尺寸丢${p.dropZeroDim}` : '') +
          (p.dropTooSmall > 0 ? `、字节不足丢${p.dropTooSmall}` : '') +
          (p.makeCurrentFailures > 0
            ? `、上下文未就绪${p.makeCurrentFailures}` : '') +
          (p.swapFailures > 0
            ? `、swap失败${p.swapFailures}(egl0x${p.lastEglError.toString(16)})` : '') +
          (p.lastGlError !== 0 ? `、glErr${p.lastGlError}` : '') +
          `、surface=${p.surfaceWidth}x${p.surfaceHeight}` +
          `、末帧${p.lastFrameWidth}x${p.lastFrameHeight}·${p.lastFrameBytes}B·fmt${p.lastFrameFormat}` +
          `、attach${p.attachCalls}/败${p.attachFailures}` +
          (p.reattachAttempts > 0 ? `·自愈重挂${p.reattachAttempts}` : '') +
          // 挂载失败原因必须显示：它原本只写进预览区的状态遮罩，而 AirPlay 镜像时
          // 遮罩是让开的 —— 等于失败原因根本看不到。
          (p.attachFailures > 0 && p.lastError.length > 0
            ? `、挂载失败=${p.lastError.substring(0, 80)}` : '');
        // 解码器身份（hw/sw）与重同步账本必须摊在第一行：帧率低的第一分叉是
        // "软解扛不动这个分辨率"还是"硬解但收包/丢帧策略问题"。
        //
        // ★ 2026-10-04：分辨率这里必须**同时摊出三个口径**，且都标注清楚来源。
        //   只有 lastStreamWidth（OnStreamChanged 上报）才是码流真实尺寸；
        //   lastOutputWidth 是解码输出缓冲尺寸、lastConfigWidth 是 Configure
        //   用的配置尺寸（ProcessMirrorPacket 传的是 1920×1080 提示值）。
        //   以前状态栏那一格在 lastStreamWidth=0 时回落到渲染帧尺寸，于是出现过
        //   "3440×1440"这种显示器尺寸被当成视频分辨率读数、据此误判"软解扛不住"。
        const dims: string = `流尺寸=${d.lastStreamWidth}x${d.lastStreamHeight}` +
          `、解码输出=${d.lastOutputWidth}x${d.lastOutputHeight}` +
          `、配置=${d.lastConfigWidth}x${d.lastConfigHeight}` +
          (d.lastStreamWidth > 0 ? '' : '★流尺寸未上报(别用后两个当分辨率)');
        const decode: string = `解码器=${d.decoderName.length > 0 ? d.decoderName : '未创建'}` +
          `·档${d.strategy}/4换${d.strategySwitches}` +
          `、${dims}` +
          `、队列${ap.videoQueueDepth}` +
          (ap.videoResyncs > 0
            ? `、重同步${ap.videoResyncs}次/跳${ap.videoResyncFrames}帧` +
              (ap.videoResyncTimeouts > 0 ? `·超时${ap.videoResyncTimeouts}` : '')
            : '') +
          // ★ 解码器内部堆积（1.0.49）。videoQueueDepth 量的是"收包→解码线程"，
          //   量不到"解码线程→解码器"那一段——延迟与帧率的真根因在那儿。
          //   溢出>0 或解码耗时 > 一帧预算(16667µs) 都是"解码跟不上实时"的直证。
          (ap.videoPendingOverflow > 0
            ? `、★解码器内堆积${ap.videoPendingOverflow}次(峰值${ap.videoFillPeak})` : '') +
          (ap.videoDecoderIdrRequests > 0
            ? `、★内部溢出重同步${ap.videoDecoderIdrRequests}次` : '') +
          // ★ 1.0.55 起这个读数的口径变了：以前是"每帧阻塞等输出等了多久"
          //   （含等待上限，不是解码耗时）；改成非阻塞取帧后量的是"两次真出
          //   像素之间的间隔"= 解码器多久吐一帧。文案必须跟着改，否则拿到的
          //   又是一个"看着有值、含义不对"的读数。
          (ap.videoDecodeUs > 0
            ? `、出帧间隔${(ap.videoDecodeUs / 1000).toFixed(0)}ms` +
              (ap.videoDecodeUs > 16667 ? '(慢于一帧)' : '')
            : '') +
          // ★ 延迟归因账（1.0.56）。非阻塞取帧后出帧属于上一个包，延迟必须
          //   按帧自己的输入包算；对不上的帧直接不计入 EMA，在这里留个数 ——
          //   否则"延迟显示「—」"分不清是"还没量到"还是"永远量不到"。
          (ap.videoLatencyUnmatched > 0
            ? `、延迟未归因${ap.videoLatencyUnmatched}` +
              (ap.videoLatencyMs > 0 ? '' : '(★延迟读数不可信)')
            : '') +
          // ★ 绿屏诊断（1.0.57）。NV12 的 UV 全零 ⇒ 渲染出来是纯绿，这类废帧
          //   已丢弃不上屏（也不算"出过像素"），所以"屏幕没画面"要读它：>0 说明
          //   解码器吐的帧本身就是废的，不是渲染侧的问题。
          (d.chromaEmptyFrames > 0 ? `、★绿屏废帧${d.chromaEmptyFrames}` : '') +
          (d.lowLatencyDisabled > 0 ? `、已自动关低延迟${d.lowLatencyDisabled}次` : '') +
          // ★ 冻结读数（1.0.50）。冻结期间队列被清空 ⇒ 延迟读数反而很低，
          //   不显式说出来就会被读成"延迟已经好了"，而实际画面是定住的。
          (ap.videoFrozenMs > 0 ? `、★画面冻结中${ap.videoFrozenMs}ms(在等关键帧)` : '') +
          (ap.videoSingleDrops > 0 ? `、单次丢帧${ap.videoSingleDrops}` : '');
        // 判读指引：软解出帧间隔超一帧预算时直接给结论，省得用户自己算。
        const verdict: string = (ap.videoDecodeUs > 16667 &&
          d.decoderName.indexOf('(sw)') >= 0)
          ? '；★软解扛不住这个分辨率（本机无硬解可用或硬解档已试尽）'
          : '';
        return `AirPlay 解码器已生效：已解码 ${ap.decodedFrames} 帧；${decode}${verdict}；${render}`;
      }
      return 'AirPlay 解码器已就绪，等待首帧';
    }
    const status: CaptureStatus | null = this.capture;
    if (status !== null && status.state === 4) {
      // Strings: DecoderStatusAppliedFormat "解码器已生效：策略 {0}；实际 {1}。"
      return `解码器已生效：策略 ${DECODER_PREFERENCE_LABELS[this.decoderPreference]}；实际 硬件加速。`;
    }
    return '解码器状态：正在读取实际解码链路...';          // Strings: DecoderStatusDetecting
  }

  /**
   * 无线 AirPlay 卡片的实况行。
   *
   * 原来是写死的「当前声明：xxx」——那句话只反映下拉框选了什么，接收端根本
   * 没被启动过，属于典型的假成功。现在如实反映接收端 + mDNS 的真实状态，
   * 包括"广播失败"和"已连接并实时解码镜像"。
   */
  wireless_applied_text(): string {
    // 完全照搬上游 WirelessReceiverController.GetStatusText()（WirelessStatus）：
    //   !Running && StartError 非空 -> Format("StartFailedFormat", StartError)
    //   !Running                   -> Get("WirelessNotStarted")
    //   !Ready                     -> Get("WirelessStarting")
    //   Ready                      -> Format("WirelessRunningWithBackendFormat", backendLabel, receiverName)
    const ap: AirPlayStatus | null = this.airplay;
    if (ap === null || ap.running === 0) {
      if (ap !== null && ap.mdnsError.length > 0) {
        return t_format('StartFailedFormat', ap.mdnsError);
      }
      return t_key('WirelessNotStarted');
    }
    if (ap.mdnsRegistered === 0) {
      return t_key('WirelessStarting');
    }
    const name: string = this.wirelessName.length > 0 ? this.wirelessName : 'Mirract AirPlay';
    return t_format('WirelessRunningWithBackendFormat', t_key('WirelessBackendOriginal'), name);
  }


  /**
   * 收包率 vs 解码率（注脚）。两者一致 ⇒ 已拿满；
   * videoRxRate > airplayFps ⇒ 我们侧丢帧（队列太浅 / 软解跟不上）。
   * ★ 2026-10-11 加：用来一眼分清"iPhone 源端 30 fps" vs "源端 60 fps 我们丢了一半"。
   */
  video_rx_rate_note(): string {
    if (this.videoRxRate <= 0 || this.airplayFps <= 0) {
      return '';
    }
    const drop: number = this.videoRxRate - this.airplayFps;
    if (drop <= 1) {
      return ` · 收包${this.videoRxRate.toFixed(0)}fps/解码${this.airplayFps.toFixed(0)}fps（已拿满）`;
    }
    return ` · 收包${this.videoRxRate.toFixed(0)}fps/解码${this.airplayFps.toFixed(0)}fps（★丢${drop.toFixed(0)}fps）`;
  }

  airplay_running(): boolean {
    const ap: AirPlayStatus | null = this.airplay;
    return ap !== null && ap.running !== 0;
  }

  /**
   * AirPlay 音频的一句话判据 ——「有没有声音」必须能自证，不能靠用户听。
   *
   * ★ 判据必须成对读（audioPackets 与 audioFramesPlayed 一起看），只有这样才分得开：
   *     packets 涨 / played 不涨 → 数据进来了但没人取（渲染链不通）
   *     packets 也不涨           → raop 侧就没有音频数据（iPhone 没送或没协商上）
   *     audioOpenFailures > 0    → 音频流压根没建起来，audioError 里有确切原因
   *   单看任一个都会把"没数据"和"没出端点"混成同一句话，这正是本工程反复踩的坑。
   */
  airplay_audio_text(ap: AirPlayStatus): string {
    if (ap.audioError.length > 0) {
      return `音频未出声：${ap.audioError}`;
    }
    if (ap.audioPackets === 0) {
      return '音频未收到数据';
    }
    if (ap.audioFramesPlayed === 0) {
      return `音频已收 ${ap.audioPackets} 包但0帧播放（渲染链未取到数据）`;
    }
    const format: string = ap.audioFormat.length > 0 ? ` ${ap.audioFormat}` : '';
    const underrun: string = ap.audioUnderruns > 0 ? ` · 欠载 ${ap.audioUnderruns}` : '';
    // 增益必须亮出来：RAOP 音量单位是 dB（-144..0），0.0 增益 = iPhone 侧
    // 拉到 -30dB 以下/静音 —— 这与"数据在播但听不见"是两回事。
    const gainPct: number = Math.round(ap.audioGain * 100);
    const gain: string = gainPct <= 0
      ? ' · 音量 0%（iPhone 侧静音或音量极低）'
      : ` · 音量 ${gainPct}%`;
    return `音频播放中${format}（已播 ${ap.audioFramesPlayed} 帧）${gain}${underrun}`;
  }

  /**
   * 是否正在经 AirPlay 出画面（有 iPhone 已连上并推流）。
   *
   * ★ 为什么必须单独有这个判断：预览区的遮罩原本只看 `is_streaming()`，而它读的是
   *   **USB 采集状态机**（`CaptureStatus.state === 4`）。AirPlay 走的是另一条路 ——
   *   vendored 协议库的 raop 回调 → Annex-B 解码 → `OhosPreviewRenderer.present()`，
   *   全程不碰 CaptureState。于是 iPhone 镜像连上、帧也解出来了，画面却被
   *   「等待设备」那层遮罩盖住（此时 `has_device()` 也是 false，因为没选 USB 设备），
   *   表现为"连上了但一片黑"。这里把 `clients > 0` 认定为"正在出画面"，让遮罩让开。
   */
  airplay_mirroring(): boolean {
    const ap: AirPlayStatus | null = this.airplay;
    return ap !== null && ap.running !== 0 && ap.clients > 0;
  }

  /**
   * 接收端在跑、但还没在网上广播成功时，把原生层的最后一条消息摊给用户看。
   *
   * 为什么需要：状态行只能表达"待广播 / 已广播 / 广播失败"三种结论，而 iPhone
   * 搜不到设备时最需要的是**过程**——是 mDNS 被系统拒了，还是协议栈自己没起来。
   * 失败原因已经写在状态行里，这里不重复；其余情况给最后一条协议库日志。
   */
  airplay_verbose(): string {
    const ap: AirPlayStatus | null = this.airplay;
    if (ap === null || ap.running === 0) {
      return '';
    }
    if (ap.mdnsFailed > 0) {
      return '';                                  // 状态行里已经写了失败原因
    }
    const detail: string = ap.lastLog.length > 0 ? ap.lastLog : ap.lastError;
    if (detail.length === 0) {
      return '';
    }
    // 协议库的日志可能带长路径，截断，避免把卡片撑开。
    return detail.length > 140
      ? `原生：${detail.substring(0, 140)}…`
      : `原生：${detail}`;
  }

  /**
   * 发现层诊断行 —— 专治"已应答 N 次、iPhone 却搜不到"。
   *
   * ★ 为什么必须把它摊到界面上：这条链有两处让外部观测失效的设计 ——
   *   ① 本机开着 IP_MULTICAST_LOOP=0（防自反馈环的必需措施），我们自己发的组播
   *      包**不回环**，本机任何抓包工具都看不到；
   *   ② 来源为本机的包会被主动丢弃，于是 `tools/airplay_responder_probe.py
   *      --unicast` 这类本机探针敲出来恒为「0 应答」，**看不出响应器是死是活**。
   *   两条加在一起 ⇒ 排障只剩"在进程里记账、再摊到界面"这一条路。
   *
   * 判读（逐字段）：
   *   · 宣告「成功 0」      → 从来没宣告出去过，iPhone 无从发现；
   *   · 宣告「失败 >0」     → sendto 就失败，网卡/路由问题；
   *   · 出向组播网卡不是本机 Wi-Fi 地址 → 宣告从虚拟网卡出去了（空口收不到），
   *                          而单播应答照常，症状正是"已应答却搜不到"；
   *   · 最近应答来源若是 iPhone 的地址 → 它问过、我们也答了，问题在应答**内容**。
   *
   * ★ 后三行（已宣告服务 / 查询分类 / 最近一条查询）专治"两个病症状一模一样"：
   *   iPhone 的「屏幕镜像」列表只认 `_airplay._tcp` 的 PTR，但它顺手也会问
   *   `_raop._tcp`（找音频目标），这两条我们**都答得上**，`mdnsAnswered` 照样涨。
   *   所以「已应答 N 次却搜不到」其实是两种病：
   *     a) 问了 _airplay，我们手里却没有这个服务  → 注册环节掉的；
   *     b) 只问了 _raop，_airplay 的查询压根没来  → 宣告没出去/网络环节掉的。
   *   判读：
   *     · 查询分类里 `_airplay 0`            → 走 b)：iPhone 从没看见我们的 _airplay；
   *     · 有 `_airplay N` 但没有「答」        → 走 a)：我们手里没注册上这个服务；
   *     · 「已宣告服务」里缺 `_airplay._tcp`  → 走 a)，且这一条最直接；
   *     · 两者都正常却仍搜不到                → 只剩"应答内容"（A 记录/端口/TXT/model）。
   */
  airplay_diagnostics(): string {
    const ap: AirPlayStatus | null = this.airplay;
    if (ap === null || ap.running === 0) {
      return '';
    }
    const iface: string = ap.mdnsOutIface.length > 0 ? ap.mdnsOutIface : '未设置';
    const from: string = ap.mdnsLastFrom.length > 0
      ? `${ap.mdnsLastFrom}（回的 A 记录=${ap.mdnsLastAnswerIp.length > 0 ? ap.mdnsLastAnswerIp : '空'}）`
      : '还没有人问过';
    const dropped: string = ap.mdnsDroppedSelf > 0
      ? ` · 已丢弃本机来源包 ${ap.mdnsDroppedSelf} 个（本机探针会因此得到 0 应答，属正常）`
      : '';
    // 音频自己的账本：收包数只说明数据到手，播放帧数才是"真出声"的证据。
    // 两个数摊在一起，才能一眼看出卡在哪一段（喂不进去 / 建不了流 / 没人取）。
    const audioDiag: string = `\n音频：收包 ${ap.audioPackets} · 播放 ${ap.audioFramesPlayed} 帧`
      + ` · 喂入 ${ap.audioBytesFed} 字节`
      + ` · 格式 ${ap.audioFormat.length > 0 ? ap.audioFormat : '未确定'}`
      + (ap.audioRendererActive !== 0 ? ' · 流已建立' : ' · 流未建立')
      + (ap.audioUnderruns > 0 ? ` · 欠载 ${ap.audioUnderruns}` : '')
      + (ap.audioDroppedFrames > 0 ? ` · 丢旧帧 ${ap.audioDroppedFrames}` : '')
      + (ap.audioDecodeErrors > 0 ? ` · AAC解码错误 ${ap.audioDecodeErrors}（这些包补静音）` : '')
      + (ap.audioFlushes > 0 ? ` · flush ${ap.audioFlushes}` : '')
      + (ap.audioOpenFailures > 0 ? ` · 建流失败 ${ap.audioOpenFailures}` : '')
      + (ap.audioError.length > 0 ? ` · 错误 ${ap.audioError}` : '');
    return `发现层诊断：宣告 成功 ${ap.mdnsAnnounceSent} / 失败 ${ap.mdnsAnnounceFailed}`
      + ` · 出向组播网卡 ${iface} · 最近被应答的查询来自 ${from}${dropped}`
      + `\n已宣告服务：${ap.mdnsServices}`
      + `\n查询分类：${ap.mdnsQueryCounts}`
      + `\n最近一条查询：${ap.mdnsLastQuery}` + '\n' + this.decode_debug_detail_text()
      + audioDiag;
  }

  /**
   * 「应用 / 停止」按钮：真开关 AirPlay 接收端。
   * 改名或改分辨率时必须先停再起，否则新名字不会重新广播（mDNS 记录是旧的）。
   */
  private uiPrefs: preferences.Preferences | null = null;
  private autoControlSessionTried: boolean = false;

  private async ensure_ui_prefs(): Promise<preferences.Preferences | null> {
    if (this.uiPrefs !== null) return this.uiPrefs;
    const ctx: common.Context = this.appContext !== null ? this.appContext : getContext(this);
    try {
      this.uiPrefs = await preferences.getPreferences(ctx, 'mirract_ui_prefs');
    } catch (e) {
      this.uiPrefs = null;
    }
    return this.uiPrefs;
  }

  private uiPrefsLoaded: boolean = false;

  /** 同步获取 UI 偏好实例：避免异步 Promise 返回前用户已改动设置，随后被旧值回写覆盖。 */
  private get_ui_prefs_sync(): preferences.Preferences | null {
    if (this.uiPrefs !== null) return this.uiPrefs;
    const ctx: common.Context = this.appContext !== null ? this.appContext : getContext(this);
    try {
      this.uiPrefs = preferences.getPreferencesSync(ctx, { name: 'mirract_ui_prefs' });
    } catch (e) {
      this.uiPrefs = null;
    }
    return this.uiPrefs;
  }

  private save_ui_pref(key: string, val: preferences.ValueType): void {
    const p: preferences.Preferences | null = this.get_ui_prefs_sync();
    if (p !== null) {
      try {
        p.putSync(key, val);
        p.flushSync();
      } catch (writeErr) {
      }
    }
  }

  private load_v186_prefs_sync(): void {
    if (this.uiPrefsLoaded) return;
    this.uiPrefsLoaded = true;
    const p: preferences.Preferences | null = this.get_ui_prefs_sync();
    if (p === null) return;
    try {
      const cat: string = p.getSync('settingsCategory', 'projection') as string;
      if (cat === 'projection' || cat === 'control' || cat === 'application') this.set_settings_category(cat);
      const m: number = p.getSync('mirroringAutoControlMode', 0) as number;
      if (m >= 0 && m <= 4) this.mirroringAutoControlMode = m;
      const cm: number = p.getSync('controlInputModeIdx', 0) as number;
      if (cm >= 0 && cm <= 3) this.controlInputModeIdx = cm;
      const sbj: string = p.getSync('statusBarItems', '') as string;
      if (sbj !== '') {
        const arr: Object = JSON.parse(sbj);
        if (Array.isArray(arr)) {
          const clean: string[] = (arr as Object[]).filter((x: Object): boolean =>
            typeof x === 'string' && ['Resolution', 'FrameRate', 'PreviewRate', 'Latency', 'Audio', 'Battery', 'Temperature'].indexOf(String(x)) >= 0
          ).map((x: Object): string => String(x));
          this.statusBarItems = clean;
        }
      }
      const tbj: string = p.getSync('toolbarItems', '') as string;
      if (tbj !== '') {
        const tarr: Object = JSON.parse(tbj);
        if (Array.isArray(tarr)) {
          this.toolbarItems = (tarr as Object[]).map((x: Object): string => String(x));
          this.toolbarCustomized = true;
        }
      }
      this.toolbarIconsOnly = p.getSync('toolbarIconsOnly', false) as boolean;
      this.hidePreviewToolbar = p.getSync('hidePreviewToolbar', false) as boolean;
      this.hidePreviewStatusBar = p.getSync('hidePreviewStatusBar', false) as boolean;
      this.hideInterfaceDescriptions = p.getSync('hideInterfaceDescriptions', false) as boolean;
      this.mouseReverseH = p.getSync('mouseReverseH', false) as boolean;
      this.mouseReverseV = p.getSync('mouseReverseV', false) as boolean;
      this.appIncludeHidden = p.getSync('appIncludeHidden', false) as boolean;
      this.logFollowEnabled = p.getSync('logFollowEnabled', false) as boolean;
    } catch (e) {
      // 偏好损坏时保持上游默认项
    }
  }

  private mirroring_auto_options(): SelectOption[] {
    const labels: string[] = [
      t_key('MirroringAutoControlOff'),
      t_key('MirroringAutoControlAutomatic'),
      t_key('BluetoothControlLabel'),
      t_key('WiredControlLabel'),
      t_key('WirelessControlLabel')
    ];
    return labels.map((v: string): SelectOption => ({ value: v }));
  }

  private control_input_mode_options(): SelectOption[] {
    const labels: string[] = [
      t_key('ControlInputAuto'),
      t_key('ControlInputDirect'),
      t_key('ControlInputIndigo'),
      t_key('ControlInputStream')
    ];
    return labels.map((v: string): SelectOption => ({ value: v }));
  }

  private application_mode_options(): SelectOption[] {
    const labels: string[] = [
      t_key('ApplicationModeLightweight'),
      t_key('ApplicationModeComplete'),
      t_key('ApplicationModeTray')
    ];
    return labels.map((v: string): SelectOption => ({ value: v }));
  }

  private current_device_label(): string {
    for (const d of this.devices) {
      if (d.udid === this.selectedUdid && d.name !== '') return d.name;
    }
    return 'iPhone';
  }

  private apply_mirroring_auto_control(): void {
    if (this.mirroringAutoControlMode === 0) return;
    const active: boolean = this.is_streaming() || this.airplay_mirroring();
    if (!active) {
      this.autoControlSessionTried = false;
      return;
    }
    if (this.autoControlSessionTried) return;
    this.autoControlSessionTried = true;
    const rc = ReverseControlInput.shared();
    if (rc.isEnabled()) return;
    try {
      rc.setEnabled(true);
      rc.refreshChannel();
    } catch (e) {
      this.settingsStatus = String(e);
    }
  }

  private show_reverse_control_status_now(): void {
    const ctx: common.Context = this.appContext !== null ? this.appContext : getContext(this);
    const rc = ReverseControlInput.shared();
    const snap: RcStatusSnapshot = new RcStatusSnapshot();
    const enabled: boolean = rc.isEnabled();
    snap.mode = this.airplay_mirroring() ? 1 : 0;
    snap.deviceName = this.selectedUdid !== '' ? this.current_device_label() : 'iPhone';
    snap.stage = enabled ? 'Ready' : 'CheckingPermissions';
    snap.description = rc.statusText();
    snap.error = enabled ? '' : rc.errorText();
    snap.failureDetails = enabled ? '' : rc.diagnosisText();
    snap.isTerminal = enabled;
    snap.canCancel = !enabled;
    open_reverse_control_status(ctx, snap);
  }

  private open_toolbar_customize(statusBar: boolean): void {
    const ctx: common.Context = this.appContext !== null ? this.appContext : getContext(this);
    let initJson: string;
    if (statusBar) {
      initJson = JSON.stringify({ Items: this.statusBarItems, IconsOnly: false });
    } else if (this.toolbarCustomized) {
      initJson = JSON.stringify({ Items: this.toolbarItems, IconsOnly: this.toolbarIconsOnly });
    } else {
      initJson = default_toolbar_draft_json(false);
    }
    open_preview_toolbar_settings(ctx, statusBar, initJson,
      (draftJson: string): void => { this.apply_toolbar_draft(draftJson, statusBar, false); },
      (draftJson: string): boolean => { return this.apply_toolbar_draft(draftJson, statusBar, true); });
  }

  private apply_toolbar_draft(draftJson: string, statusBar: boolean, persist: boolean): boolean {
    try {
      const obj: Record<string, Object> = JSON.parse(draftJson) as Record<string, Object>;
      const arr = obj['Items'];
      if (!Array.isArray(arr)) return false;
      const items: string[] = (arr as Object[]).map((x: Object): string => String(x));
      if (statusBar) {
        this.statusBarItems = items.filter((x: string): boolean =>
          ['Resolution', 'FrameRate', 'PreviewRate', 'Latency', 'Audio', 'Battery', 'Temperature'].indexOf(x) >= 0);
        if (persist) this.save_ui_pref('statusBarItems', JSON.stringify(this.statusBarItems));
      } else {
        this.toolbarItems = items;
        this.toolbarCustomized = true;
        this.toolbarIconsOnly = obj['IconsOnly'] === true;
        if (persist) {
          this.save_ui_pref('toolbarItems', JSON.stringify(items));
          this.save_ui_pref('toolbarIconsOnly', this.toolbarIconsOnly);
        }
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  private toolbar_order(): string[] {
    if (this.toolbarCustomized) {
      const known: string[] = [
        'WirelessControlButton', 'UsbControlButton', 'BluetoothControlButton',
        'QuickMediaOutputButton', 'QuickImageSettingsButton', 'QuickPreviewWindowButton',
        'QuickScreenshotButton', 'QuickCopyScreenTextButton',
        'QuickSendPreviewFilesButton', 'QuickFullScreenButton'
      ];
      return this.toolbarItems.filter((x: string): boolean => known.indexOf(x) >= 0);
    }
    // 上游 PreviewToolbarSettings.cs 的 DefaultItems 默认 6 项
    return [
      'UsbControlButton', 'WirelessControlButton', 'BluetoothControlButton',
      'QuickPreviewWindowButton', 'QuickScreenshotButton', 'QuickFullScreenButton'
    ];
  }

  private toolbar_btn_visible(catalogId: string): boolean {
    return this.toolbar_order().indexOf(catalogId) >= 0;
  }

  private toggle_mirror_control(): void {
    const rc = ReverseControlInput.shared();
    try {
      if (rc.isEnabled()) {
        rc.setEnabled(false);
        this.settingsStatus = rc.statusText();
      } else {
        rc.setEnabled(true);
        rc.refreshChannel();
      }
      this.show_reverse_control_status_now();
    } catch (e) {
      this.settingsStatus = String(e);
    }
  }

  private status_bar_label(item: string): string {
    if (item === 'Resolution') return t_key('ResolutionLabel');
    if (item === 'FrameRate') return t_key('FrameRateLabel');
    if (item === 'PreviewRate') return t_key('PreviewRateLabel');
    if (item === 'Latency') return t_key('LatencyLabel');
    if (item === 'Audio') return t_key('AudioLabel');
    if (item === 'Battery') return t_key('StatusBarBattery');
    if (item === 'Temperature') return t_key('StatusBarTemperature');
    return item;
  }

  private status_bar_value(item: string): string {
    if (item === 'Resolution') return this.resolution_value();
    if (item === 'FrameRate') {
      if (this.airplay_mirroring()) {
        if (this.videoRxRate > 0) return this.videoRxRate.toFixed(1);
      } else {
        const cap = this.capture;
        if (cap !== null && cap.fps > 0) return cap.fps.toFixed(1);
      }
      return '—';
    }
    if (item === 'PreviewRate') {
      const pv: string = this.fps_value();
      const num: number = parseFloat(pv);
      return Number.isFinite(num) && num > 0 ? num.toFixed(1) : (pv === '' ? '—' : pv);
    }
    if (item === 'Latency') return this.latency_value();
    if (item === 'Audio') return this.audio_value();
    return '—';
  }

  private status_bar_detail(item: string): string {
    if (item === 'Resolution') return this.target_resolution_text();
    if (item === 'FrameRate') return t_key('InputRateDescription');
    if (item === 'PreviewRate') return 'fps';
    if (item === 'Latency') return t_key('EndToEndLabel');
    if (item === 'Audio') return '48 kHz PCM';
    return t('未读取');
  }

  private open_tray_panel_now(): void {
    const ctx: common.Context = this.appContext !== null ? this.appContext : getContext(this);
    const opts: TrayPanelOptions = new TrayPanelOptions();
    opts.mode = 2;
    opts.selectedName = this.current_device_label();
    opts.wirelessStatus = this.airplay_running() ? t('运行中') : t('已停止');
    opts.onRestore = (): void => {
      this.appModeTray = false;
      this.appMode = 1;
    };
    opts.onSettings = (): void => {
      this.set_settings_category('application');
    };
    opts.onModeChange = (mode: number): void => {
      if (mode === 0) { this.appModeTray = false; this.appMode = 0; }
      else if (mode === 1) { this.appModeTray = false; this.appMode = 1; }
    };
    open_tray_panel(ctx, opts);
  }

  private async send_files_to_device_flow(): Promise<void> {
    const ctx: common.Context = this.appContext !== null ? this.appContext : getContext(this);
    try {
      const dp = new picker.DocumentViewPicker(ctx);
      const opt = new picker.DocumentSelectOptions();
      opt.maxSelectNumber = 20;
      const uris: string[] = await dp.select(opt);
      if (uris.length === 0) return;
      const label: string = this.current_device_label();
      const hasIpa: boolean = uris.some((u: string): boolean => u.toLowerCase().includes('.ipa'));
      if (hasIpa) {
        open_preview_ipa_action(ctx, label, uris, false, (action: PreviewIpaAction): void => {
          if (action === PreviewIpaAction.Install) {
            open_preview_ipa_install(ctx, label, this.selectedUdid, uris);
          } else if (action === PreviewIpaAction.Transfer) {
            open_preview_file_transfer(ctx, label, uris);
          }
        });
      } else {
        open_preview_file_transfer(ctx, label, uris);
      }
    } catch (e) {
      const msg: string = String(e);
      if (msg.indexOf('13900042') < 0 && !msg.toLowerCase().includes('cancel')) {
        this.settingsStatus = msg;
      }
    }
  }

  apply_wireless(): void {
    if (this.airplayTransitioning) {
      return;
    }
    if (this.airplay_running()) {
      airPlayMdns.clear();
      this.stop_keep_alive();
      this.stop_mdns_pump_timer();
      this.airplayTransitioning = true;
      this.settingsStatus = '正在停止 AirPlay 接收端…';
      airplayStopAsync()
        .then((): void => {
          this.airplayTransitioning = false;
          this.airplay = airplayGetStatus();
          this.settingsStatus = 'AirPlay 接收端已停止';         // Strings: WirelessReceiverStopped
          this.poll_status();
        })
        .catch((): void => {
          this.airplayTransitioning = false;
          this.settingsStatus = 'AirPlay 接收端停止任务异常退出';
        });
      return;
    }

    this.airplayTransitioning = true;
    this.settingsStatus = t_key('WirelessStarting');
    airplayStartAsync(this.wirelessName, '')
      .then((code: number): void => {
        this.airplayTransitioning = false;
        if (code !== 0) {
          const failed: AirPlayStatus = airplayGetStatus();
          this.airplay = failed;
          this.settingsStatus = `AirPlay 接收端启动失败：${failed.lastError}`;
          return;
        }
        // 投屏期间必须保活：没有长时任务，App 一进后台进程就被系统冻结。
        this.start_keep_alive();
        try {
          airPlayMdns.pump();
        } catch (error) {
          const failure = error as BusinessError;
          console.warn('iPhoneMirror mDNS pump failed:', failure.message);
        }
        this.start_mdns_pump_timer();
        this.airplay = airplayGetStatus();
        this.settingsStatus = 'AirPlay 接收端已启动，正在向局域网广播…';
      })
      .catch((): void => {
        this.airplayTransitioning = false;
        this.settingsStatus = 'AirPlay 接收端启动任务异常退出';
      });
  }

  /**
   * 申请后台长时任务（DATA_TRANSFER）。
   *
   * 失败不阻断投屏，但**必须把原因显示出来**：保活静默失败的话，"App 一进后台
   * 进程被冻结、iPhone 搜不到"会变成一个永远查不出来的故障 —— 前台一切正常，
   * 切走就哑，而 answered 计数还挂着历史值。
   */
  private start_keep_alive(): void {
    if (this.appContext === null) {
      this.keepAliveError = '拿不到 UIAbilityContext';
      return;
    }
    const ctx: common.UIAbilityContext = this.appContext as common.UIAbilityContext;
    BackgroundKeepAlive.shared().start(ctx).then((ok: boolean) => {
      this.keepAliveError = ok ? '' : BackgroundKeepAlive.shared().errorText();
    });
  }

  private stop_keep_alive(): void {
    this.keepAliveError = '';
    if (this.appContext === null) return;
    const ctx: common.UIAbilityContext = this.appContext as common.UIAbilityContext;
    BackgroundKeepAlive.shared().stop(ctx);
  }

  version_text(): string {
    return `iPhoneMirror 鸿蒙版 · 核心 ABI v${apiVersion()}`;
  }

  /**
   * 原版按钮 IsEnabled="{Binding CanUseVisualPreviewTools}" 的等价判断。
   *
   * 上游定义（MainViewModel.cs:683-685）：
   *   (HasCaptureSession || IsMediaCasting) && !IsAudioOnlyAirPlay && !IsVideoProtected
   *
   * ★ 2026-09-20 纠错：这里原先只写 `is_streaming()`，口径**窄了两圈**，把两条路
   *   都挡在门外：
   *     · USB 侧：上游要的是 HasCaptureSession（**建了会话**就算），不必等到出画面；
   *       state 1/2/3（激活/等待设备/握手）期间画面还没出来，按钮却是该可用的。
   *     · AirPlay 侧：镜像**完全不碰** CaptureState（见 airplay_mirroring 的注释），
   *       iPhone 明明连上并在出画面，这个按钮却恒灰 —— 点击只回一句
   *       「该操作需先开始投屏」，表现就是"独立窗口根本不能用"。
   *   本移植没有媒体投放（IsMediaCasting）与纯音频/受保护内容这三条分支，
   *   所以剩下两项：有采集会话 **或** 正在经 AirPlay 出画面。
   */
  can_use_visual_tools(): boolean {
    return this.has_capture_session() || this.airplay_mirroring();
  }

  // ═══════════════════════════ 左侧导航（NavigationView） ═══════════════════════════

  /**
   * 原版 ApplyWorkspacePanelState() 的三行：
   *   MirroringPanelToggle.IsActive = showMirroring;
   *   DevicePanelToggle.IsActive    = showDevices;
   *   SettingsPanelToggle.IsActive  = showSettings;
   * 其余导航项（设备绑定器 / 输出 / 驱动 / 关于）**从不**被置为激活。
   */
private is_nav_active(key: string): boolean {
    if (key === 'mirroring') return this.showMirroringPanel;
    if (key === 'devices') return this.showDevicePanel;
    if (key === 'settings') return this.showControlPanel;
    if (key === 'hub') return this.showDeviceHubPanel;
    return false;
  }

  private set_settings_category(cat: string): void {
    this.settingsCategory = cat;
    this.save_ui_pref('settingsCategory', cat);
    const idx: number = cat === 'control' ? 1 : (cat === 'application' ? 2 : 0);
    if (this.settingsTabIndexes.length !== 1 || this.settingsTabIndexes[0] !== idx) {
      this.settingsTabIndexes = [idx];
    }
  }

  private on_settings_tab_index_change(): void {
    const first: number = this.settingsTabIndexes.length > 0 ? this.settingsTabIndexes[0] : 0;
    const idx: number = first === 1 ? 1 : (first === 2 ? 2 : 0);
    const cat: string = idx === 1 ? 'control' : (idx === 2 ? 'application' : 'projection');
    if (this.settingsCategory !== cat) {
      this.settingsCategory = cat;
      this.save_ui_pref('settingsCategory', cat);
    }
  }

  private refresh_segment_tab_options(): void {
    this.settingsTabOptions = SegmentButtonOptions.capsule({
      buttons: [
        { text: t_key('SettingsCategoryProjection') },
        { text: t_key('SettingsCategoryControl') },
        { text: t_key('SettingsCategoryApplication') },
      ] as SegmentButtonItemTuple,
      multiply: false,
      fontColor: this.themePalette().MUTED_TEXT,
      selectedFontColor: this.themePalette().CAPTURE_ACTION_TEXT,
      selectedBackgroundColor: this.themePalette().PRIMARY_ACTION,
    });
    const sIdx: number = this.settingsCategory === 'control' ? 1 : (this.settingsCategory === 'application' ? 2 : 0);
    if (this.settingsTabIndexes.length !== 1 || this.settingsTabIndexes[0] !== sIdx) {
      this.settingsTabIndexes = [sIdx];
    }
  }

  missing_backend(featureLabel: string): void {
    this.show_coming_soon(featureLabel, '鸿蒙版尚未接入对应的原生平台后端（Windows 端由 Media Foundation / 驱动服务提供）');
  }

  private toggle_source_field(index: number): void {
    if (index < 0 || index >= this.sourceCardFieldVis.length) return;
    const next: boolean[] = this.sourceCardFieldVis.slice();
    next[index] = !next[index];
    this.sourceCardFieldVis = next;
  }

  private get_main_window(): Promise<window.Window> {
    const cached: window.Window | undefined = AppStorage.get('im.mainWindowObject') as window.Window | undefined;
    if (cached !== undefined && cached !== null) {
      return Promise.resolve(cached);
    }
    const ctx: common.Context = this.getUIContext().getHostContext() as common.Context;
    return window.getLastWindow(ctx);
  }

  private is_max_status(status: window.WindowStatusType): boolean {
    return status === window.WindowStatusType.MAXIMIZE || status === window.WindowStatusType.FULL_SCREEN;
  }

  private sync_maximize_state(win?: window.Window): void {
    try {
      const w: window.Window | null = win ?? this.maximizeSyncWin;
      if (w !== null) {
        const st: window.WindowStatusType = w.getWindowStatus();
        let next: boolean = this.is_max_status(st);
        if (!next && this.isMaximized && st === window.WindowStatusType.FLOATING) {
          // 工作区 resize 兜底放大态：窗口仍是铺满工作区的大尺寸，保持还原图标；
          // 仅当用户手动拖小窗口（明显小于屏幕）时才恢复放大图标。
          const r: window.Rect = w.getWindowProperties().windowRect;
          const dsp: display.Display = display.getDefaultDisplaySync();
          next = (r.width >= dsp.width * 0.85 && r.height >= dsp.height * 0.75);
        }
        if (this.isMaximized !== next) {
          this.isMaximized = next;
        }
      }
    } catch (e) {
    }
  }

  private register_window_chrome_sync(): void {
    this.get_main_window().then((win: window.Window): void => {
      this.maximizeSyncWin = win;
      this.sync_maximize_state(win);
      try {
        this.winStatusCb = (status: window.WindowStatusType): void => {
          if (status === window.WindowStatusType.MINIMIZE) return;
          this.sync_maximize_state(win);
        };
        win.on('windowStatusChange', this.winStatusCb);
        try {
          win.on('windowStatusDidChange', this.winStatusCb);
        } catch (e) {
        }
      } catch (e) {
        console.warn('iPhoneMirror windowStatusChange subscribe failed:', (e as BusinessError).message);
      }
      try {
        this.winSizeCb = (size: window.Size): void => {
          this.sync_maximize_state(win);
        };
        win.on('windowSizeChange', this.winSizeCb);
      } catch (e) {
      }
    }).catch((): void => {});
  }

  private unregister_window_chrome_sync(): void {
    const win: window.Window | null = this.maximizeSyncWin;
    if (win === null) return;
    try {
      if (this.winStatusCb !== null) {
        win.off('windowStatusChange', this.winStatusCb);
        try {
          win.off('windowStatusDidChange', this.winStatusCb);
        } catch (e) {
        }
        this.winStatusCb = null;
      }
      if (this.winSizeCb !== null) {
        win.off('windowSizeChange', this.winSizeCb);
        this.winSizeCb = null;
      }
    } catch (e) {
    }
  }

  /** 兜底：直接把窗口放大铺满工作区（上方让出状态栏，底部保留 Dock/任务栏），绝不进入全屏。 */
  private async resize_to_work_area(win: window.Window): Promise<void> {
    let left: number = 0;
    let top: number = 0;
    let w: number = 0;
    let h: number = 0;
    const dsp: display.Display = display.getDefaultDisplaySync();
    try {
      const area: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      top = Math.max(0, area.topRect.height);
      left = Math.max(0, area.leftRect.width);
      h = Math.max(1, dsp.height - top - Math.max(0, area.bottomRect.height));
      w = Math.max(1, dsp.width - left - Math.max(0, area.rightRect.width));
    } catch (e) {
      w = dsp.width;
      h = Math.round(dsp.height * 0.94);
    }
    await win.moveWindowTo(left, top).catch((): void => {});
    await win.resize(w, h).catch((): void => {});
    this.isMaximized = true;
  }
  /**
   * 自绘标题栏「最大化 / 还原（缩小窗口）」：
   * 与上游 MainWindow.OnMaximizeClick 一致 —— 放大占满工作区但保留任务栏/Dock（不是全屏），
   * 放大后再次点击（或点缩小窗口图标）恢复放大前的浮动窗口尺寸与位置。
   */
  /**
   * 版本胶囊与 Windows 同步显示 v1.8.6-pre3。
   * 注：鸿蒙 app.json5 的 versionName 规范只允许数字和点（不允许 '-' 后缀），
   * 因此包内 versionName 记为 1.8.6，界面展示时补回上游预发布标识 -pre3。
   */
  private load_app_version_label(): void {
    bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
      .then((info: bundleManager.BundleInfo): void => {
        if (info.versionName.length > 0) {
          const vn: string = info.versionName;
          this.appVersionLabel = 'v' + vn + (vn.indexOf('-') >= 0 ? '' : '-pre3');
        }
      })
      .catch((): void => {});
  }

  /**
   * 主窗口最小尺寸限制（对齐上游 MainWindow.xaml 的 MinWidth="480" MinHeight="700" DIP）。
   * 上限夹取到当前工作区宽高的 85% 以内，避免小屏下限超出工作区卡死最大化。
   * isForcible=true 允许应用下限低于系统默认最小窗口尺寸。
   */
  private apply_min_window_limits(win: window.Window): void {
    try {
      const dsp: display.Display = display.getDefaultDisplaySync();
      const ratio: number = dsp.densityPixels || 1;
      let capW: number = dsp.width;
      let capH: number = dsp.height;
      try {
        const area: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
        capW = Math.max(1, dsp.width - Math.max(0, area.leftRect.width) - Math.max(0, area.rightRect.width));
        capH = Math.max(1, dsp.height - Math.max(0, area.topRect.height) - Math.max(0, area.bottomRect.height));
      } catch (avoidErr) {
      }
      const minW: number = capW > 0 ? Math.min(Math.round(480 * ratio), Math.round(capW * 0.85)) : Math.round(480 * ratio);
      const minH: number = capH > 0 ? Math.min(Math.round(700 * ratio), Math.round(capH * 0.85)) : Math.round(700 * ratio);
      win.setWindowLimits({ minWidth: minW, minHeight: minH }, true).catch((): void => {});
    } catch (e) {
    }
  }

  private toggle_maximize_window(): void {
    this.get_main_window().then(async (win: window.Window): Promise<void> => {
      let status: window.WindowStatusType = window.WindowStatusType.UNDEFINED;
      try {
        status = win.getWindowStatus();
      } catch (e) {
        status = this.isMaximized ? window.WindowStatusType.MAXIMIZE : window.WindowStatusType.FLOATING;
      }
      if (this.isMaximized || this.is_max_status(status)) {
        try {
          if (this.is_max_status(status)) {
            await win.recover();
          }
        } catch (err) {
          console.warn('iPhoneMirror recover failed:', (err as BusinessError).message);
        }
        // 对 resize 兜底放大或 recover 未还原尺寸的情况，按放大前记录的矩形精确恢复。
        if (this.preMaximizeRect !== null) {
          try {
            const cur: window.Rect = win.getWindowProperties().windowRect;
            const target: window.Rect = this.preMaximizeRect;
            if (!this.is_max_status(status) || Math.abs(cur.width - target.width) > 20) {
              await win.moveWindowTo(target.left, target.top).catch((): void => {});
              await win.resize(target.width, target.height).catch((): void => {});
            }
          } catch (e) {
          }
        }
        this.apply_min_window_limits(win);
        this.isMaximized = false;
        return;
      }

      try {
        this.preMaximizeRect = win.getWindowProperties().windowRect;
      } catch (e) {
        this.preMaximizeRect = null;
      }

      // 保持原版最小尺寸下限（480×700vp），避免还原后最小高度残留为 360。
      this.apply_min_window_limits(win);

      // 保证最大化不进入沉浸全屏：退出沉浸，且 Dock 与状态栏保持可见/可悬停。
      try {
        await win.setTitleAndDockHoverShown(true, true);
      } catch (e) {
      }
      try {
        await win.maximize(window.MaximizePresentation.EXIT_IMMERSIVE);
        await win.setTitleAndDockHoverShown(true, true).catch((): void => {});
      } catch (err) {
        console.warn('iPhoneMirror maximize(EXIT_IMMERSIVE) failed, fallback resize:', (err as BusinessError).message);
        await this.resize_to_work_area(win);
        return;
      }

      // 等窗口几何落定后按真实状态同步按钮（真最大化则 isMaximized=true；若系统异常未放大则兜底铺满工作区）。
      setTimeout((): void => {
        this.get_main_window().then((w: window.Window): void => {
          try {
            const st: window.WindowStatusType = w.getWindowStatus();
            if (this.is_max_status(st)) {
              this.isMaximized = true;
            } else {
              const r: window.Rect = w.getWindowProperties().windowRect;
              const dsp: display.Display = display.getDefaultDisplaySync();
              // 若系统 maximize 空跑且窗口确实还没放大到工作区量级，走工作区 resize 兜底；
              // 若已是兜底放大后的大尺寸窗口，保持 isMaximized=true。
              if (r.width < dsp.width * 0.88 || r.height < dsp.height * 0.75) {
                this.resize_to_work_area(w).catch((): void => {});
              } else {
                this.isMaximized = true;
              }
            }
          } catch (e) {
          }
        }).catch((): void => {});
      }, 220);
      this.isMaximized = true;
    }).catch((err: BusinessError): void => {
      console.warn('iPhoneMirror toggle_maximize_window failed:', err ? err.message : 'unknown');
    });
  }

  private status_bar_order(): string[] {
    const known: string[] = ['Resolution', 'FrameRate', 'PreviewRate', 'Latency', 'Audio', 'Battery', 'Temperature'];
    const clean: string[] = this.statusBarItems.filter((x: string): boolean => known.indexOf(x) >= 0);
    return clean.length > 0 ? clean : ['Resolution', 'FrameRate', 'PreviewRate', 'Latency', 'Audio'];
  }

  /**
   * 原版 NavigationViewItem —— 逐条照抄 ShellNavigationItem 的 ControlTemplate
   * （MainWindow.xaml:132–244）：
   *
   *   NavigationItemRoot   Grid  Height = MinHeight = 44
   *   InteractionBackground Border Margin="4,0" CornerRadius=7     ← 左右各内缩 4
   *   ActiveIndicator      Border Width=3 Height=18 CornerRadius=2
   *                               Margin="4,0,0,0" 左对齐 垂直居中，激活时 Opacity=1
   *   NavigationIcon       ContentPresenter 在 ColumnDefinition Width="48" 内居中
   *   PaneItemText         Margin="8,0,12,0"  FontSize=13
   *
   * 三者是**同一个 Grid 单元里的叠加层**：ActiveIndicator 不占位、不推挤图标。
   * 所以这里用 Stack 把「背景层 / 强调条 / 内容层」叠起来，而不是串成 Row。
   *
   * 激活态配色也照触发器来（原版 MultiTrigger）：
   *   IsActive 且 pane 展开 → InteractionBackground = ControlFillBrush
   *   IsActive 且 pane 收起 → InteractionBackground = Transparent（只剩强调条）
   *   非激活               → Transparent（hover 时见 nav_item_background：
   *                           自绘 CONTROL_HOVER 圆角，**不用**系统 hoverEffect
   *                           —— 它会画出贯穿整条侧栏的方框，用户明确反感过）
   * 原版此处另有「激活时文字 SemiBold + AccentBrush 前景」，一并还原。
   */
@Builder
  nav_item(entry: NavEntry) {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(this.navRailWidth - NAV_ITEM_BG_INSET * 2)
        .height('100%')
        .borderRadius(NAV_ITEM_BG_RADIUS)
        .backgroundColor(this.nav_item_background(entry.key))

      Row()
        .width(NAV_ACTIVE_BAR_WIDTH)
        .height(NAV_ACTIVE_BAR_HEIGHT)
        .borderRadius(2)
        .backgroundColor(this.themePalette().ACCENT)
        .opacity(this.is_nav_active(entry.key) ? 1 : 0)
        .position({ x: NAV_ITEM_BG_INSET, y: (NAV_ITEM_HEIGHT - NAV_ACTIVE_BAR_HEIGHT) / 2 })

      Row() {
        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({
            iconName: entry.iconName,
            iconSize: 20,
            iconColor: this.is_nav_active(entry.key)
              ? this.themePalette().ACCENT : this.themePalette().MUTED_TEXT,
          })
        }
        .width(NAV_ICON_COLUMN)
        .height('100%')

        if (this.navExpanded) {
          Text(entry.label)
            .fontSize(13)
            .fontWeight(FontWeight.Normal)
            .fontColor(this.is_nav_active(entry.key)
              ? this.themePalette().TEXT : this.themePalette().MUTED_TEXT)
            .margin({ left: 8, right: 12 })
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height(NAV_ITEM_HEIGHT)
    .margin({ top: 2, bottom: 2 })
    .onHover((isHover: boolean): void => {
      this.hoverNavKey = isHover ? entry.key : '';
      if (isHover) {
        this.nav_tip_enter(entry.key);
      } else {
        this.nav_tip_leave(entry.key);
      }
    })
    .bindPopup(this.navTipKey === entry.key, this.nav_popup(entry))
    .onClick((): void => {
      this.on_nav(entry.key);
    })
  }

  /** 原版 InteractionBackground 的四种取值（见 nav_item 注释里的触发器表）。
   *  额外加入 hover：非激活项 hover 时用 CONTROL_HOVER，圆角背景替代系统方框高亮。
   */
private nav_item_background(key: string): ResourceColor {
    if (this.is_nav_active(key)) {
      return this.themePalette().CONTROL_FILL;
    }
    return this.hoverNavKey === key ? this.themePalette().CONTROL_HOVER : Color.Transparent;
  }

  // ───────────── 导航项名称气泡（原版 ToolTip；WPF 内建行为，非工程自写） ─────────────

  /**
   * hover 进入某一项：按 WPF ToolTipService 的默认时序延时弹出。
   *
   * 若气泡刚在别处消失不到 100ms（BetweenShowDelay），则立即弹出 —— 这正是原版
   * 「鼠标沿图标条划过时气泡紧跟着换」的观感来源；首次进入则要等满 1 秒。
   */
  private nav_tip_enter(key: string): void {
    if (this.navTipTimer !== -1) {
      clearTimeout(this.navTipTimer);
      this.navTipTimer = -1;
    }
    if (this.navTipKey === key) {
      return;
    }
    const withinBetween: boolean = this.navTipLastHideMs > 0 &&
      (Date.now() - this.navTipLastHideMs) < NAV_TOOLTIP_BETWEEN_DELAY_MS;
    if (withinBetween) {
      this.navTipKey = key;
      return;
    }
    this.navTipTimer = setTimeout((): void => {
      this.navTipTimer = -1;
      this.navTipKey = key;
    }, NAV_TOOLTIP_INITIAL_DELAY_MS);
  }

  /**
   * hover 移出：气泡立即消失（原版也是移开即关），并记下时刻供 BetweenShowDelay 判定。
   * 若气泡压根没弹出来（停留不足 1 秒就走了），不记时刻 —— 下一项仍需重新等满 1 秒。
   */
  private nav_tip_leave(key: string): void {
    if (this.navTipTimer !== -1) {
      clearTimeout(this.navTipTimer);
      this.navTipTimer = -1;
    }
    if (this.navTipKey === key) {
      this.navTipKey = '';
      this.navTipLastHideMs = Date.now();
    }
  }

  /**
   * 气泡本体：WPF-UI 4.3.0 DefaultToolTipStyle 的自绘复刻
   * （#2C2C2C 底 / 1px 边框 / 圆角 4 / 内边距 12 / 字号 12 / 行高 16 / 最大宽 260）。
   */
  @Builder
  nav_tooltip(text: string) {
    Text(text)
      .fontSize(NAV_TOOLTIP_FONT_SIZE)
      .lineHeight(NAV_TOOLTIP_LINE_HEIGHT)
      .fontColor(this.themePalette().TOOLTIP_FOREGROUND)
      .constraintSize({ maxWidth: NAV_TOOLTIP_MAX_WIDTH })
      .padding(NAV_TOOLTIP_PADDING)
      .backgroundColor(this.themePalette().TOOLTIP_BACKGROUND)
      .border({ width: 1, color: this.themePalette().TOOLTIP_BORDER })
      .borderRadius(NAV_TOOLTIP_RADIUS)
  }

  /**
   * 气泡的弹出参数。
   *
   * 单独抽成方法而不是内联字面量：`CustomPopupOptions.shadow` 的类型是
   * `ShadowOptions | ShadowStyle`，ArkTS 严格模式下 union 里的**裸对象字面量**
   * 无法确定要按哪个分支推断（工程内也没有别的 shadow 先例）。这里先把 shadow
   * 标成已声明的 ShadowOptions，再作为值传进去，完全规避该推断问题。
   */
  private nav_popup(entry: NavEntry): CustomPopupOptions {
    const shadow: ShadowOptions = {
      radius: NAV_TOOLTIP_SHADOW_RADIUS,
      color: NAV_TOOLTIP_SHADOW_COLOR,
      offsetX: 0,
      offsetY: NAV_TOOLTIP_SHADOW_OFFSET_Y,
    };
    const options: CustomPopupOptions = {
      builder: (): void => { this.nav_tooltip(entry.tooltip) },
      // 原版未设 ToolTipService.Placement，由 WPF 按鼠标位置自动放置；这里固定
      // 在导航项右侧、垂直居中（收起态观感与 Windows 一致）。
      placement: Placement.Right,
      enableArrow: false,
      mask: false,
      autoCancel: false,
      radius: NAV_TOOLTIP_RADIUS,
      shadow: shadow,
    };
    return options;
  }

  /**
   * 原版各 OnNavigateXxxClick 的逐条还原：
   *
   *   OnNavigateMirroringClick  → SetLeftWorkspacePanel(
   *                                 _leftWorkspacePanel == Mirroring ? None : Mirroring)
   *   OnNavigateDevicesClick    → SetLeftWorkspacePanel(
   *                                 _leftWorkspacePanel == Devices ? None : Devices)
   *   OnNavigateSettingsClick   → SetSettingsPanelVisible(!_isSettingsPanelVisible)
   *   OnNavigateReverseControlClick → new DeviceBindingWindow(...).Show()
   *   OnNavigateOutputClick     → OnMediaOutputSettingsRequested() → new MediaOutputSettingsWindow
   *   OnNavigateDriverClick     → OpenDriverManagerCommand → 启动独立的驱动管理器进程
   *   OnNavigateAboutClick      → OnAboutClick → App.ShowAboutWindow(this, _viewModel)
   *
   * 注意「投屏 / 投屏来源」是**再点一次收起**（None = 两个左侧面板都关），
   * 不是简单的互斥显示。
   */
on_nav(key: string): void {
    if (key === 'mirroring') {
      const next: boolean = !this.showMirroringPanel;
      this.showMirroringPanel = next;
      this.showDevicePanel = false;
    } else if (key === 'devices') {
      const next: boolean = !this.showDevicePanel;
      this.showDevicePanel = next;
      this.showMirroringPanel = false;
    } else if (key === 'settings') {
      const next: boolean = !this.showControlPanel;
      this.showControlPanel = next;
      if (next) {
        this.showDeviceHubPanel = false;
        this.refresh_segment_tab_options();
      }
    } else if (key === 'hub') {
      const next: boolean = !this.showDeviceHubPanel;
      this.showDeviceHubPanel = next;
      if (next) {
        this.showControlPanel = false;
        this.refresh_segment_tab_options();
      }
    } else if (key === 'binding') {
      this.launch_subwindow((ctx: common.Context): void => {
        open_device_binding(ctx, []);
      });
    } else if (key === 'output') {
      this.launch_subwindow((ctx: common.Context): void => {
        open_media_output_settings(ctx, false);
      });
    } else if (key === 'about') {
      this.launch_subwindow((ctx: common.Context): void => {
        open_about(ctx, 0);
      });
    } else if (key === 'files') {
      this.launch_subwindow((ctx: common.Context): void => {
        open_file_manager(ctx);
      });
    } else if (key === 'driver') {
      this.show_coming_soon(t_key('DriverManagerButton'),
        '鸿蒙版通过系统「扩展外设驱动」访问 Apple USB 设备（无 DriverInstaller.exe 独立进程）；USB/驱动环境状态可在关于页「诊断」中查看');
    }
  }

@Builder
  nav_rail() {
    Column() {
      Row() {
        Row() {
          FluentSymbol({ iconName: 'Navigation20', iconSize: 20, iconColor: this.themePalette().TEXT })
            .scale({ x: this.navTogglePressed ? NAV_TOGGLE_PRESSED_SCALE : 1 })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 6 })
        .borderRadius(NAV_ITEM_BG_RADIUS)
        .backgroundColor(this.navToggleHover
          ? this.themePalette().CONTROL_HOVER : Color.Transparent)
      }
      .width('100%')
      .height(44)
      .padding({ left: NAV_ITEM_BG_INSET, right: NAV_ITEM_BG_INSET })
      .onHover((isHover: boolean): void => {
        this.navToggleHover = isHover;
      })
      .onTouch((event: TouchEvent): void => {
        if (event.type === TouchType.Down) {
          this.getUIContext().animateTo({ duration: NAV_TOGGLE_PRESSED_MS, curve: Curve.EaseOut },
            (): void => { this.navTogglePressed = true; });
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.getUIContext().animateTo({ duration: NAV_TOGGLE_PRESSED_MS, curve: Curve.EaseOut },
            (): void => { this.navTogglePressed = false; });
        }
      })
      .onClick((): void => {
        const expand: boolean = !this.navExpanded;
        this.navExpanded = expand;
        this.getUIContext().animateTo({
          duration: NAV_EXPAND_ANIM_MS,
          curve: Curve.EaseInOut,
        }, (): void => {
          this.navRailWidth = expand ? NAV_RAIL_OPEN : NAV_RAIL_COMPACT;
        });
      })

      ForEach(nav_main(), (entry: NavEntry, index: number): void => {
        if (index === NAV_SEPARATOR_AT) {
          Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 8, right: 8, top: 6, bottom: 6 })
        }
        this.nav_item(entry)
      }, (entry: NavEntry): string => entry.key)

      Blank()

      Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 8, right: 8, bottom: 6 })
      this.nav_item(nav_footer())
    }
    .width(this.navRailWidth)
    .height('100%')
    .padding({ left: 0, right: 0, top: 6, bottom: 6 })
    .backgroundColor(Color.Transparent)
  }

  // ═══════════════════════════ HeaderPanel ═══════════════════════════

@Builder
  header() {
    Row() {
      Column() {
        Row() {
          Text('Mirract')
            .fontSize(24)
            .fontWeight(600)
            .fontColor(this.themePalette().TEXT)

          Text(this.appVersionLabel)
            .fontSize(12)
            .fontColor(this.themePalette().MUTED_TEXT)
            .padding({ left: 9, right: 9, top: 3, bottom: 3 })
            .margin({ left: 10, top: 1 })
            .backgroundColor(this.themePalette().CONTROL_FILL)
            .border({ width: 1, color: this.themePalette().BORDER_SOFT })
            .borderRadius(12)
        }
        .alignItems(VerticalAlign.Center)

        Text('HarmonyPC USB 低延迟与 AirPlay 无线投屏')
          .fontSize(12)
          .fontColor(this.themePalette().MUTED_TEXT)
          .margin({ top: 4 })
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ right: 16 })
      .gesture(
        TapGesture({ count: 2 }).onAction((): void => { this.toggle_maximize_window(); })
      )

      Row() {
        Ellipse()
          .width(6)
          .height(6)
          .fill(this.usbDriverReady ? this.themePalette().SUCCESS : this.themePalette().MUTED_TEXT)
        Text(this.driverState)
          .fontSize(12)
          .fontColor(this.themePalette().TEXT)
          .margin({ left: 8 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .constraintSize({ maxWidth: 280 })
      .margin({ right: 18 })

      Stack() {
        Text(this.has_capture_session() ? t('停止投屏') : t('开始投屏'))
          .fontSize(14)
          .fontWeight(600)
          .fontColor(this.themePalette().CAPTURE_ACTION_TEXT)
          .textAlign(TextAlign.Center)
          .width('100%')
          .height('100%')
      }
      .width(CAPTURE_ACTION_WIDTH)
      .height(CAPTURE_ACTION_HEIGHT)
      .borderRadius(12)
      .backgroundColor(this.has_capture_session() ? this.themePalette().CAPTURE_STOP : this.themePalette().CAPTURE_START)
      .border({
        width: 1,
        color: this.has_capture_session() ? this.themePalette().CAPTURE_STOP_BORDER : this.themePalette().CAPTURE_START_BORDER
      })
      .opacity(this.has_capture_session() ? (this.can_stop() ? 1.0 : 0.4) : (this.can_start() ? 1.0 : 0.4))
      .margin({ right: 12 })
      .hoverEffect(HoverEffect.Highlight)
      .onClick((): void => {
        if (this.has_capture_session()) {
          if (this.can_stop()) this.stop();
        } else {
          if (this.can_start()) this.start();
        }
      })

      Row() {
        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'Subtract20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(44)
        .height(38)
        .borderRadius(8)
        .margin({ left: 1, right: 1 })
        .hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.minimize_window(); })

        Stack({ alignContent: Alignment.Center }) {
          if (this.isMaximized) {
            // 缩小窗口（还原）图标：左下前景方框带主题底色，盖住右上后景方框的重叠线
            Stack({ alignContent: Alignment.TopStart }) {
              Stack()
                .width(11)
                .height(11)
                .border({ width: 1.3, color: this.themePalette().TEXT })
                .borderRadius(1.5)
                .position({ x: 5, y: 1 })
              Stack()
                .width(11)
                .height(11)
                .backgroundColor(this.themePalette().BACKGROUND)
                .border({ width: 1.3, color: this.themePalette().TEXT })
                .borderRadius(1.5)
                .position({ x: 1, y: 5 })
            }
            .width(17)
            .height(17)
          } else {
            FluentSymbol({ iconName: 'Maximize20', iconSize: 15, iconColor: this.themePalette().TEXT })
          }
        }
        .width(44)
        .height(38)
        .borderRadius(8)
        .margin({ left: 1, right: 1 })
        .hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.toggle_maximize_window(); })

        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'Dismiss20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(44)
        .height(38)
        .borderRadius(8)
        .margin({ left: 1, right: 1 })
        .hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.on_custom_close(); })
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 2, bottom: 0 })
    .margin({ bottom: 18 })
  }

  // ═══════════════════════════ LeftPanelHost（DevicePanel） ═══════════════════════════

  // device_row 已改为模块级的 DeviceRow 组件（见文件开头）：@Builder 的参数按值
  // 传递、且传的不是对象字面量，行内的 this.selectedUdid 判断不会刷新 ——
  // 症状是点设备不会移动选中高亮。

@Builder
  device_panel() {
    Column() {
      Row() {
        Text(t_key('DevicesTitle'))
          .fontSize(14)
          .fontWeight(600)
          .fontColor(this.themePalette().TEXT)
          .layoutWeight(1)
          .maxLines(1)

        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'ArrowClockwise20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .margin({ right: 4 })
        .hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.refresh(); })

        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'Settings20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .margin({ right: 4 })
        .hoverEffect(HoverEffect.Highlight)
        .bindMenu([
          { value: (this.sourceCardFieldVis[0] ? '✓ ' : '') + t_key('SourceCardOptionIcon'), action: (): void => { this.toggle_source_field(0); } },
          { value: (this.sourceCardFieldVis[1] ? '✓ ' : '') + t_key('SourceCardOptionName'), action: (): void => { this.toggle_source_field(1); } },
          { value: (this.sourceCardFieldVis[2] ? '✓ ' : '') + t_key('SourceCardOptionModel'), action: (): void => { this.toggle_source_field(2); } },
          { value: (this.sourceCardFieldVis[3] ? '✓ ' : '') + t_key('SourceCardOptionSystemVersion'), action: (): void => { this.toggle_source_field(3); } },
          { value: (this.sourceCardFieldVis[4] ? '✓ ' : '') + t_key('SourceCardOptionStatus'), action: (): void => { this.toggle_source_field(4); } },
          { value: (this.sourceCardFieldVis[5] ? '✓ ' : '') + t_key('SourceCardOptionTransport'), action: (): void => { this.toggle_source_field(5); } },
          { value: t_key('ToolbarReset'), action: (): void => { this.sourceCardFieldVis = [true, true, true, true, true, true]; } }
        ])

        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'Dismiss20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.showDevicePanel = false; })
      }
      .width('100%')

      if (this.devices.length > 0) {
        Text(t_key('DeviceCountFormat').replace('{0}', String(this.devices.length)))
          .fontSize(12)
          .fontColor(this.themePalette().MUTED_TEXT)
          .width('100%')
          .margin({ top: 4 })
      }

      if (this.devices.length > 0) {
        List() {
          ForEach(this.devices, (device: DeviceInfo): void => {
            ListItem() {
              Column() {
                Row() {
                  if (this.sourceCardFieldVis[0]) {
                    Row() {
                      FluentSymbol({
                        iconName: 'Phone20',
                        iconSize: 19,
                        iconColor: this.selectedUdid === device.udid ? this.themePalette().ACCENT : this.themePalette().MUTED_TEXT
                      })
                    }
                    .width(36)
                    .height(36)
                    .borderRadius(9)
                    .backgroundColor(this.themePalette().CONTROL_FILL)
                    .justifyContent(FlexAlign.Center)
                    .margin({ right: 10 })
                  }
                  Column() {
                    if (this.sourceCardFieldVis[1]) {
                      Row() {
                        Text(device.name.length > 0 ? device.name : device.udid)
                          .fontSize(13)
                          .fontWeight(600)
                          .fontColor(this.themePalette().TEXT)
                          .layoutWeight(1)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        if (this.selectedUdid === device.udid) {
                          FluentSymbol({ iconName: 'Checkmark20', iconSize: 16, iconColor: this.themePalette().ACCENT })
                        }
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)
                    }
                    if (this.sourceCardFieldVis[2]) {
                      Text(device.productType)
                        .fontSize(12)
                        .fontColor(this.themePalette().MUTED_TEXT)
                        .maxLines(1)
                        .margin({ top: 2 })
                    }
                    if (this.sourceCardFieldVis[3]) {
                      Text('iOS ' + device.osVersion)
                        .fontSize(12)
                        .fontColor(this.themePalette().MUTED_TEXT)
                        .maxLines(1)
                    }
                    Row() {
                      if (this.sourceCardFieldVis[4]) {
                        Text(device.status)
                          .fontSize(11)
                          .fontColor(this.themePalette().MUTED_TEXT)
                          .layoutWeight(1)
                          .maxLines(1)
                      }
                      if (this.sourceCardFieldVis[5]) {
                        Text('USB')
                          .fontSize(11)
                          .fontColor(this.themePalette().MUTED_TEXT)
                          .constraintSize({ maxWidth: 108 })
                          .maxLines(1)
                      }
                    }
                    .width('100%')
                    .margin({ top: 4 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                }
                .width('100%')
              }
              .width('100%')
              .padding(10)
              .margin({ bottom: 7 })
              .borderRadius(10)
              .backgroundColor(this.selectedUdid === device.udid ? this.themePalette().CONTROL_FILL : Color.Transparent)
              .border({
                width: 1,
                color: this.selectedUdid === device.udid ? this.themePalette().ACCENT : this.themePalette().BORDER_SOFT
              })
              .onClick((): void => { this.select_device(device); })
            }
          }, (device: DeviceInfo): string =>
            device.udid + '|' + device.status + '|' + (this.selectedUdid === device.udid ? 'S' : '-') + '|' + JSON.stringify(this.sourceCardFieldVis))
        }
        .width('100%')
        .layoutWeight(1)
        .margin({ top: 12 })
        .scrollBar(BarState.Auto)
      } else {
        Column() {
          FluentSymbol({ iconName: 'Phone20', iconSize: 22, iconColor: this.themePalette().MUTED_TEXT })
          Text(t_key('StatusWaitingDevice'))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePalette().TEXT)
            .margin({ top: 10 })
          Text(t_key('TrayNoDevices'))
            .fontSize(12)
            .fontColor(this.themePalette().MUTED_TEXT)
            .textAlign(TextAlign.Center)
            .margin({ top: 6 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .margin({ top: 12 })
      }

      Text(t_key('KeepUnlocked'))
        .fontSize(12)
        .fontColor(this.themePalette().MUTED_TEXT)
        .textAlign(TextAlign.Center)
        .width('100%')
        .margin({ top: 12 })
    }
    .width(DEVICE_PANEL_WIDTH)
    .height('100%')
    .padding(16)
    .backgroundColor(this.themePalette().CONTROL_FILL)
    .borderRadius(16)
    .border({ width: 1, color: this.themePalette().BORDER_SOFT })
  }

  // ═══════════════════════════ LeftPanelHost（MirroringPanel） ═══════════════════════════

  /**
   * 按钮当前不可用时的点击反馈。
   *
   * 尺寸与禁用态取值仍照原版（MainWindow.xaml 的 ToolButton 样式 :89–97 与基础
   * Button 模板 App.xaml:39–93：FontSize=12、MinHeight=36、Padding="8,7"、
   * CornerRadius=11、禁用态 Opacity=0.34），但**渲染不再是 @Builder** ——
   * 见 ToolPanelButton / QuickBarButton 的说明：按值传参的 @Builder 不会动态刷新，
   * 可用性会冻在首帧。
   *
   * 两条出口都要给确切答复（不静默假装成功）：未实现的动作弹「敬请期待」，
   * 已实现但条件不足的明说缺什么。
   */
  private block_action(action: string): void {
    if (NOT_IMPLEMENTED_ACTIONS.includes(action)) {
      this.show_not_implemented(action);
    } else {
      // 已实现但当前不满足条件（例如还没开始投屏）。
      this.settingsStatus = '该操作需先开始投屏';
    }
  }

  // ═══════════════ 未实现功能的统一反馈 ═══════════════

  /**
   * 弹一条「敬请期待」，并把确切原因同时写进设置面板的状态行。
   *
   * 两件事都要做：用户要的是即时反馈（浮层），排查与交代需要的是确切成因
   * （面板里那行字）。只写面板 = 用户看不见；只弹浮层 = 事后无从查证。
   */
  private show_coming_soon(feature: string, reason: string): void {
    this.comingSoonText = `${feature}：敬请期待`;
    this.settingsStatus = `${feature}：敬请期待 —— ${reason}`;
    if (this.comingSoonTimer >= 0) {
      clearTimeout(this.comingSoonTimer);
    }
    this.comingSoonTimer = setTimeout((): void => {
      this.comingSoonText = '';
      this.comingSoonTimer = -1;
    }, COMING_SOON_DURATION_MS);
  }

  /**
   * 动作 → 未实现说明。列在这里的动作，UI 层都没有接上真实实现（以代码事实为准，
   * 不是"看起来像"）：录制推流需要编码管线，鸿蒙版尚未接。
   *
   * 其余动作（image/refresh/bluetooth/window/screenshot/fullscreen）都已接真实实现，
   * 走各自的 run_tool_action / run_quick_action 分支，不会再落进这里。
   */
  show_not_implemented(action: string): void {
    if (action === 'media') {
      this.launch_subwindow((ctx: common.Context): void => {
        open_media_output_settings(ctx, false);
      });
    } else {
      this.settingsStatus = t('该功能') + '：' + '鸿蒙版尚未实现此平台后端。';
      this.show_coming_soon('该功能', '鸿蒙版尚未实现。');
    }
  }

  /** 全屏预览开关：true = 主窗口正处于沉浸全屏。 */
  private fullscreenOn: boolean = false;

  /**
   * 截图（原版 ScreenshotCommand）：截取预览 XComponent（id='preview'）当前画面，
   * 编码成 PNG 后写入**应用私有目录**（filesDir/iPhoneMirror/Screenshots/）。
   *
   * ★ 为什么不用 photoAccessHelper 写系统相册：写相册需要
   *   ohos.permission.WRITE_IMAGEVIDEO，而它在 SDK 的 availableLevel 其实是
   *   **system_basic**（1.0.25 一度误标成 normal）。system_basic 权限必须进签名
   *   profile 的 acls.allowed-acls 才能装包，而当前 profile 只放行了
   *   `ACCESS_DDK_USB`、未含本条 ⇒ 截图仍写应用私有目录（无需任何权限即可写），
   *   用户在文件管理 / 关于页「打开日志目录」同级的 Screenshots 文件夹里取走。
   *   若以后要写系统相册，按 DevEco 自动签名同样流程申请本条 ACL 后再改回。
   *
   * ★ 为什么用 componentSnapshot 而不是直接拿解码帧：AirPlay 无线镜像不走 Core 的
   *   capture_session（im_copy_latest_video_frame 会回 CaptureBackendUnavailable），
   *   而无线才是主力路径；componentSnapshot 截的是 ArkUI 真正渲染的那一帧，USB 与
   *   AirPlay 都涵盖，不必改原生管线。
   *
   * ★ 已知边界（不假成功）：XComponent 是 SURFACE 类型，个别 API 版本/设备上
   *   componentSnapshot 可能截不到 surface 内容（得黑图）。实测是黑图再告诉我。
   *
   * ★ 独立窗口开着时主窗口预览区是空的，此时在主窗口截图无意义 —— 可用性已据此关掉。
   */
  private async capture_screenshot(): Promise<void> {
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      pixelMap = await componentSnapshot.get('preview');
      if (pixelMap === null) {
        this.settingsStatus = '截图失败：未能取到预览画面（componentSnapshot 返回空）';
        return;
      }
      packer = image.createImagePacker();
      const data: ArrayBuffer = await packer.packToData(pixelMap, {
        format: 'image/png',
        quality: 100,
      });
      const context: common.Context | null = this.appContext;
      if (context === null) {
        this.settingsStatus = '截图保存失败：拿不到应用上下文';
        return;
      }
      const dir: string = context.filesDir + '/PhoneMirror/Screenshots';
      try {
        fs.mkdirSync(dir, true);
      } catch (e) {
        // 目录已存在等情况忽略
      }
      const stamp: string = this.screenshot_timestamp();
      const path: string = `${dir}/${stamp}.png`;
      const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
      try {
        fs.writeSync(file.fd, data);
      } finally {
        fs.closeSync(file);
      }
      this.settingsStatus = `截图已保存到应用目录：${path}`;
    } catch (error) {
      const failure = error as BusinessError;
      this.settingsStatus = `截图失败：${failure.code} ${failure.message}`;
    } finally {
      if (packer !== null) {
        await packer.release();
      }
      if (pixelMap !== null) {
        pixelMap.release();
      }
    }
  }

  /** 截图文件名用的时间戳：YYYYMMDD_HHMMSS（本地时区）。 */
  private screenshot_timestamp(): string {
    const d: Date = new Date();
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}` +
      `_${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}`;
  }

  /**
   * 全屏预览（原版 FullscreenCommand）：切换主窗口的沉浸全屏。
   *
   * 实现是 window.setWindowLayoutFullScreen + setWindowSystemBarEnable（隐藏/
   * 恢复状态栏与导航栏），而不是真去改窗口的 free-window 模式 —— 主应用窗口
   * 走这条更稳，且不会触发 relaunch。
   */
  private toggle_fullscreen(): void {
    const ctx: common.Context | null = this.appContext;
    if (ctx === null) {
      this.settingsStatus = '全屏预览失败：拿不到应用上下文';
      return;
    }
    const target: boolean = !this.fullscreenOn;
    const bars: Array<'status' | 'navigation'> = target ? [] : ['status', 'navigation'];
    window.getLastWindow(ctx)
      .then((win: window.Window): Promise<void> => {
        return win.setWindowLayoutFullScreen(target);
      })
      .then((): Promise<window.Window> => {
        return window.getLastWindow(ctx);
      })
      .then((win: window.Window): Promise<void> => {
        return win.setWindowSystemBarEnable(bars);
      })
      .then((): void => {
        this.fullscreenOn = target;
        this.settingsStatus = target ? '已进入全屏预览（再次点击退出）' : '已退出全屏预览';
      })
      .catch((error: BusinessError): void => {
        this.settingsStatus = `全屏预览失败：${error.code} ${error.message}`;
      });
  }

  /**
   * 打开画面调节子窗口（原版 MoreImageSettingsCommand）。
   *
   * 传**当前生效值**而不是默认值：否则窗口里的滑杆会和画面实际状态对不上，
   * 用户一按「应用」画面就跳变。
   */
  private open_image_settings_window(): void {
    const a: number[] = this.appliedAdjustments;
    this.launch_subwindow((ctx: common.Context): void => {
      open_image_settings(ctx, {
        brightness: a[0] * 100, contrast: a[1] * 100,
        saturation: a[2] * 100, gamma: a[3] * 100,
      });
    });
  }

  /** 原版 MirroringPanel 五个 ToolButton 的 Click 处理。 */
  run_tool_action(action: string): void {
    if (action === 'image') {
      // 原版 MoreImageSettingsCommand → 画面调节子窗口。
      // 这里此前写的是「鸿蒙版待接入 GLES 色彩矩阵」——过时文案：色彩矩阵早已落地
      // （OhosPreviewRenderer 的 brightness/contrast/saturation/gamma 四路 uniform），
      // 子窗口也是现成的。已改为真的打开它。
      this.open_image_settings_window();
    } else if (action === 'refresh') {
      // 原版 OnRefreshPreviewClick。
      // 此前这里只写一句「预览渲染器已刷新」——不论渲染器死活都报成功，是假成功。
      // 现在真调一次 ABI，并把它的真实结果（含"尚未挂载 surface"）如实显示。
      const result: number = forcePreviewRefresh();
      this.settingsStatus = result === 0
        ? t_key('PreviewRefreshed')                              // Strings: PreviewRefreshed
        : `刷新预览失败：${lastError()}`;
    } else if (action === 'window') {
      // 独立窗口（投屏面板里的那个 ToolButton）。
      // 它现在与「刷新画面」同一个口径：需要真有画面才有意义（上游
      // CanUseVisualPreviewTools），而不是"未实现"那个假门槛。
      if (this.standaloneOpen) {
        this.focus_standalone_window();
      } else {
        this.open_standalone_window();
      }
    } else if (action === 'media') {
      // 录制与推流：录制已走官方 AVScreenCaptureRecorder，统一打开「输出设置」窗口操作
      this.launch_subwindow((ctx: common.Context): void => {
        open_media_output_settings(ctx, false);
      });
    } else if (action === 'window_style') {
      // 独立窗口风格（透明度 + 悬停变不透明）。仅在独立窗口已开时才有意义——
      // 它只改那个窗口的观感，没窗口可改时按钮置灰（见 mirroring_panel 的 usable）。
      // 子窗口挂在主窗口上（open_window_style 走 SubWindowHost，与本站其它子窗口同律），
      // 写进 AppStorage 的偏好由独立 Ability 的窗口 @Watch 实时套用。
      open_window_style(this.appContext as common.UIAbilityContext);
    } else if (action === 'screenshot') {
      // 截图（原版 ScreenshotCommand）。可用性由按钮的 usable 决定（需真有画面）。
      this.capture_screenshot();
    } else if (action === 'fullscreen') {
      // 全屏预览（原版 FullscreenCommand）。
      this.toggle_fullscreen();
    } else {
      this.show_not_implemented(action);
    }
  }

@Builder
  mirroring_panel() {
    Column() {
      Row() {
        Text(t_key('NavMirroring'))
          .fontSize(14)
          .fontWeight(600)
          .fontColor(this.themePalette().TEXT)
          .layoutWeight(1)
        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'Dismiss20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.showMirroringPanel = false; })
      }
      .width('100%')

      if (!this.hideInterfaceDescriptions) {
        Text(t_key('ProjectionSettingsDescription'))
          .fontSize(12)
          .fontColor(this.themePalette().MUTED_TEXT)
          .width('100%')
          .margin({ top: 4, bottom: 14 })
      }

      Scroll() {
        Column() {
          ToolPanelButton({
            btnLabel: t_key('WirelessControlLabel'), iconName: 'Wifi120', usable: true,
            on_action: (): void => { this.toggle_mirror_control(); },
            on_blocked: (): void => { this.block_action('wireless_control'); },
          })
          ToolPanelButton({
            btnLabel: t_key('WiredControlLabel'), iconName: 'UsbPlug24', usable: true,
            on_action: (): void => { this.toggle_mirror_control(); },
            on_blocked: (): void => { this.block_action('usb_control'); },
          })
          ToolPanelButton({
            btnLabel: t_key('BluetoothControlLabel'), iconName: 'Cursor20', usable: true,
            on_action: (): void => { this.toggle_bluetooth_control(); },
            on_blocked: (): void => { this.block_action('bluetooth'); },
          })

          Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 6, right: 6, top: 6, bottom: 10 })

          ToolPanelButton({
            btnLabel: t_key('MediaOutputButton'), iconName: 'VideoRecording20', usable: true,
            on_action: (): void => { this.run_quick_action('media'); },
            on_blocked: (): void => { this.block_action('media'); },
          })
          ToolPanelButton({
            btnLabel: t_key('IndependentWindowImageSettings'), iconName: 'ImageEdit20', usable: true,
            on_action: (): void => { this.run_tool_action('image'); },
            on_blocked: (): void => { this.block_action('image'); },
          })
          ToolPanelButton({
            btnLabel: this.standaloneOpen ? t_key('ReturnToMainPreview') : t_key('SeparateWindow'), iconName: 'WindowNew20',
            usable: this.standaloneOpen || this.can_use_visual_tools(),
            on_action: (): void => { this.run_tool_action('window'); },
            on_blocked: (): void => { this.block_action('window'); },
          })

          Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 6, right: 6, top: 6, bottom: 10 })

          ToolPanelButton({
            btnLabel: t_key('Screenshot'), iconName: 'Screenshot20',
            usable: this.can_use_visual_tools() && !this.standaloneOpen,
            on_action: (): void => { this.run_tool_action('screenshot'); },
            on_blocked: (): void => { this.block_action('screenshot'); },
          })
          ToolPanelButton({
            btnLabel: t_key('CopyScreenText'), iconName: 'Copy20',
            usable: this.can_use_visual_tools(),
            on_action: (): void => { this.missing_backend(t_key('CopyScreenText')); },
            on_blocked: (): void => { this.block_action('copy_text'); },
          })
          ToolPanelButton({
            btnLabel: t_key('RefreshFrame'), iconName: 'ArrowClockwise20',
            usable: this.can_use_visual_tools(),
            on_action: (): void => { this.run_tool_action('refresh'); },
            on_blocked: (): void => { this.block_action('refresh'); },
          })
          ToolPanelButton({
            btnLabel: t_key('PreviewFilesSend'), iconName: 'FolderOpen20',
            usable: this.can_use_visual_tools(),
            on_action: (): void => { this.send_files_to_device_flow(); },
            on_blocked: (): void => { this.block_action('send_files'); },
          })
          ToolPanelButton({
            btnLabel: t_key('FullScreenPreview'), iconName: 'FullScreenMaximize20',
            usable: this.can_use_visual_tools() && !this.standaloneOpen,
            on_action: (): void => { this.run_tool_action('fullscreen'); },
            on_blocked: (): void => { this.block_action('fullscreen'); },
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .margin({ top: 4 })
      .scrollBar(BarState.Auto)
      .align(Alignment.Top)
    }
    .width(DEVICE_PANEL_WIDTH)
    .height('100%')
    .padding(16)
    .backgroundColor(this.themePalette().CONTROL_FILL)
    .borderRadius(16)
    .border({ width: 1, color: this.themePalette().BORDER_SOFT })
  }

  @Builder
  left_panel() {
    // 原版 LeftPanelHost 固定 Width=300，内部 DevicePanel / MirroringPanel 互斥
    // （各自的 Visibility 由导航切换）。
    // ★ 调用点（build 的 MainContentGrid）只在**两个面板有一个开着时**才渲染本列：
    //   两个都收起时，连容器带间隔一并撤掉，中间画面区自动占满。上游亦然 ——
    //   LeftPanelHost 关闭时 Width=0 + Visibility=Collapsed、LeftGapColumn.Width=0。
    //   （此前这里写着"两个都收起时仍占位、与原版一致"，那是错的，已按上游改正。）
    Column() {
      if (this.showDevicePanel) {
        this.device_panel()
      } else if (this.showMirroringPanel) {
        this.mirroring_panel()
      }
    }
    .width(DEVICE_PANEL_WIDTH)
    .height('100%')
  }

  // ═══════════════════════════ CenterPanel ═══════════════════════════

  /** 原版 PreviewQuickActions 六个按钮的行为。 */
  run_quick_action(action: string): void {
    if (action === 'image') {
      // 已实现（同 run_tool_action 的说明）。
      this.open_image_settings_window();
    } else if (action === 'media') {
      this.launch_subwindow((ctx: common.Context): void => {
        open_media_output_settings(ctx, false);
      });
    } else if (action === 'bluetooth') {
      this.toggle_bluetooth_control();
    } else if (action === 'window') {
      // 独立预览窗口（上游 PreviewQuickActions 里的独立窗口按钮）。
      // 已经开着就只把它前置（上游同 UDID 再点不重开，而是 Activate()；
      // SubWindowHost.open 对已存在的窗口也只做 showWindow —— 同一个语义）。
      if (this.standaloneOpen) {
        this.focus_standalone_window();
      } else {
        this.open_standalone_window();
      }
    } else if (action === 'screenshot') {
      this.capture_screenshot();
    } else if (action === 'fullscreen') {
      this.toggle_fullscreen();
    } else {
      this.show_not_implemented(action);
    }
  }

  /**
   * 把已经开着的独立窗口前置（对应上游对已存在窗口的 Activate()）。
   *
   * ★ 独立窗口现在是**独立 UIAbility**，主窗口拿不到它的 Window 对象 ——
   *   `window.findWindow` 只认我们自己 createSubWindowWithOptions 过的子窗名，
   *   而独立 Ability 的窗口名不在这里面。
   *   改成**再 startAbility 一次**：那个 Ability 是 launchType=singleton，
   *   重复拉起不会新开实例，而是走它的 onNewWant，由它把自己的窗口置前。
   */
  private focus_standalone_window(): void {
    const ctx: common.Context | null = this.appContext;
    if (ctx === null) {
      return;
    }
    try {
      const abilityCtx: common.UIAbilityContext = ctx as common.UIAbilityContext;
      abilityCtx.startAbility({
        bundleName: abilityCtx.abilityInfo.bundleName,
        abilityName: STANDALONE_ABILITY,
      }).catch((error: BusinessError): void => {
        console.warn('iPhoneMirror focus standalone preview failed:', error.message);
      });
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror focus standalone preview failed:', failure.message);
    }
  }

  /**
   * 蓝牙反向控制的开关（原版 BluetoothControlLabel 那个按钮）。
   *
   * 上游有三个并列入口 ——「无线控制 / 有线控制 / 蓝牙控制」—— 对应三条**完全
   * 不同**的技术通道。鸿蒙版只做蓝牙这条，理由是可验证的：
   *
   *   · 蓝牙 = 标准 BLE HID 外设（HOGP）：鸿蒙 API 齐备，
   *     `ble.createGattServer()` + `ble.startAdvertising()` 就能复刻上游的
   *     WinRT `GattServiceProvider`；
   *   · 有线 / 无线 = 上游靠**外部 Python 桥**（iPhoneMirror/tools/
   *     usb_touch_bridge.py，2182 行，走 pymobiledevice3 的 CoreDevice /
   *     RemoteServiceDiscovery / UniversalHID）。它要求先完成 usbmux 会话、
   *     lockdownd 的 `Pair`、再挂载 Apple 的开发者磁盘镜像 —— 在鸿蒙上等于把
   *     整条 Apple 私有链路从 USB 端点重写一遍，不是本轮能交付的东西。
   *
   * 所以按钮只承诺蓝牙这条，不做"三个都能用"的假象。
   */
  private toggle_bluetooth_control(): void {
    try {
      const hid = BluetoothHidPeripheral.shared();
      if (this.bluetoothOn || hid.isAdvertising()) {
        hid.stop();
        ReverseControlInput.shared().setEnabled(false);
        // ★ 记下"这是用户显式停的"。没有这一笔，鼠标一移回画面就会自动
        //   重新广播 —— 那个停止按钮在用户看来就是坏的。
        this.set_reverse_disabled(true);
        this.bluetoothOn = false;
        this.bluetoothControlText = reverse_label('未启用');
        this.bluetoothStatus = '';
        this.settingsStatus = '蓝牙反向控制已停止（再点一下恢复；恢复后鼠标移到画面上即可操控）';
        // 上游关掉反控时会顺手关掉提示窗口（MainViewModel.cs:1594/1699
        // BluetoothControlNoticeWindow.TryCloseActive()）。
        this.close_bluetooth_notice();
        return;
      }
      const ctx: common.Context | null = this.appContext;
      if (ctx === null) {
        this.bluetoothOn = false;
        this.settingsStatus = '开启蓝牙反向控制失败：拿不到应用上下文';
        return;
      }
      // ★ 必须走 start(ctx) 这条异步路：ACCESS_BLUETOOTH 是 **user_grant**，
      //   start() 内部会先调 requestPermissionsFromUser 弹系统授权框，拿到授权
      //   才去 createGattServer/addService。此前调的是同步版 start()，权限从未
      //   申请过，addService 立刻回 201 —— 界面上就是
      //   「注册 BLE HID 服务失败：201 BusinessError 201: Permission denied.」。
      // 用户主动开启 ⇒ 清掉"显式停用"标志，恢复成可自动启动的状态。
      this.set_reverse_disabled(false);
      this.bluetoothStarting = true;
      hid.start(ctx).then((started: boolean): void => {
        // 回调里一行都不能裸奔：抛异常就是未捕获异常 → 整个应用被结束。
        this.bluetoothStarting = false;
        this.after_bluetooth_start(started);
      }).catch((error: BusinessError): void => {
        this.bluetoothStarting = false;
        this.bluetoothOn = false;
        this.bluetoothControlText = reverse_label('未启用');
        this.settingsStatus = `开启蓝牙反向控制异常：${error.code} ${error.message}`;
      });
    } catch (error) {
      const failure = error as BusinessError;
      this.bluetoothOn = false;
      this.settingsStatus = `蓝牙反向控制异常：${failure.code} ${failure.message}`;
    }
  }

  /**
   * 自动启动蓝牙反控通道（鼠标第一次落到预览画面上时触发）。
   *
   * ── 为什么不再等用户点按钮 ──────────────────────────────────────────────
   * 诉求是"无感"：鼠标放到窗口上就能操控。而"能操控"的前提是通道已经在广播、
   * iPhone 已经连上 —— 把这一步留给用户，等于每次开机都要先找到设置面板点一下，
   * 那正是要取消掉的动作。
   *
   * ── 为什么是"惰性"而不是应用启动时就做 ─────────────────────────────────
   * 首次必然要弹一次蓝牙权限框（ACCESS_BLUETOOTH 是 user_grant，不申请的话
   * GATT 服务连注册都会被拒：201）。放在应用启动时，用户只要打开应用就会看到
   * 一个莫名其妙的权限框，哪怕他根本没打算用反控 —— 那是最典型的打扰。
   * 放到"鼠标第一次落到画面上"这一刻，申请时机与用户意图正好重合。
   * 成功之后外设会一直广播，此后每次悬停都是即时的。
   */
  private auto_start_bluetooth(): void {
    try {
      if (this.bluetoothStarting) {
        return;
      }
      const ctx: common.Context | null = this.appContext;
      if (ctx === null) {
        return;
      }
      const hid = BluetoothHidPeripheral.shared();
      this.bluetoothStarting = true;
      hid.start(ctx).then((started: boolean): void => {
        // Promise 回调里一行都不能裸奔：抛出去就是未捕获异常 → 应用被结束。
        this.bluetoothStarting = false;
        this.after_bluetooth_start(started, false);
      }).catch((error: BusinessError): void => {
        this.bluetoothStarting = false;
        this.settingsStatus = `蓝牙反向控制自动启动异常：${error.code} ${error.message}`;
      });
    } catch (error) {
      this.bluetoothStarting = false;
      console.warn('iPhoneMirror auto start bluetooth failed:', (error as BusinessError).message);
    }
  }

  /**
   * start(ctx) 的异步结果收尾（原同步分支原样搬过来）。
   *
   * 整段包 try/catch：它是 Promise 回调，抛出去会变成未捕获异常结束整个应用。
   *
   * @param interactive true = 用户主动点的按钮（失败/等待都要弹窗，符合上游
   *   ShowFailure / ShowWaiting 的行为）；false = 悬停触发的自动启动，只写状态行
   *   不弹窗 —— 用户只是把鼠标扫过画面，不该被两个窗口拦住。
   */
  private after_bluetooth_start(started: boolean, interactive: boolean = true): void {
    try {
      const hid = BluetoothHidPeripheral.shared();
      if (!started) {
        // 失败必须原样报出来。最常见的是 201（蓝牙权限被拒）与 801（设备不支持
        // BLE 外设角色）—— 两者处置完全不同，含糊成"开启失败"等于让用户白试。
        this.bluetoothOn = false;
        this.bluetoothControlText = reverse_label('未启用');
        this.refresh_bluetooth_status();
        this.settingsStatus = `开启蓝牙反向控制失败：${hid.errorText()}`;
        // 上游 ShowFailure(owner, error.Message)：把确切原因摆到用户面前。
        // 自动启动时不弹窗（用户没提出请求），但状态行照样写死原因 —— 不静默。
        const ctx: common.Context | null = this.appContext;
        if (ctx !== null && interactive) {
          open_bluetooth_control_failure(ctx, hid.errorText());
        }
        return;
      }
      ReverseControlInput.shared().setEnabled(true);
      ReverseControlInput.shared().setSensitivity(this.bluetoothSensitivity);
      this.bluetoothOn = true;
      this.refresh_bluetooth_status();
      // ★ 启动成功不等于没问题：回读不到 GATT 特征（getService/getServices 是
      //   @since 22 的接口，低版本设备上不存在）时必须把"校验不了"说出来，
      //   否则用户遇到"iPhone 连上却没反应"时会以为功能正常。
      // ★ 也不等于可用：这条状态行是"开启成功"的措辞，但反控本身仍在实现阶段，
      //   所以措辞里带上（实验·开发中），别让"已开启"独占整句话的意思。
      const hidWarning: string = hid.warningText();
      this.settingsStatus = hidWarning.length > 0
        ? `蓝牙反向控制已开启（实验·开发中），但有隐患：${hidWarning}`
        : '蓝牙反向控制已开启（实验·开发中，不保证可用）：请在 iPhone 上打开「设置 → 辅助功能 → 触控 → 辅助触控」，再连接这台电脑';
      // 上游 ShowWaiting(owner, suggestedDeviceName)（MainViewModel.cs:1413）：
      // 开广播之后弹「等待连接」提示，连上时它会自己切成「已连接」并倒计时关闭。
      const waitCtx: common.Context | null = this.appContext;
      if (waitCtx !== null && interactive) {
        open_bluetooth_control_waiting(waitCtx, this.selectedName);
      }
      this.lastBluetoothConnected = false;
    } catch (error) {
      const failure = error as BusinessError;
      this.bluetoothOn = false;
      this.settingsStatus = `蓝牙反向控制异常：${failure.code} ${failure.message}`;
    }
  }

  /** 关掉蓝牙反控提示窗口（上游 TryCloseActive）。 */
  private close_bluetooth_notice(): void {
    try {
      SubWindowHost.close(BLUETOOTH_NOTICE_WINDOW);
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror close bluetooth notice failed:', failure.message);
    }
  }

  /**
   * 本地系统指针的可见性（每轮 poll_status 重算一次）。
   *
   * ── 为什么要藏 ──────────────────────────────────────────────────────────
   * 接管期间屏幕上若同时存在两个指针（本地的 + iPhone 画面里的），用户根本
   * 不知道该看哪个、该信哪个。参考实现都藏本地那个：macOS 的「iPhone 镜像」
   * 如此，上游 Windows 版也如此（Strings.zh-CN「反向控制期间 Windows 光标会
   * 隐藏」，MainViewModel.cs 同一段逻辑）。
   *
   * ── 为什么要"每轮重算"而不是"进入时藏、离开时显" ────────────────────────
   * 后者只要漏掉任意一条退出路径（异常、窗口被别处销毁、通道被设备绑定器
   * 停掉、回调没跑到），指针就永久停在隐藏态 —— 那是用户连电脑都用不下去的
   * 状态，比功能不可用严重得多。这里每轮拿真实接管态重算，任何意外都会在
   * 下一次轮询（500ms）内自动纠正。
   */
  private apply_pointer_visibility(): void {
    if (this.pointerHideUnsupported) {
      return;
    }
    try {
      // ★ 偏好位关着 ⇒ shouldHide 恒为 false ⇒ 顺带把"上一轮藏起来的"恢复
      //   回来（下面那句 setPointerVisibleSync 会在状态不一致时真去调一次）。
      //   所以这里**不能**因为偏好关就早退 —— 早退就等于放弃自愈。
      const wantHide: boolean = AppStorage.get<boolean>(HIDE_POINTER_ON_TAKEOVER_KEY)
        ?? this.hidePointerOnTakeover;
      const shouldHide: boolean = wantHide && ReverseControlInput.shared().isTakingOver();
      if (shouldHide === this.pointerHidden) {
        return;
      }
      pointer.setPointerVisibleSync(!shouldHide);
      this.pointerHidden = shouldHide;
    } catch (error) {
      const failure = error as BusinessError;
      // 藏指针只是锦上添花：拿不到就干脆不要这个特性，绝不能让一行可选的
      // 装饰把整个应用拖垮（能力不支持的设备上这个接口会直接抛）。
      this.pointerHideUnsupported = true;
      this.pointerHidden = false;
      console.warn('iPhoneMirror pointer visibility failed:', failure.message);
    }
  }

  /** 强制恢复本地指针（退出/销毁路径上的兜底，不依赖接管态是否已经复位）。 */
  private restore_pointer_visibility(): void {
    if (this.pointerHideUnsupported || !this.pointerHidden) {
      return;
    }
    try {
      pointer.setPointerVisibleSync(true);
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror restore pointer failed:', failure.message);
    }
    this.pointerHidden = false;
  }

  /** 写「用户是否显式停用了反向控制」这个跨窗口标志（见 WindowServices 的说明）。 */
  private set_reverse_disabled(disabled: boolean): void {
    try {
      AppStorage.setOrCreate<boolean>(REVERSE_CONTROL_DISABLED_KEY, disabled);
    } catch (error) {
      console.warn('iPhoneMirror reverse-disabled flag write failed:',
        (error as BusinessError).message);
    }
  }

  /**
   * 读该标志。读不到一律按"没被停用"处理 —— 默认值是"可以自动启动"，
   * 这与"无感"的取向一致：只有用户明确说过不要，才不自动。
   */
  private reverse_disabled(): boolean {
    try {
      const flag: boolean | undefined = AppStorage.get<boolean>(REVERSE_CONTROL_DISABLED_KEY);
      return flag === true;
    } catch (error) {
      return false;
    }
  }

  /**
   * 预览区此刻是否**真的有画面**可操控。
   *
   * 两条判据都要算，缺一不可：USB 采集走 is_streaming()，而无线镜像**完全不
   * 经过**采集状态机（见 airplay_mirroring 的注释）—— 只读前者的结果是
   * "AirPlay 投屏时永远接管不了"。
   *
   * 这个判断不能省：没有画面时接管等于把鼠标吸走、却指着"等待设备"那张占位图
   * 操作，用户看到的现象就是"鼠标突然失灵了"。
   */
  private has_preview_picture(): boolean {
    return this.is_streaming() || this.airplay_mirroring();
  }

  /**
   * 指针进入/离开预览画面 → 进入/退出接管。
   *
   * 这就是"无感"的开关：没有按钮，没有"先点一下画面"，鼠标放到画面上就操控。
   * 是否真的接管由 setTakeover 判定（通道没就绪时它会拒绝并返回 false），
   * 所以"iPhone 还没连上"时鼠标照常是普通鼠标，不会掉进
   * 「鼠标不动了、但手机也没反应」那种最糟的中间态。
   *
   * ★ 接管成立就**要键盘焦点**（见下面 focus_preview_input 的调用）。早先的写法是
   *   "不在这里抢焦点、让用户先点一下画面"，理由是不想夺走用户在别处的键盘 ——
   *   那个理由在"接管已经成立"这一刻不成立：接管成立 = 指针确实在这块画面上、
   *   用户此刻就是要操控它，而键盘事件**只发给有焦点的节点**，不主动要焦点就等于
   *   键盘永久哑掉（现象与"通道没通"一模一样）。不再要求用户多点一下。
   */
  private on_preview_hover(isHover: boolean): void {
    try {
      const input = ReverseControlInput.shared();
      if (isHover) {
        // 通道惰性启动（理由见 auto_start_bluetooth）：第一次悬停时把蓝牙权限
        // 与广播一并做掉，此后常驻，后续每次悬停都不再有任何前置动作。
        // 用户显式停用过则不自动启动 —— 否则那个停止按钮等于失灵。
        const hid = BluetoothHidPeripheral.shared();
        if (!hid.isAdvertising() && !this.bluetoothStarting && !this.reverse_disabled()) {
          this.auto_start_bluetooth();
        }
      }
      // 悬停状态一律登记，"此刻有没有画面"（等待设备 / 已挪到独立窗口）由
      // poll_status 每轮单独报（见 setPictureAvailable）—— 那件事随时会变，
      // 在这里判一次就会出现"鼠标停在画面上不动、画面来了却不接管"
      // （那一次 hover 早就过去了，只能靠移开再移回来重生效，很反直觉）。
      input.setHoverSource('main', isHover);
      input.refreshChannel();
      // 走同一条自愈路径，让指针状态立刻跟上，不必等下一次轮询。
      this.apply_pointer_visibility();
      if (isHover && input.isTakingOver()) {
        // ★ 接管成功就把键盘焦点要过来。
        //   键盘事件只发给**有焦点**的节点，原先靠"点一下画面"来拿焦点；但点击
        //   能否落到那一层取决于命中测试是否把透明承接层当鼠标目标，一旦不算，
        //   用户就永远拿不到焦点、键盘全哑。而"接管已经成立"本身就说明指针确实
        //   在画面上、用户就是想操控它 —— 此刻要焦点与"移上去就接管"是同一件事，
        //   不该再要求用户多点一下。
        this.focus_preview_input();
      }
      if (isHover && !input.isTakingOver() && input.isEnabled()) {
        // 悬停但没接管成功 = 通道在、iPhone 没连上。必须说出来 ——
        // 否则用户只看到"鼠标放上去没反应"，无从判断是坏了还是没连。
        this.bluetoothStatus = '等待 iPhone 连接后才能操控：请在 iPhone 上打开'
          + '「设置 → 辅助功能 → 触控 → 辅助触控」，再与本机蓝牙配对。';
      }
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror preview hover failed:', failure.message);
    }
  }

  /** 每轮 poll_status 刷新蓝牙反控状态与计数（打开时才显示详细行）。 */
  private refresh_bluetooth_status(): void {
    try {
      const hid = BluetoothHidPeripheral.shared();
      const input = ReverseControlInput.shared();
      const connected: boolean = hid.isConnected();
      // ★ 必须每轮从外设回读开关状态，不能用「本窗口点过按钮」推出来的值：
      //   外设是单例，设备绑定器窗口的蓝牙配网流程（原版 ConnectBluetoothClick 的
      //   StartBluetoothPeripheralForConfigurationAsync / Stop...Async）启停的是
      //   **同一个**外设（上游也是同一个 _bluetoothControl）。不回读的话，那边一停，
      //   这里的按钮会一直停在「停止蓝牙反向控制」，而实际上什么都没在广播。
      const advertising: boolean = hid.isAdvertising();
      if (this.bluetoothOn && !advertising) {
        // 被别处停掉了：输入路由也得跟着停，否则还在往一个不存在的连接里塞事件。
        ReverseControlInput.shared().setEnabled(false);
      }
      this.bluetoothOn = advertising;
      // 「刚连上」的跃迁 → 上游 ShowConnected（MainViewModel.cs:1746）。
      // 提示窗口是复用同一个窗口改状态的（@StorageLink），所以这里只需触发一次。
      if (connected && !this.lastBluetoothConnected) {
        const ctx: common.Context | null = this.appContext;
        if (ctx !== null && hid.isAdvertising()) {
          open_bluetooth_control_connected(ctx);
        }
      }
      this.lastBluetoothConnected = connected;
      if (connected) {
        this.bluetoothControlText = reverse_label('已连接');
      } else if (hid.isAdvertising()) {
        // ★ 只如实报"GATT 服务在广播"，不暗含"能用" —— 见 reverse_label()。
        this.bluetoothControlText = reverse_label('已广播');
      } else {
        this.bluetoothControlText = reverse_label('未启用');
      }
      if (hid.isAdvertising() || hid.isConnected()) {
        const d = hid.diag();
        const r = input.diag();
        // 布局文本每轮同步（只在真的变了才写 @State —— 每 500ms 无脑赋值会让
        // 整棵子树白刷一遍）。
        const layoutText: string = hid.layoutText();
        if (layoutText !== this.hidLayoutText) {
          this.hidLayoutText = layoutText;
        }
        // 「特征 N」这一项必须带上它的可信度：回读不可用时那个 0 是"没查到"，
        // 不是"没注册"。不加这一笔，界面就在用一个坏探针的读数骗人。
        // 另外把**回读法**一并报出来：>1 次 = 首次回读是空的、靠沉降才对上
        // （证明 addService 之后确实有"服务还查不到"的窗口，而不是服务没注册）。
        const settleNote: string = d.readbackAttempts > 1
          ? `(沉降${d.readbackAttempts}次)`
          : '';
        const charNote: string = d.readbackAvailable !== 0
          ? `特征${d.serviceChars}/${d.expectedChars}${settleNote}`
          : `特征未知(回读不可用：${d.readbackError})`;
        this.bluetoothStatus = hid.statusText() +
          // 布局要一并报出来：它是"投递落点可不可控"的直接前提，切换布局后
          // 用户回报读数时必须带上这一项，否则无法判断到底试的是哪一套。
          ` · 布局${hid.layoutText()}` +
          ` · ${charNote}` +
          ` · 报表 鼠${d.mouseReports}/键${d.keyboardReports}` +
          // 协议模式：iOS 在订阅前会写 1（Report Protocol）。它是"iOS 认下了这台
          // 设备是 HID"的握手证据 —— 只有为 1，后面的报表才有被解析的前提；
          // 若恒为 0，说明 iOS 根本没走 HID 握手，那时再怎么发都不会有反应。
          ` · 协议${d.protocolMode}` +
          // ★★ 主机侧账本（2026-09-24）：这三项是"iPhone 上到底有没有指针"的分水岭。
          //   读0 ⇒ 主机连上了却什么都没读（配对/加密/广播内容的问题，不是服务内容）；
          //   读N 订0 ⇒ 主机读到了 Report Map 却不订阅 Report 特征（描述符/加密）；
          //   订阅1 之后，才轮得到"报表投递落点"那一类问题。
          ` · 主机 读${d.hostReads} 写${d.hostWrites} 订阅${d.subscribed}` +
          (d.hostReadTally !== '' ? `(${d.hostReadTally})` : '') +
          // 应答失败数必须可见：它 >0 时"主机没来"这个结论是**不可信**的 ——
          // 我们可能收到了请求但没能回话（对端照样超时）。
          (d.respondFailures > 0 ? ` · 应答失败${d.respondFailures}` : '') +
          // 已配对台数 / 当前客户端是否命中：iOS 对 HID 要求加密链路，
          // 而鸿蒙声明不了"要求加密"，所以绑定与否只能靠这一项观察。
          (d.pairedCount >= 0 ? ` · 已配对${d.pairedCount}台${d.pairedHit !== 0 ? '(命中)' : ''}` : '') +
          (d.readbackDescUuids !== '' ? ` · 描述符${d.readbackDescUuids}` : '') +
          (d.lastHostEvent !== '' ? ` · 最近主机动作${d.lastHostEvent}` : '') +
          // 接管态：这是用户判断"鼠标放上去到底生效没有"的唯一凭据。
          (r.takeover !== 0 ? ' · ★操控中' : '') +
          (r.takeovers > 0 ? ` · 接管${r.takeovers}次` : '') +
          // rawΔ = 最近一次鼠标硬件原始计数。它就是校准灵敏度滑杆的依据：
          // 记下"在画面上横划一个来回"时这个值的累计量，再对照 iPhone 侧
          // 光标走过的距离，该调大还是调小就一目了然。
          (r.rawEvents > 0 ? ` · rawΔ ${r.rawDx},${r.rawDy}` : '') +
          // ★ 「收到多少次移动」必须与 rawΔ 分开报：rawΔ 恒为 0 时既可能是鼠标
          //   没动，也可能是事件根本没递到承接层。两者处置完全不同，混成一个
          //   读数就会把"事件层断了"看成"用户没动鼠标"。接管中而这一项为 0，
          //   就是"事件没到"的直接证据。
          (r.takeover !== 0 ? ` · 移动${r.moveEvents}` : '') +
          (r.rawUsable === 0 ? ' · 原始位移不可用(已改差分)' : '') +
          // 整条链路都走降级路径时要能一眼看出来：那说明这台设备的
          // MouseEvent 不带 rawDelta，手感上的已知缺陷（边缘卡住）都会出现。
          (r.rawFallbacks > 0 ? ` · 降级(无rawΔ)${r.rawFallbacks}次` : '') +
          // 换算基准缺失 ⇒ 差分路径一步都算不出来（与"落在黑边"是两回事）
          (r.sizeMissingDrops > 0 ? ` · 缺尺寸${r.sizeMissingDrops}` : '') +
          // 兜底承接路径被用到的次数（>0 说明主路径确实收不到事件）
          (r.dedupDrops > 0 ? ` · 去重${r.dedupDrops}` : '') +
          (d.connectCount > 0 ? ` · 连接${d.connectCount}/断开${d.disconnectCount}` : '') +
          (d.mouseDropped > 0 ? ` · 未连接丢弃${d.mouseDropped}` : '') +
          (d.notifyFailures > 0 ? ` · 发送失败${d.notifyFailures}` : '') +
          (d.notifyTimeouts > 0 ? ` · 超时${d.notifyTimeouts}` : '') +
          (r.blackBarDrops > 0 ? ` · 黑边丢弃${r.blackBarDrops}` : '') +
          (d.lastNotifyError !== '' ? ` · ${d.lastNotifyError}` : '');
        // 隐患（回读不可用 / 注册不全）要一直挂在状态里，而不是只在点击那一瞬。
        if (d.lastWarning !== '') {
          this.bluetoothStatus = `${this.bluetoothStatus} · 隐患：${d.lastWarning}`;
        }
        // rawDelta 的判定结论（含依据）也要一直挂着：它是"手感为什么不对"的答案。
        if (r.rawNote !== '') {
          this.bluetoothStatus = `${this.bluetoothStatus} · ${r.rawNote}`;
        }
      } else if (hid.errorText() !== '') {
        // 起不来的原因必须一直挂着，直到下次成功为止（不能只在点击那一瞬显示）
        this.bluetoothStatus = `蓝牙反控错误：${hid.errorText()}`;
        this.reverseShortDiag = `⚠ ${hid.errorText()}`;
      } else {
        this.bluetoothStatus = '';
        this.reverseShortDiag = '';
      }
      // ★ 短摘要：把"主机 读N 写N 订阅S + 配对命中W + 应答失败X"抽出来单
      //   独一行展示。这一行是"iPhone 端配对/订阅 vs 投递问题"的分水岭，
      //   用户一进来就该看见，不用去读 200 字的长串。
      if (hid.isAdvertising() || hid.isConnected()) {
        const dd = hid.diag();
        const shortDiag: string =
          // ★ 前缀带成熟度：这一行是"链路走到哪一步了"的读数，不是"能用"的读数。
          //   不写这一笔，`订阅1` 会被当成功劳簿上的勾。
          `反控（实验·开发中） · 主机 读${dd.hostReads} 写${dd.hostWrites} 订阅${dd.subscribed}`
          + (dd.respondFailures > 0 ? ` 应答失败${dd.respondFailures}` : '')
          + (dd.pairedCount >= 0
            ? ` · 已配对${dd.pairedCount}台${dd.pairedHit !== 0 ? '(命中)' : ''}`
            : '');
        if (shortDiag !== this.reverseShortDiag) {
          this.reverseShortDiag = shortDiag;
        }
      }
    } catch (error) {
      const failure = error as BusinessError;
      this.bluetoothStatus = `蓝牙反控状态读取异常：${failure.message}`;
    }
  }

  /**
   * 切换 HID 布局（单 Report 特征 ⇄ 5 个 Report 特征）。
   *
   * 为什么需要这个入口（见 BluetoothHidPeripheral 文件头的「HID 布局模式」）：
   * 鸿蒙的 `notifyCharacteristicChanged` 只能给 `(serviceUuid, characteristicUuid)`，
   * 没有描述符、没有特征句柄 —— 而 HOGP 的标准布局是 5 个共用 0x2A4D 的 Report
   * 特征，通知落到哪一个由协议栈决定。单特征布局（默认）是唯一让投递确定的走法。
   * 留这个开关，是为了让"到底是布局问题、还是别的问题"能靠**一次切换**直接判定，
   * 而不是继续猜。
   *
   * 代价必须说出来：切换要重建 GATT 服务 ⇒ iPhone 会断开一次，需要重新连接。
   */
  private async switch_hid_layout(): Promise<void> {
    if (this.hidLayoutSwitching) {
      return;
    }
    this.hidLayoutSwitching = true;
    try {
      const hid = BluetoothHidPeripheral.shared();
      const next: number = hid.layoutMode() === HID_LAYOUT_SINGLE
        ? HID_LAYOUT_MULTI
        : HID_LAYOUT_SINGLE;
      const restarted: boolean = await hid.setLayoutMode(next);
      this.hidLayoutText = hid.layoutText();
      if (restarted) {
        this.settingsStatus = `已切到「${hid.layoutText()}」布局并重新广播：`
          + 'iPhone 会断开一次，请在手机上重新连接后再把鼠标移到画面上试';
      } else {
        // 没重启成功（多半是没存到上下文，或 addService/广播又失败）——
        // 如实报出原因，并告诉用户下一步该做什么。
        this.settingsStatus = `已切到「${hid.layoutText()}」布局，但没能自动重启：`
          + `${hid.errorText() !== '' ? hid.errorText() : '未知原因'}`
          + '（请在下面重新点「开启蓝牙反向控制」）';
      }
      this.refresh_bluetooth_status();
    } catch (error) {
      const failure = error as BusinessError;
      this.settingsStatus = `切换 HID 布局异常：${failure.code} ${failure.message}`;
    } finally {
      this.hidLayoutSwitching = false;
    }
  }

  /**
   * 把「反控诊断」整段写进剪贴板。
   *
   * 为什么必须有这个按钮：上一轮把读数放在条带上，结果一条反馈都没收到 —— 让用户
   * 在六个短句里找数字，不如让他**一次复制**发过来。诊断文本把"输入侧 / HID 侧"
   * 两段分开写，缺哪一段就直接指向哪一段的故障面。
   *
   * ⚠️ 用 `createPlainTextData` 而不是 `createData`：后者是 **@since 24**，本工程
   *    `compileSdkVersion` 是 **6.1.0(23)** ⇒ 用了会构建失败。前者虽标了
   *    deprecated since 9，但在 23 上是可用 API（开发者工具窗口一直这么用）。
   * ⚠️ `setData` 是 Promise，链上异常必须接住：按钮驱动，抛出去会结束整个应用。
   */
  private copy_diagnosis(): void {
    try {
      const text: string = ReverseControlInput.shared().diagnosisText();
      const data: pasteboard.PasteData = pasteboard.createPlainTextData(text);
      pasteboard.getSystemPasteboard().setData(data)
        .then((): void => {
          this.settingsStatus = '反控诊断已复制到剪贴板 —— 直接粘贴发我，就能定位缺哪一段';
        })
        .catch((error: BusinessError): void => {
          this.settingsStatus = `复制诊断失败：${error.code} ${error.message}`;
        });
    } catch (error) {
      const failure = error as BusinessError;
      this.settingsStatus = `复制诊断异常：${failure.code} ${failure.message}`;
    }
  }

  /**
   * 主动向已连接的 iPhone 发起配对（等价于 iPhone 侧"配对"的另一种走法）。
   *
   * 为什么值得做个按钮：iOS 对 HID 设备要求加密链路，而鸿蒙的 `GattProperties`
   * **没有"要求加密"这一项**（无法像上游 Windows 那样用 ReadProtectionLevel 逼
   * iOS 配对）⇒ 只能靠"用户在 iPhone 上配对"或"我们从这侧发起"。后者一次点击
   * 即可验证，失败也只会如实报出来。
   */
  private async pair_with_iphone(): Promise<void> {
    try {
      const message: string = await BluetoothHidPeripheral.shared().pair_client();
      this.settingsStatus = message;
      this.refresh_bluetooth_status();
    } catch (error) {
      const failure = error as BusinessError;
      this.settingsStatus = `发起配对异常：${failure.code} ${failure.message}`;
    }
  }

  /**
   * 把"当前画面尺寸"喂给反控的坐标换算。
   *
   * 为什么必须用渲染器实测的帧尺寸、而不是界面上写的分辨率：
   * 反控要算的是"鼠标在预览区里划过一段距离 ↔ iPhone 上光标走多远"，
   * 这个换算的基准是**实际出来的那一帧**有多大（旋转、缩放、AirPlay 自适应
   * 分辨率都会改变它）。渲染器的 lastFrameWidth/Height 是唯一的第一手数据。
   */
  private sync_reverse_control_source(): void {
    try {
      const input = ReverseControlInput.shared();
      if (!input.isEnabled()) {
        return;
      }
      const size: number[] = this.source_frame_size();
      if (size[0] > 0 && size[1] > 0) {
        input.setSourceSize(size[0], size[1]);
      }
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror reverse-control source sync failed:', failure.message);
    }
  }

  /**
   * 当前画面尺寸（渲染器实测的首帧/末帧），拿不到时返回 [0, 0]。
   *
   * 读取口径只此一处：反控的坐标换算与独立窗口的初始宽高比都用它。
   */
  private source_frame_size(): number[] {
    const status: AirPlayStatus | null = this.airplay;
    if (status === null || status === undefined) {
      return [0, 0];
    }
    const diag: PreviewRendererDiag = status.previewDiag;
    if (diag === null || diag === undefined) {
      return [0, 0];
    }
    if (diag.lastFrameWidth > 0 && diag.lastFrameHeight > 0) {
      return [diag.lastFrameWidth, diag.lastFrameHeight];
    }
    return [0, 0];
  }

  /**
   * 独立窗口要用的设备名 —— 上游 `device.DisplayName`
   * （MultiDevicePreviewManager.cs:152-153 用它拼窗口标题）。
   *
   * ★ 为什么要在两个来源之间合并：上游的 SelectedDevice 是统一设备模型，有线和
   *   无线是**同一个列表**里的条目；本移植的 USB 设备列表与 AirPlay 客户端是两套
   *   完全独立的状态，所以这里显式按优先级合一次：
   *     ① 选中了 USB 设备 → 用它（用户明确选的那个，标题就该是它）；
   *     ② 否则正在经 AirPlay 出画面 → 用 AirPlayStatus.name（对端报上来的设备名）；
   *     ③ 都没有 → 空串，等价于上游的 `device is null`，调用方据此拒绝开窗。
   *
   *   注意第 ② 条要求 `clients > 0`：接收端只是开着、没有 iPhone 连上来时，
   *   没有任何画面可搬，开一个空窗口出来才是假的。
   */
  private standalone_device_name(): string {
    if (this.has_device()) {
      return this.selectedName;
    }
    const ap: AirPlayStatus | null = this.airplay;
    if (ap !== null && ap.running !== 0 && ap.clients > 0 && ap.name.length > 0) {
      return ap.name;
    }
    return '';
  }

  /**
   * 当前该套用的显示轮廓（机型外形适配）—— 上游
   * `MultiDevicePreviewManager.cs:148` 的 `DeviceCornerProfileResolver.Resolve(...)`。
   *
   * 两个入参的口径：
   *   · ProductType 取选中 USB 设备的真值（`selectedModel`）。AirPlay 拿不到
   *     ProductType（那要 lockdown 信息），留空 → 走几何兜底，正是上游
   *     "未知新设备按画面比例保守回退"那条路。
   *   · 帧尺寸优先用渲染器**实测**值；拿不到才回退上游硬编码的 1206×2622，保证
   *     "未知机型"的结论与上游一致。口径集中在 resolve_corner_profile_for_frame。
   *
   * ★ `looks_like_product_type` 那一步不能省：界面上没选设备时 `selectedModel`
   *   是占位符 `'—'`，而"非空且不认识 ⇒ 直角"是上游的既定规则，直接传进去会把
   *   机型拟合整个吃掉。
   */
  private current_corner_profile(): DeviceCornerProfile {
    const productType: string = this.current_product_type();
    const size: number[] = this.source_frame_size();
    const profile: DeviceCornerProfile =
      resolve_corner_profile_for_frame(productType, size[0], size[1]);
    log_corner_profile(profile, productType);
    return profile;
  }

  /**
   * 当前设备的 ProductType —— 但**只在它真的长得像 ProductType 时**才返回。
   *
   * 见 current_corner_profile 的注释：`selectedModel` 在"没选设备"时是占位符
   * `'—'`，那个值不能当成机型标识用。
   */
  private current_product_type(): string {
    return looks_like_product_type(this.selectedModel) ? this.selectedModel : '';
  }

  // ═══════════════════ 独立预览窗口（上游 NativePreviewWindow） ═══════════════════

  /**
   * 打开独立预览窗口。
   *
   * 上游 MainWindow.xaml.cs:5014-5041（OpenPreviewWindowAsync 的设备分支）与
   * 这里逐条对应：
   *   ① 没有选中设备 → 直接返回（原版 `if (device is null) return;`）；
   *   ② **蓝牙反控开着就先关掉**（:5028-5029 DisableBluetoothControlAsync）——
   *      反控的输入只该由"当前真正持有画面的那个窗口"承接；
   *   ③ 开窗成功后主窗口预览让位（:5035 QueueMainPreviewHostSync）。
   *
   * ★ 关于 ①：上游的 `device` 是**统一设备模型** —— 有线与无线都在同一个列表里
   *   （:5031 `device.IsWireless ? "wireless" : "wired"`），所以 AirPlay 镜像时它
   *   照样有个 SelectedDevice。本移植的设备列表只装 USB 设备，AirPlay 客户端是另
   *   一套状态（AirPlayStatus），因此这里必须显式把无线那一路补上，否则
   *   「iPhone 正在无线镜像 + 点独立窗口」会被 ① 直接挡掉。判别交给
   *   standalone_device_name()：它为空才等于上游的 `device is null`。
   *
   * 差异：原版还允许"媒体投放"分支（:5018-5024），本移植没有媒体投放模式，
   * 所以只有设备这一条路（与 Index 的其余部分一致）。
   */
  private open_standalone_window(): void {
    const ctx: common.Context | null = this.appContext;
    if (ctx === null) {
      this.settingsStatus = '打开独立预览失败：拿不到应用上下文';
      return;
    }
    const deviceName: string = this.standalone_device_name();
    if (deviceName.length === 0) {
      this.settingsStatus = this.airplay_running()
        ? '请先等 iPhone 连上并开始镜像，再打开独立窗口'
        : '请先在设备列表里选择一个设备';
      return;
    }
    // ② ★ 与上游**不同**：这里**不关**蓝牙反控（上游 :5028-5029 是关的）。
    //   上游要关，是因为 Windows 版的反控输入由"当前持有画面的那个窗口"承接，
    //   换窗口就得把通道重建一次。鸿蒙这边不需要：两个窗口都常驻输入承接层，
    //   "谁在悬停"由 ReverseControlInput 按**来源**登记（setHoverSource('main'
    //   /'standalone')），"此刻有没有画面"另由 setPictureAvailable 单独报 ——
    //   窗口切换期间那次可能的误判已经被这两个量分掉了，通道本身没必要动。
    //   关掉的代价却很实在：要经历"停广播 → 关 GATT 服务 → 重新 addService →
    //   重新广播 → iPhone 重新连接"，**而独立窗口恰恰是用户要操控手机的那个
    //   窗口** —— 在进窗那一刻把反控停掉，等于让最该工作的场景从零重来。
    //   （2026-09-22 现场：独立窗口里指针能藏、却控制不了手机。）
    const size: number[] = this.source_frame_size();
    const profile: DeviceCornerProfile = this.current_corner_profile();
    try {
      // ★ 不再传 on_closed 回调：独立窗口已经是独立 Ability，跨 Ability 调主窗口的
      //   闭包没有保证。改成由 sync_standalone_state 轮询 STANDALONE_ALIVE_KEY，
      //   发现它没了就自己执行 on_standalone_closed() —— 收尾逻辑留在主窗口。
      open_standalone_preview(ctx, deviceName, size[0], size[1], profile);
      // 立刻让预览区让位；真正的开窗失败会由 WindowServices.standalone_preview_open
      // 在下一轮 poll 里复位（open_standalone_preview 的 catch 已经把它清掉了）。
      this.standaloneOpen = true;
      this.standaloneMissingTicks = 0;
      this.standaloneSeen = false;   // 新的一轮：等 findWindow 真的见过它再开始计缺失
      // 上游 PreviewWindowOpened 只有一句「已在独立窗口打开」；这里额外摊出外形
      // 拟合的判定结果 —— 轮廓是个"看着不对但说不清哪不对"的东西，不写出来
      // 用户就无从反馈（是 ProductType 没认出来，还是几何兜底判成了直角）。
      this.settingsStatus =
        `已打开独立预览窗口 · ${describe_corner_profile(profile, this.current_product_type())}`;
    } catch (error) {
      const failure = error as BusinessError;
      this.standaloneOpen = false;
      // Strings: PreviewWindowOpenFailedFormat「打开独立预览失败：{0}」
      this.settingsStatus = `打开独立预览失败：${failure.message}`;
    }
  }

  /** 关闭独立预览窗口（把画面接回主窗口）。 */
  private close_standalone_window(): void {
    // ★ 独立窗口现在是独立 Ability，主窗口没有它的 Window 对象可关。
    //   改成写一条"请关闭"的请求：独立窗口用 @StorageLink 响应式收到后自己
    //   terminateSelf()。它的 finish() 会把 STANDALONE_ALIVE_KEY 置 false，
    //   sync_standalone_state 下一轮就会把画面接回来。
    //
    //   为什么还要留 sync_standalone_state 那条兜底：如果独立窗口已经不在了
    //   （比如被系统回收），这条请求没人接，只能靠轮询发现。
    try {
      AppStorage.setOrCreate<boolean>(STANDALONE_CLOSE_REQUEST_KEY, true);
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror close standalone preview failed:', failure.message);
    }
  }

  /**
   * 独立窗口关闭后的收尾 —— 上游 MainWindow.xaml.cs:884-889
   * `OnIndependentPreviewClosed` 只做一件事：`QueueMainPreviewHostSync()`。
   *
   * ★ 这里**绝不能** stopCapture()：上游 MultiDevicePreviewManager.cs:198 写得很明白
   *   `if (_disposing || !started.Created) return;` —— **会话不是这个窗口建的，
   *   就不许停它**。本移植的会话永远归主窗口，所以关独立窗口只搬画面，不停投屏。
   */
  private on_standalone_closed(): void {
    this.standaloneOpen = false;
    this.standaloneMissingTicks = 0;
    this.standaloneSeen = false;
    // ★ 必须先清掉 attachedSurfaceId 再重挂，否则画面回不来。
    //
    //   原因：渲染器只有**一个** EGLSurface（OhosPreviewRenderer.cpp:575-589 在渲染
    //   线程里 destroy_gl() → create_gl(新 id)）。独立窗口开着的这段时间里，它挂的
    //   是**独立窗口**的 surface（StandalonePreviewWindow.on_surface_ready 调的
    //   attachPreview），而这里记的 attachedSurfaceId 仍是主窗口那个旧值 ——
    //   两者相等 ⇒ attach_main_preview() 判定"已经挂着了"直接 return，
    //   渲染器就一直对着一个已经销毁的 surface 画。表现：关掉独立窗口后
    //   主窗口预览一片黑，而且状态指标看起来"一切正常"。
    //   上游这里是无条件 QueueMainPreviewHostSync()，本移植用"清账再挂"对齐。
    // 兜底：窗口被系统直接销毁时不会走 StandalonePreviewWindow.finish()，
    // 渲染器上那个"为独立窗口算的"圆角就会留着，主窗口预览会一直顶着它。
    // 这里无条件清零一次（幂等，重复调用无副作用）。
    try {
      setPreviewCornerProfile(0, 2.0);
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror reset preview corners failed:', failure.message);
    }
    this.attachedSurfaceId = '';
    this.attach_main_preview();
    this.settingsStatus = '独立窗口已关闭，预览已接回主窗口';
  }

  /**
   * 每轮 poll 同步独立窗口的状态（放在所有早退之前，与蓝牙反控同理）。
   *
   * 两件事：
   *   ① 把 WindowServices.standalone_preview_open 镜像到界面状态；
   *   ② 消化投屏设置窗口「独立窗口」按钮的请求（出参总线）。
   */
  private sync_standalone_state(): void {
    const flag: boolean = WindowServices.standalone_preview_open;

    // ★ 独立窗口是独立 Ability，主窗口这边**没有它的 Window 对象**，
    //   所以"还在不在"只能读它自己维护的存活标志（AppStorage）。
    //   （子窗口时代这里用的是 window.findWindow(STANDALONE_WINDOW_NAME)，
    //    对独立 Ability 的窗口不适用 —— findWindow 只认我们自己建过的子窗名。）
    let exists: boolean = false;
    try {
      const alive: boolean | undefined = AppStorage.get<boolean>(STANDALONE_ALIVE_KEY);
      exists = alive === true;
    } catch (error) {
      exists = false;
    }

    // 「还开着」以**标志位**为准：标志位在窗口创建之前就置位了，若用窗口对象判定，
    // 开窗那一瞬间会被误判成"没开"，占位会闪一下。
    if (this.standaloneOpen !== flag) {
      this.standaloneOpen = flag;
      // 这里**不**注销 'main' 的悬停来源：画面在不在交给 poll_status 每轮的
      // setPictureAvailable('main', … && !standaloneOpen) 判定，更准确也更稳 ——
      // 一旦在这里把来源注销掉，画面再挪回主窗口时鼠标若还停在原处，
      // 就得等用户移开再移回来才会恢复接管。
    }
    // 但「窗口不在了」必须以**窗口对象**为准：标志位还挂着 true 而窗口已经没了，
    // 说明它被别的路径销毁了，这里补上收尾，保证画面一定回得来。
    if (flag && !exists) {
      if (this.standaloneSeen) {
        this.standaloneMissingTicks += 1;
        if (this.standaloneMissingTicks >= 2) {
          WindowServices.standalone_preview_open = false;
          this.on_standalone_closed();
        }
      }
      // 还没见过窗口 → 可能只是还没创建完，不计数（见 standaloneSeen 的说明）。
    } else {
      this.standaloneMissingTicks = 0;
      if (exists) {
        this.standaloneSeen = true;
      }
    }

    // 投屏设置窗口的「独立窗口」按钮：它是子窗口，不能直接调主窗口的方法，
    // 所以走出参总线（与 start/stop 请求同一套做法）。
    try {
      const requested: boolean =
        AppStorage.get<boolean>(OUT_KEY_SEPARATE_WINDOW_REQUESTED) ?? false;
      if (requested) {
        AppStorage.setOrCreate<boolean>(OUT_KEY_SEPARATE_WINDOW_REQUESTED, false);
        if (!this.standaloneOpen) {
          this.open_standalone_window();
        }
      }
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror separate-window request read failed:', failure.message);
    }
  }

  /**
   * 消化投屏设置窗口的「开始投屏 / 停止投屏」。
   *
   * 该窗口是子窗口，拿不到主窗口的方法，只能通过 AppStorage 出参总线请求；
   * 协议是「写 true → 主窗口读到后立即复位 → 执行」。此前这两个键只有写入端，
   * 于是按钮点了永远没反应（窗口状态行还写着"命令总线未接通"）。
   */
  private sync_projection_commands(): void {
    try {
      const startRequested: boolean =
        AppStorage.get<boolean>(OUT_KEY_START_REQUESTED) ?? false;
      if (startRequested) {
        AppStorage.setOrCreate<boolean>(OUT_KEY_START_REQUESTED, false);
        this.start();
      }
      const stopRequested: boolean =
        AppStorage.get<boolean>(OUT_KEY_STOP_REQUESTED) ?? false;
      if (stopRequested) {
        AppStorage.setOrCreate<boolean>(OUT_KEY_STOP_REQUESTED, false);
        this.stop();
      }
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror projection command read failed:', failure.message);
    }
  }

  /** 原版 EnvironmentPanel（Padding 10,9,10,9，Margin 0,0,0,14）+ PreviewQuickActions。 */
  @Builder
  toolbar_item_button(item: string) {
    if (item === 'BluetoothControlButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('BluetoothControlLabel'), iconName: 'Cursor20', iconSize: 15, usable: true,
        on_action: (): void => { this.run_quick_action('bluetooth'); },
        on_blocked: (): void => { this.block_action('bluetooth'); },
      })
    } else if (item === 'UsbControlButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('WiredControlLabel'), iconName: 'UsbPlug24', iconSize: 15, usable: true,
        on_action: (): void => { this.toggle_mirror_control(); },
        on_blocked: (): void => { this.block_action('usb_control'); },
      })
    } else if (item === 'WirelessControlButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('WirelessControlLabel'), iconName: 'Wifi120', iconSize: 15, usable: true,
        on_action: (): void => { this.toggle_mirror_control(); },
        on_blocked: (): void => { this.block_action('wireless_control'); },
      })
    } else if (item === 'QuickMediaOutputButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('MediaOutputButton'), iconName: 'VideoRecording20', iconSize: 16, usable: true,
        on_action: (): void => { this.run_quick_action('media'); },
        on_blocked: (): void => { this.block_action('media'); },
      })
    } else if (item === 'QuickImageSettingsButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('IndependentWindowImageSettings'), iconName: 'ImageEdit20', iconSize: 16, usable: true,
        on_action: (): void => { this.run_quick_action('image'); },
        on_blocked: (): void => { this.block_action('image'); },
      })
    } else if (item === 'QuickPreviewWindowButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('SeparateWindow'), iconName: 'WindowNew20', iconSize: 14,
        usable: this.standaloneOpen || this.can_use_visual_tools(),
        on_action: (): void => { this.run_quick_action('window'); },
        on_blocked: (): void => { this.block_action('window'); },
      })
    } else if (item === 'QuickScreenshotButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('Screenshot'), iconName: 'Screenshot20', iconSize: 15,
        usable: this.can_use_visual_tools() && !this.standaloneOpen,
        on_action: (): void => { this.run_quick_action('screenshot'); },
        on_blocked: (): void => { this.block_action('screenshot'); },
      })
    } else if (item === 'QuickCopyScreenTextButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('CopyScreenText'), iconName: 'Copy20', iconSize: 15, usable: true,
        on_action: (): void => { this.missing_backend(t_key('CopyScreenText')); },
        on_blocked: (): void => { this.block_action('copy_text'); },
      })
    } else if (item === 'QuickSendPreviewFilesButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('PreviewFilesSend'), iconName: 'FolderOpen20', iconSize: 15,
        usable: this.can_use_visual_tools(),
        on_action: (): void => { this.send_files_to_device_flow(); },
        on_blocked: (): void => { this.block_action('send_files'); },
      })
    } else if (item === 'QuickFullScreenButton') {
      QuickBarButton({
        btnLabel: this.toolbarIconsOnly ? '' : t_key('FullScreenPreview'), iconName: 'FullScreenMaximize20', iconSize: 15,
        usable: this.can_use_visual_tools() && !this.standaloneOpen,
        on_action: (): void => { this.run_quick_action('fullscreen'); },
        on_blocked: (): void => { this.block_action('fullscreen'); },
      })
    }
  }

@Builder
  environment_panel() {
    Scroll() {
      Row() {
        ForEach(this.toolbar_order(), (item: string): void => {
          this.toolbar_item_button(item)
        }, (item: string): string => item)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Auto)
    .width('100%')
    .padding({ left: 10, right: 10, top: 9, bottom: 9 })
    .borderRadius(16)
    .border({ width: 1, color: this.themePalette().BORDER_SOFT })
    .margin({ bottom: 14 })
    .bindContextMenu(this.toolbar_context_menu(), ResponseType.RightClick)
  }

  @Builder
  toolbar_context_menu() {
    Menu() {
      MenuItem({ content: t_key('ToolbarCustomize') }).onClick((): void => {
        this.open_toolbar_customize(false);
      })
    }
  }

@Builder
  preview_waiting_device() {
    Column() {
      Row() {
        FluentSymbol({
          iconName: 'DeviceOutline', iconSize: 26, iconHeight: 34,
          iconColor: this.themePalette().PREVIEW_MUTED_TEXT, iconOutline: true, iconOutlineWidth: 2,
        })
      }
      .width(64)
      .height(64)
      .borderRadius(32)
      .backgroundColor(this.themePalette().PREVIEW_PANEL_ALT)
      .border({ width: 1, color: this.themePalette().PREVIEW_BORDER })
      .justifyContent(FlexAlign.Center)
      .margin({ bottom: 14 })

      Text(t_key('StatusWaitingDevice'))
        .fontSize(21)
        .fontWeight(600)
        .fontColor(this.themePalette().PREVIEW_TEXT)
        .textAlign(TextAlign.Center)
        .maxLines(2)

      Column() {
        Column() {
          Row() {
            FluentSymbol({ iconName: 'UsbPlug24', iconSize: 19, iconColor: this.themePalette().ACCENT })
            Text('USB')
              .fontSize(14)
              .fontWeight(600)
              .fontColor(this.themePalette().PREVIEW_TEXT)
              .margin({ left: 6 })
          }
          .justifyContent(FlexAlign.Center)
          .width('100%')

          Text(t_key('ConnectHomeUsb'))
            .fontSize(12)
            .fontColor(this.themePalette().PREVIEW_MUTED_TEXT)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 5 })
          Text(t_key('ConnectHomeUsbTrust'))
            .fontSize(12)
            .fontColor(this.themePalette().PREVIEW_MUTED_TEXT)
            .textAlign(TextAlign.Center)
            .width('100%')

          Button(t_key('DriverManagerButton'))
            .fontSize(12)
            .fontColor(this.themePalette().TEXT)
            .backgroundColor(this.themePalette().CONTROL_FILL)
            .border({ width: 1, color: this.themePalette().BORDER })
            .borderRadius(12)
            .margin({ top: 8 })
            .onClick((): void => { this.on_nav('driver'); })
        }
        .width('100%')
        .padding(10)
        .backgroundColor(this.themePalette().PREVIEW_PANEL_ALT)
        .border({ width: 1, color: this.themePalette().PREVIEW_BORDER })
        .borderRadius(12)

        Column() {
          Row() {
            FluentSymbol({ iconName: 'Wifi120', iconSize: 19, iconColor: this.themePalette().ACCENT })
            Text('AirPlay')
              .fontSize(14)
              .fontWeight(600)
              .fontColor(this.themePalette().PREVIEW_TEXT)
              .margin({ left: 6 })
          }
          .justifyContent(FlexAlign.Center)
          .width('100%')

          Text(t_key('ConnectHomeAirPlayNetwork'))
            .fontSize(12)
            .fontColor(this.themePalette().PREVIEW_MUTED_TEXT)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 5 })

          if (this.airplay_running()) {
            Text(t_key('ConnectHomeAirPlayOpen'))
              .fontSize(12)
              .fontColor(this.themePalette().PREVIEW_MUTED_TEXT)
              .textAlign(TextAlign.Center)
              .width('100%')
            Text(this.wirelessName)
              .fontSize(12)
              .fontColor(this.themePalette().PREVIEW_MUTED_TEXT)
              .textAlign(TextAlign.Center)
              .width('100%')
          } else {
            Text(this.wireless_applied_text())
              .fontSize(12)
              .fontColor(this.themePalette().PREVIEW_MUTED_TEXT)
              .textAlign(TextAlign.Center)
              .width('100%')
          }

          Button(t_key('ConnectHomeWirelessSettings'))
            .fontSize(12)
            .fontColor(this.themePalette().TEXT)
            .backgroundColor(this.themePalette().CONTROL_FILL)
            .border({ width: 1, color: this.themePalette().BORDER })
            .borderRadius(12)
            .margin({ top: 8 })
            .onClick((): void => {
              this.showControlPanel = true;
              this.showDeviceHubPanel = false;
              this.refresh_segment_tab_options();
              this.set_settings_category('projection');
            })
        }
        .width('100%')
        .padding(10)
        .margin({ top: 8 })
        .backgroundColor(this.themePalette().PREVIEW_PANEL_ALT)
        .border({ width: 1, color: this.themePalette().PREVIEW_BORDER })
        .borderRadius(12)
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .constraintSize({ maxWidth: 512 })
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .justifyContent(FlexAlign.Center)
  }

  /** 原版 ReadyToMirrorState：84×126 手机外框（圆角 12、边框 2、顶部 30×4 横条）。 */
@Builder
  preview_ready_to_mirror() {
    Column() {
      Stack() {
        Text(this.selectedConnection)
          .fontSize(13)
          .fontWeight(600)
          .fontColor(this.themePalette().PREVIEW_MUTED_TEXT)

        Column() {
          Column()
            .width(30)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.themePalette().PREVIEW_BORDER)
        }
        .width('100%')
        .height('100%')
        .alignItems(HorizontalAlign.Center)
        .padding({ top: 8 })
      }
      .width(84)
      .height(126)
      .borderRadius(12)
      .border({ width: 2, color: this.themePalette().PREVIEW_BORDER })

      Text(this.selectedName)
        .fontSize(20)
        .fontWeight(600)
        .fontColor(this.themePalette().PREVIEW_TEXT)
        .textAlign(TextAlign.Center)
        .margin({ top: 20 })
        .maxLines(2)
      Text(this.capture_status_text())
        .fontSize(12)
        .fontColor(this.themePalette().PREVIEW_MUTED_TEXT)
        .textAlign(TextAlign.Center)
        .margin({ top: 12 })
    }
    .constraintSize({ maxWidth: 440 })
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  // ═══════════ 反向控制：预览区输入事件 → BLE HID ═══════════

  /**
   * 预览区尺寸变化 → 交给坐标换算。
   *
   * 尺寸单位是 vp（ArkUI 事件的 x/y 也是 vp，同一把尺子），所以这里不做 px 换算：
   * 黑边比例与绝对单位无关。真正需要物理口径的是"源帧多大"，那个由渲染器实测
   * 回传（见 sync_reverse_control_source）。
   */
  private on_preview_area_change(area: Area): void {
    try {
      // 用 length_to_vp 而不是 Number()：Area 的宽高是 Length，允许是
      // "402.00vp" 这样的字符串，Number() 会给 NaN，被守卫挡掉之后画面区
      // 尺寸就永远停在 0 —— 那是"接管了却一步都送不出去"的静默成因之一。
      const width = ReverseControlInput.length_to_vp(area.width);
      const height = ReverseControlInput.length_to_vp(area.height);
      if (width > 0 && height > 0) {
        ReverseControlInput.shared().setSurfaceSize('main', width, height);
      }
    } catch (error) {
      const failure = error as BusinessError;
      console.warn('iPhoneMirror preview area change failed:', failure.message);
    }
  }

  /**
   * 鼠标 → 反向控制。
   *
   * 翻译本身在 ReverseControlInput.handle_mouse 里（主窗口与独立窗口共用一份：
   * 移动优先走 rawDelta，取不到才退回绝对坐标差分）。这里只做窗口侧那件事 ——
   * 把事件交给单例，于是两个窗口不会各写一份而慢慢走偏。
   */
  private on_preview_mouse(event: MouseEvent): void {
    ReverseControlInput.shared().handle_mouse(event);
  }

  /** 滚轮：ArkUI 把滚轮归到轴事件（onAxisEvent），不是 onMouse。 */
  private on_preview_axis(event: AxisEvent): void {
    ReverseControlInput.shared().handle_axis(event);
  }

  /** 键盘：鸿蒙 KeyCode → HID usage 的映射在 ReverseControlInput 里。 */
  private on_preview_key(event: KeyEvent): void {
    ReverseControlInput.shared().handle_key(event);
  }

  /**
   * 让输入层拿到焦点（不拿焦点就收不到键盘事件）。
   *
   * ★ 两个容易踩的点：
   *   ① `UIContext.getFocusController().requestFocus(key)` 的返回值是 **`void`**
   *      —— 没有"成功/失败"可读，所以**不能**靠它判断"到底拿到没有"；焦点的真值
   *      由组件自己的 `onFocus` / `onBlur` 回报（挂在那层透明承接层上，见预览区）。
   *   ② 参数是组件的**可寻址标识**，对应组件上的 `.id()`。老写法 `.key()` 在新版
   *      SDK 上已不再承担这个作用（真构建警告 "`key` can only be used for testing
   *      directories"）⇒ 用 `.key()` 的话这个调用会永远找不到组件、键盘静默哑掉。
   */
  private focus_preview_input(): void {
    try {
      this.getUIContext().getFocusController().requestFocus('preview_input');
    } catch (error) {
      ReverseControlInput.shared().noteKeyboardFocus(false);
      const failure = error as BusinessError;
      // 这个函数会被每轮 poll_status 再叫一次（焦点自愈），同一条失败原因就别
      // 每 500ms 重写一遍状态 —— 状态没变却反复赋值会让界面白刷。
      const message: string = `预览区获取焦点失败：${failure.message}`;
      if (this.bluetoothStatus !== message) {
        this.bluetoothStatus = message;
      }
    }
  }

  /**
   * 独立窗口占位 —— 上游 `IndependentPreviewSurface`（MainWindow.xaml:1471-1495）。
   *
   * 逐项对照：整块铺满预览区、底色 PreviewChromeBrush、Panel.ZIndex=3、
   * **IsHitTestVisible="False"**（不拦点击）；里面是居中的一列（MaxWidth 440）：
   *   · 84×84 的框，CornerRadius=42（正圆），底色 PreviewPanelAltBrush，
   *     边框 1px PreviewBorderBrush；
   *   · 里面 WindowNew20，FontSize 34，前景 PreviewTextBrush；
   *   · 下面 `IndependentPreviewOpened`「已在独立窗口打开」，
   *     FontSize 21 / SemiBold / Wrap / Margin 0,20,0,0。
   *
   * 上游这里没有按钮（关闭要在独立窗口自己身上做），这里照做 —— 不给多余的入口。
   */
  @Builder
  preview_in_standalone() {
    Column() {
      Column() {
        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({
            iconName: 'WindowNew20',
            iconSize: 34,
            iconColor: this.themePalette().PREVIEW_TEXT,
          })
        }
        .width(84)
        .height(84)
        .borderRadius(42)
        .backgroundColor(this.themePalette().PREVIEW_PANEL_ALT)
        .border({ width: 1, color: this.themePalette().PREVIEW_BORDER })

        // Strings: IndependentPreviewOpened
        Text('已在独立窗口打开')
          .fontSize(21)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themePalette().PREVIEW_TEXT)
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: 20 });

        // 独立窗口报上来的异常说明。它自己那条栏只有窗口宽度的 8% 高，写不下整句，
        // 只放得下 4~6 个字的短徽标 —— 完整原因必须在这里落地，否则故障就只剩
        // 一个"看不懂的短词"（本工程纪律：失败必须能被看见，且要看得懂）。
        if (this.standaloneChromeNotice.length > 0) {
          Text(this.standaloneChromeNotice)
            .fontSize(12)
            .fontColor(this.themePalette().WARNING)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 12 });
        }
        if (this.standaloneNotice.length > 0) {
          Text(this.standaloneNotice)
            .fontSize(12)
            .fontColor(this.themePalette().WARNING)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 8 });
        }
      }
      .constraintSize({ maxWidth: 440 })
      .alignItems(HorizontalAlign.Center);
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.themePalette().PREVIEW_CHROME);
  }

  /**
   * 开发者详细信息文本。重点在「连接链路」：把配对、系统 USB、DDK 权限、
   * 驱动扩展、环境探测、fd 备用通道、采集状态机逐项摊开 —— 用来回答
   * 「已信任却连不上投屏」这类两条通道结果不一致的问题。
   *
   * 为什么不走 @Builder 参数：@Builder 的参数按值传递，状态变化时不刷新
   * （见 preview_waiting_device 里同一条纪律）。这里全部内联取值、每次 build
   * 重新求值；拆成普通 private 方法没有这个限制。
   */
  private developer_device_lines(): string[] {
    const lines: string[] = [];
    lines.push(`共 ${this.devices.length} 台；选中 UDID：${this.selectedUdid.length > 0 ? this.selectedUdid : '（无）'}`);
    for (let i = 0; i < this.devices.length; ++i) {
      const d: DeviceInfo = this.devices[i];
      lines.push(`  #${i + 1} ${d.udid}`);
      lines.push(`    名称=${d.name.length > 0 ? d.name : '—'} 型号=${d.productType.length > 0 ? d.productType : '—'} 系统=iOS ${d.osVersion}`);
      lines.push(`    state=${d.state} 连接类型=${d.connectionType} usbConnected=${d.usbConnected}`);
      lines.push(`    deviceId=${d.deviceId} muxPort=${d.muxPort}`);
      lines.push(`    状态文案：${d.status.length > 0 ? d.status : '—'}`);
    }
    const dash: string = '—';
    lines.push(`  ── 选中项 ──`);
    lines.push(`  名称=${this.selectedName.length > 0 ? this.selectedName : dash} 型号=${this.selectedModel.length > 0 ? this.selectedModel : dash}`);
    lines.push(`  系统=${this.selectedOs.length > 0 ? this.selectedOs : dash} 连接=${this.selectedConnection.length > 0 ? this.selectedConnection : dash}`);
    lines.push(`  通道=${this.airplay_mirroring() ? 'AirPlay 无线' : 'USB 有线'} 投屏=${this.is_streaming() ? '进行中' : (this.airplay_mirroring() ? '无线镜像中' : '未投屏')}`);
    lines.push(`  有线投屏模式(usbMode)=${this.usbMode}`);
    return lines;
  }

  /** 连接链路六道闸门 + 采集状态机，按排查顺序编号。 */
  private developer_connection_lines(): string[] {
    const lines: string[] = [];
    // native 把设备注册表摘要放在 usbDiagnostics() 首行，直接取出来放在最前面：
    // UDID 来源、是否已信任、DDK 可见、deviceId、QuickTime 一眼可见。
    const registry: string = this.usbDiagnostic.length > 0
      ? (this.usbDiagnostic.split('\n')[0] ?? '') : '';
    if (registry.length > 0) {
      lines.push(`身份：${registry}`);
    }
    lines.push(`配对：${this.pairingHint.length > 0 ? this.pairingHint : '（无配对在进行）'}`);
    lines.push(`① 系统 USB：查询${this.usbHostOk ? '成功' : '失败'}，Apple 设备 ${this.usbHostAppleCount} 台`);
    lines.push(`   ${this.usbHostSummary.length > 0 ? this.usbHostSummary : '（无摘要）'}`);
    lines.push(`② DDK 权限：查询${this.usbPermissionOk ? '成功' : '失败'}，已授予=${this.usbPermissionGranted ? '是' : '否'}`);
    lines.push(`   ${this.usbPermissionNote.length > 0 ? this.usbPermissionNote : '（无说明）'}`);
    lines.push(`③ 驱动扩展：已拉起=${this.usbDriverReady ? '是' : '否'}，已绑定=${this.usbDriverBindOk ? '是' : '否'}`);
    if (this.usbDriverBindNote.length > 0) {
      lines.push(`   ${this.usbDriverBindNote}`);
    }
    if (this.usbDriverNote.length > 0) {
      lines.push(`   ${this.usbDriverNote}`);
    }
    const ddkAppleText: string = this.ddkAppleCount < 0 ? '未知' : `${this.ddkAppleCount} 台`;
    lines.push(`④ 环境探测：status=${this.environmentStatus}，DDK 可见 Apple=${ddkAppleText}`);
    if (this.environmentDiagnostic.length > 0) {
      lines.push(`   ${this.environmentDiagnostic}`);
    }
    const cooldown: number = Math.max(0, Math.ceil((this.usbFdRetryAt - Date.now()) / 1000));
    lines.push(`⑤ fd 备用通道：在飞=${this.usbFdAttemptBusy ? '是' : '否'}，剩余冷却=${cooldown}s`);
    if (this.usbFdChannelNote.length > 0) {
      lines.push(`   ${this.usbFdChannelNote}`);
    }
    const st: CaptureStatus | null = this.capture;
    // 与 decode_status_text() 同口径：越界状态（真机见过 -1）按「等待设备」显示，
    // 不在调试浮层里另造一个「异常」说法，免得和主界面读数对不上。
    const stateName: string = st === null ? '无状态'
      : (st.state >= 0 && st.state < STATE_NAMES.length
        ? `${STATE_NAMES[st.state]}(${st.state})` : `${STATE_NAMES[0]}(${st.state})`);
    lines.push(`⑥ 采集状态机：${stateName}，会话=${this.has_capture_session() ? '有' : '无'}`);
    if (st !== null && st.message.length > 0) {
      lines.push(`   状态消息：${st.message}`);
    }
    lines.push(`驱动状态：${this.driverState}`);
    if (this.hint.length > 0) {
      lines.push(`界面提示：${this.hint}`);
    }
    return lines;
  }

  /** 无线接收端与 mDNS 的连接侧读数。 */
  private developer_airplay_lines(): string[] {
    const a: AirPlayStatus | null = this.airplay;
    if (a === null) {
      return ['（未取得 AirPlay 状态）'];
    }
    return [
      `接收端=${a.running === 1 ? '运行中' : '未运行'} RTSP=${a.raopPort} AirPlay=${a.airplayPort}`,
      `mDNS 响应器=${a.mdnsActive === 1 ? '广播中' : '未运行'} 已注册=${a.mdnsRegistered} 待广播=${a.mdnsPending} 失败=${a.mdnsFailed}`,
      `已应答查询=${a.mdnsAnswered} 最近来源=${a.mdnsLastFrom.length > 0 ? a.mdnsLastFrom : '—'}`,
      `本机 IP=${a.mdnsLocalIp.length > 0 ? a.mdnsLocalIp : '—'}`,
      `出向网卡=${a.mdnsOutIface.length > 0 ? a.mdnsOutIface : '—'}`,
      `宣告 成功=${a.mdnsAnnounceSent} 失败=${a.mdnsAnnounceFailed}`,
      `启动错误：${a.mdnsError.length > 0 ? a.mdnsError : '（无）'}`,
    ];
  }

  private developer_casting_lines(): string[] {
    const st: CaptureStatus | null = this.capture;
    // state < 0 是 native 的无效/未开始状态（真机见过 -1），此时 status
    // 对象字段尚未填充，直接取会显示 undefined×undefined。按「还没投屏就
    // 没有读数」处理，统一显示 —。
    // ArkTS 严格模式不做「boolean 变量蕴含非空」的推导：把 st === null 存进
    // 一个 boolean 后，后面的 ${st.width} 仍会被判 'st' is possibly 'null'。
    // 先把有效读数收敛成局部变量，再用 === null 判定让编译器窄化类型。
    const reading: CaptureStatus | null = (st !== null && st.state >= 0) ? st : null;
    const sizeText: string = reading === null ? '—' : `${reading.width}×${reading.height}`;
    const fpsText: string = reading === null ? '—' : `${reading.fps}`;
    const latencyText: string = reading === null ? '—' : `${reading.latencyMs}`;
    const framesText: string = reading === null ? '—' : `${reading.videoFrames}`;
    const packetsText: string = reading === null ? '—' : `${reading.audioPackets}`;
    return [
      this.decode_debug_detail_text(),
      `分辨率：${this.resolution_value()}（目标 ${this.target_resolution_text()}）`,
      `帧率：${this.fps_value()}（目标 ${this.target_fps_text()}）`,
      `延迟：${this.latency_value()}`,
      `音频：${this.audio_value()}`,
      `实测 ${sizeText} @ ${fpsText}fps / ${latencyText}ms`,
      `视频帧=${framesText} 音频包=${packetsText}`,
      `核心 API：v${apiVersion()}`,
    ];
  }

  private developer_diagnostic_lines(): string[] {
    const diagnostics: string[] = [];
    // 自动轮询走 refresh(false)，不会把 lastError 写进 hint；这里补上，
    // 「0 个来源」时才看得到原生侧到底报了什么。
    const nativeError: string = lastError();
    if (nativeError.length > 0) {
      diagnostics.push(`最近原生错误：${nativeError}`);
    }
    if (this.usbDiagnostic.length > 0) {
      diagnostics.push(`原生：${this.usbDiagnostic}`);
    }
    if (this.usbHostSummary.length > 0) {
      diagnostics.push(`系统 USB：${this.usbHostSummary}`);
    }
    if (this.usbFdChannelNote.length > 0) {
      diagnostics.push(`fd 通道：${this.usbFdChannelNote}`);
    }
    if (this.usbPermissionNote.length > 0) {
      diagnostics.push(`USB 权限：${this.usbPermissionNote}`);
    }
    if (this.environmentDiagnostic.length > 0) {
      diagnostics.push(`环境诊断：${this.environmentDiagnostic}`);
    }
    if (this.usbDriverBindNote.length > 0) {
      diagnostics.push(`驱动绑定：${this.usbDriverBindNote}`);
    }
    if (this.usbDriverNote.length > 0) {
      diagnostics.push(`USB 驱动：${this.usbDriverNote}`);
    }
    if (this.windowError.length > 0) {
      diagnostics.push(`窗口：${this.windowError}`);
    }
    return diagnostics;
  }

  private developer_details_text(): string {
    const diagnostics: string[] = this.developer_diagnostic_lines();
    return '【设备清单】\n' + this.developer_device_lines().join('\n')
      + '\n\n【连接链路】\n' + this.developer_connection_lines().join('\n')
      + '\n\n【无线 AirPlay】\n' + this.developer_airplay_lines().join('\n')
      + '\n\n【投屏读数】\n' + this.developer_casting_lines().join('\n')
      + '\n\n【链路诊断】\n'
      + (diagnostics.length > 0 ? diagnostics.join('\n') : '（暂无诊断信息）');
  }

  /**
   * 开发者详细信息浮层：仅 devMode 时渲染，挂在 preview_area() 的 Stack 最上层，
   * 因此等待设备 / 已连接 / 投屏中三种状态都能看到（原先把诊断只挂在
   * preview_waiting_device() 里，设备一连上就整段消失，恰恰漏掉了最需要看的时刻）。
   * 右下角 + 可折叠 + 固定高度滚动，尽量少挡画面。
   */
  @Builder
  developer_details_panel() {
    Column() {
      Row() {
        Text('开发者详细信息')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themePalette().TEXT)
          .layoutWeight(1)
          .onClick((): void => { this.devDetailsExpanded = !this.devDetailsExpanded; })
        Text('独立窗口')
          .fontSize(10)
          .fontColor(this.themePalette().ACCENT)
          .margin({ right: 10 })
          .onClick((): void => {
            this.launch_subwindow((ctx: common.Context): void => { open_developer_details(ctx); });
          })
        Text('信任')
          .fontSize(10)
          .fontColor(this.themePalette().ACCENT)
          .margin({ right: 10 })
          .onClick((): void => {
            this.launch_subwindow((ctx: common.Context): void => { open_device_trust(ctx); });
          })
        Text(this.devDetailsExpanded ? '收起' : '展开')
          .fontSize(10)
          .fontColor(this.themePalette().ACCENT)
          .onClick((): void => { this.devDetailsExpanded = !this.devDetailsExpanded; })
      }
      .width('100%')

      if (this.devDetailsExpanded) {
        Scroll() {
          Text(this.developer_details_text())
            .fontSize(10)
            .fontColor(this.themePalette().MUTED_TEXT)
            .fontFamily('monospace')
            .width('100%')
        }
        .width('100%')
        .height(380)
        .margin({ top: 8 })
        .scrollBar(BarState.Auto)
        .align(Alignment.Top)
      }
    }
    .width(430)
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .borderRadius(RADIUS_CARD)
    .backgroundColor(this.themePalette().CARD)
    .border({ width: 1, color: this.themePalette().BORDER })
  }

  /** 原版 PreviewPanel：圆角 16、边框 1、ClipToBounds，内含多层状态。 */
  @Builder
  preview_area() {
    Stack() {

      // 预览画布：Core 经 NAPI 拿到 surface 后用 EGL + GLES 渲染 NV12
      XComponent({
        id: 'preview',
        type: XComponentType.SURFACE,
        controller: this.xcController,
      })
        .onLoad((): void => {
          this.on_surface_ready();
        })
        .width('100%')
        .height('100%')

      // ── 反向控制的输入承接层 ──────────────────────────────────────────
      // 一层**透明**的兄弟节点，且**常驻**（不再随开关增删）。
      //
      // 为什么不直接往 XComponent 上挂事件：XComponent(SURFACE) 的 surface 交给
      // 原生渲染器直接消费，通用指针事件投递到它上面并不保证稳定；铺一层透明
      // 兄弟节点是确定的做法，顺便还能用 onAreaChange 拿到预览区的真实尺寸 ——
      // 坐标换算需要它（黑边位置就是按控件尺寸算出来的）。
      //
      // ★ 为什么必须常驻：接管由 onHover 触发，而 onHover 只有组件**已经存在**
      //   时才收得到 —— 挂成 `if (bluetoothOn)` 的话，鼠标移上来的那一刻这一层
      //   还不存在，事件根本无人承接，"悬停即操控"就永远等不到第一次悬停
      //   （只能靠先点一下把它创建出来，那又回到要手动操作的老路）。
      //   常驻之后：未接管时它只是一层透明的、不转发任何东西的普通节点。
      //   是否真的转发由 ReverseControlInput 的接管态决定，不看这一层在不在。
      Column()
        .id('preview_input')
        .focusable(true)
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
        // 焦点的**真值**由组件自己报：UIContext 的 FocusController.requestFocus()
        // 返回 void（没有成功/失败可读），所以"接管了但键盘是哑的"这件事只能靠
        // onFocus/onBlur 落到账本里（requestFocus 用的 'preview_input' 正是这里的
        // `.id()` —— 老写法 `.key()` 在新版 SDK 上已不再作为可寻址的组件标识，
        // 真构建会警告 "`key` can only be used for testing directories"）。
        .onFocus((): void => {
          ReverseControlInput.shared().noteKeyboardFocus(true);
        })
        .onBlur((): void => {
          ReverseControlInput.shared().noteKeyboardFocus(false);
        })
        .onAreaChange((_oldArea: Area, newArea: Area): void => {
          this.on_preview_area_change(newArea);
        })
        .onHover((isHover: boolean): void => {
          this.on_preview_hover(isHover);
        })
        .onMouse((event: MouseEvent): void => {
          this.on_preview_mouse(event);
        })
        .onAxisEvent((event: AxisEvent): void => {
          this.on_preview_axis(event);
        })
        .onKeyEvent((event: KeyEvent): void => {
          this.on_preview_key(event);
        })
        .onClick((): void => {
          // 点一下把焦点交给这一层：不拿焦点就收不到键盘事件（原版靠
          // GetForegroundWindow 判定，鸿蒙这边靠焦点）。鼠标不需要这一步，
          // 所以只在这里拿焦点，不在 onHover 里抢。
          this.focus_preview_input();
        })

      // 非投屏态时盖住画布：未选设备 → 等待态；已选设备 → 就绪态（与原版两个状态的
      // SelectedDevice 条件一致）
      //
      // AirPlay 镜像中也要让开：它不经 USB 采集状态机，只看 is_streaming() 的话
      // iPhone 连上后画面会被"等待设备"盖住（详见 airplay_mirroring 的注释）。
      if (!this.is_streaming() && !this.airplay_mirroring()) {
        Column() {
          if (this.has_device()) {
            this.preview_ready_to_mirror()
          } else {
            this.preview_waiting_device()
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.themePalette().PREVIEW_CHROME)
      }

      // 独立预览窗口开着时：主窗口预览让位，显示占位。
      //
      // 上游对应 IndependentPreviewSurface + `MainPreviewHost.SetPresentationVisible(false)`
      // （MainWindow.xaml.cs:5984-5990），注释点明原因：
      //   "HwndHost owns native airspace and cannot be covered by the WPF independent-
      //    window notice. Collapsing the host removes that child HWND from composition."
      // 本移植不需要 Collapsed 那一步：渲染器同一时刻只有**一个** EGLSurface，
      // 独立窗口 onLoad 时已经把 surface 换成它自己的了，主窗口这个 XComponent
      // 此刻本来就是空的 —— 这里盖一层不底板等价于上游的 Collapsed。
      //
      // 放在 Stack 的**最后**（等同于上游的 Panel.ZIndex=3）：它必须压在
      // 「等待设备 / 就绪」那层之上，否则没在投屏时占位会被那两个状态遮住。
      if (this.standaloneOpen) {
        this.preview_in_standalone()
      }

    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.themePalette().PREVIEW_CHROME)
    .borderRadius(16)   // 投屏画面画布：主界面的窗口级大容器（SURFACE 档定义即面板/画布容器），保留
    .border({ width: 1, color: this.themePalette().BORDER })
    .clip(true)
    // ── 反向控制的**兜底**承接（与上面那层透明承接层双保险） ────────────────
    // 这里再在画面区**容器**上挂一份接口。为什么容器也值得挂：
    //   · 容器与承接层几何完全重合（承接层是 100%×100% 的子节点）⇒ 两者的局部
    //     坐标一致，转发语义一字不差；
    //   · 但它是"有子节点的容器"，属于命中测试里最不会漏的一类节点。万一某版本
    //     把"透明的空容器"不当鼠标命中目标，事件仍会在容器这一层被接住
    //     （鼠标事件沿命中路径冒泡 —— MouseEvent 上存在 stopPropagation 即证明）。
    // 同一次事件被两处各收一次时，handle_mouse 按事件指纹去重，不会发两遍；
    // 去重次数进诊断（dedupDrops），所以这条兜底路径有没有在被用，是看得见的。
    .onMouse((event: MouseEvent): void => {
      this.on_preview_mouse(event);
    })
    .onAxisEvent((event: AxisEvent): void => {
      this.on_preview_axis(event);
    })
  }

  // ═══════════════════════════ StatsPanel ═══════════════════════════

  // stat_cell 已改为模块级的 StatCell 组件（见文件开头），原因是 @Builder 的
  // 按值传参不会动态刷新 —— 四格统计会冻在首帧。

@Builder
  stats_panel() {
    Column() {
      Row() {
        ForEach(this.status_bar_order(), (item: string): void => {
          StatCell({
            cellLabel: this.status_bar_label(item),
            cellValue: this.status_bar_value(item),
            cellDetail: this.status_bar_detail(item),
            showDetail: !this.hideInterfaceDescriptions,
          })
            .layoutWeight(1)
        }, (item: string): string => item)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (!this.is_streaming() && !this.airplay_mirroring() && this.capture_status_text().length > 0) {
        Text(this.capture_status_text())
          .fontSize(12)
          .fontColor(this.themePalette().MUTED_TEXT)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 13, right: 13, bottom: 10 })
      }
    }
    .width('100%')
    .borderRadius(16)
    .backgroundColor(this.themePalette().CONTROL_FILL)
    .border({ width: 1, color: this.themePalette().BORDER_SOFT })
    .margin({ top: 14 })
  }

  @Builder
  center_panel() {
    Column() {
      if (!this.hidePreviewToolbar) {
        this.environment_panel()
      }
      this.preview_area()
      if (!this.hidePreviewStatusBar) {
        this.stats_panel()
      }
    }
    .layoutWeight(1)
    .height('100%')
  }

  // ═══════════════════════════ ControlPanel ═══════════════════════════

  @Builder
  section_title(title: string, trailing: string) {
    Row() {
      Text(title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.themePalette().TEXT)
      Blank()
      if (trailing.length > 0) {
        Text(trailing).fontSize(10).fontColor(this.themePalette().SUCCESS)
      }
    }
    .width('100%')
  }

  @Builder
  field_label(text: string) {
    Text(text)
      .fontSize(11)
      .fontColor(this.themePalette().MUTED_TEXT)
      .width('100%')
      .margin({ top: 12, bottom: 4 })
  }

  @Builder
  hint_text(text: string) {
    // 字号取 10（本工程最小辅助档）：原 9 低于 Apple HIG 最小可读字号（caption≈11），
    // 2in1 PC 上 9fp 的说明文字几乎不可读；与诊断/UDID 等技术小字统一到 10。
    Text(text)
      .fontSize(10)
      .fontColor(this.themePalette().MUTED_TEXT)
      .margin({ top: 8 })
      .width('100%')
  }

@Builder
  control_panel() {
    Column() {
      Row() {
        Text(t_key('NavSettings'))
          .fontSize(14)
          .fontWeight(600)
          .fontColor(this.themePalette().TEXT)
          .layoutWeight(1)
          .maxLines(1)

        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'Dismiss20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.showControlPanel = false; })
      }
      .width('100%')
      .padding({ bottom: 6 })

      Column() {
        SegmentButton({
          options: this.settingsTabOptions,
          selectedIndexes: this.settingsTabIndexes,
          enableStateAnimation: true,
        })
      }
      .width('100%')
      .margin({ top: 4, bottom: 12 })

      Column() {
        if (this.settingsCategory === 'projection') {
          Scroll() {
            this.settings_projection_page()
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .align(Alignment.Top)
        } else if (this.settingsCategory === 'control') {
          Scroll() {
            this.settings_control_page()
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .align(Alignment.Top)
        } else {
          Scroll() {
            this.settings_application_page()
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .align(Alignment.Top)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .key('settings_pages_lang_' + String(this.langRevision))

    }
    .width(316)
    .height('100%')
    .padding(16)
    .backgroundColor(this.themePalette().CONTROL_FILL)
    .borderRadius(16)
    .border({ width: 1, color: this.themePalette().BORDER_SOFT })
  }

  @Builder
  settings_tab_item(label: string, active: boolean, cat: string) {
    Column() {
      Text(label)
        .fontSize(12)
        .fontWeight(active ? 600 : FontWeight.Normal)
        .fontColor(active ? this.themePalette().TEXT : this.themePalette().MUTED_TEXT)
        .textAlign(TextAlign.Center)
        .maxLines(1)
      Divider()
        .color(active ? this.themePalette().ACCENT : Color.Transparent)
        .strokeWidth(3)
        .borderRadius(2)
        .width('66%')
        .margin({ bottom: 1 })
    }
    .height(44)
    .justifyContent(FlexAlign.SpaceBetween)
    .layoutWeight(1)
    .onClick((): void => {
      this.set_settings_category(cat);
    })
  }

  @Builder
  sec_title(title: string) {
    Text(title)
      .fontSize(13)
      .fontWeight(600)
      .fontColor(this.themePalette().TEXT)
      .width('100%')
      .margin({ bottom: 10 })
  }

  @Builder
  opt_line(text: string) {
    if (!this.hideInterfaceDescriptions && text.length > 0) {
      Text(text)
        .fontSize(12)
        .fontColor(this.themePalette().MUTED_TEXT)
        .width('100%')
        .margin({ top: 6, bottom: 4 })
    }
  }

  @Builder
  status_line(text: string) {
    if (text.length > 0) {
      Text(text)
        .fontSize(12)
        .fontColor(this.themePalette().MUTED_TEXT)
        .width('100%')
        .margin({ top: 6, bottom: 2 })
    }
  }

  @Builder
  check_row(label: string, checked: boolean, enabled: boolean, tag: string) {
    Row() {
      Checkbox({ name: label, group: 'settings_' + tag })
        .select(checked)
        .selectedColor(this.themePalette().ACCENT)
        .width(20)
        .height(20)
        .hitTestBehavior(HitTestMode.None)
      Text(label)
        .fontSize(13)
        .fontColor(enabled ? this.themePalette().TEXT : this.themePalette().MUTED_TEXT)
        .margin({ left: 8 })
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .onClick((): void => {
      if (enabled) this.set_flag(tag, !checked);
    })
  }

  @Builder
  btn_row(label: string, tag: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor(this.themePalette().TEXT)
        .textAlign(TextAlign.Center)
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(40)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.themePalette().CONTROL_FILL)
    .border({ width: 1, color: this.themePalette().BORDER_SOFT })
    .borderRadius(12)
    .margin({ top: 6 })
    .hoverEffect(HoverEffect.Highlight)
    .onClick((): void => { this.do_action(tag); })
  }

  @Builder
  pref_row(label: string, value: string, labels: string[], selected: number, tag: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor(this.themePalette().TEXT)
        .layoutWeight(2)
        .maxLines(1)
      Text(value)
        .fontSize(13)
        .fontColor(this.themePalette().MUTED_TEXT)
        .textAlign(TextAlign.End)
        .layoutWeight(3)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text('›')
        .fontSize(16)
        .fontColor(this.themePalette().MUTED_TEXT)
        .margin({ left: 12, right: 3 })
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 8, bottom: 8 })
    .borderRadius(7)
    .hoverEffect(HoverEffect.Highlight)
    .bindMenu(this.make_menu(labels, selected, (idx: number): void => { this.on_pref_pick(tag, idx); }))
  }

  @Builder
  settings_projection_page() {
    Column() {
      if (!this.has_device()) {
        Text(t_key('SettingsProjectionEmptyHint'))
          .fontSize(12)
          .fontColor(this.themePalette().MUTED_TEXT)
          .width('100%')
          .margin({ bottom: 10 })
      }

      Row() {
        Text(t_key('ProjectionProtocolTitle'))
          .fontSize(13).fontWeight(600).fontColor(this.themePalette().TEXT).layoutWeight(1)
        Stack({ alignContent: Alignment.Center }) {
          Text('i').fontSize(12).fontColor(this.themePalette().ACCENT).fontWeight(FontWeight.Bold)
        }
        .width(22).height(22).borderRadius(11)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT })
        .onClick((): void => { this.do_action('protocol_info'); })
      }
      .width('100%').margin({ bottom: 10 })

      Row() {
        ForEach(USB_PROJECTION_MODES, (option: UsbProjectionModeOption): void => {
          Column() {
            Text(option.label)
              .fontSize(12)
              .fontWeight(this.usbMode === option.mode ? 600 : FontWeight.Normal)
              .fontColor(this.usbMode === option.mode ? this.themePalette().ACCENT : this.themePalette().TEXT)
              .textAlign(TextAlign.Center)
              .width('100%')
              .maxLines(1)
          }
          .layoutWeight(1)
          .height(38)
          .justifyContent(FlexAlign.Center)
          .margin(2)
          .padding({ left: 7, right: 7 })
          .borderRadius(10)
          .backgroundColor(this.usbMode === option.mode ? this.themePalette().CONTROL_FILL : Color.Transparent)
          .border({ width: 1, color: this.usbMode === option.mode ? this.themePalette().ACCENT : this.themePalette().BORDER_SOFT })
          .onClick((): void => {
            if (this.usbMode === option.mode || this.selectedUdid.length === 0) return;
            this.usbMode = option.mode;
            this.save_ui_pref('usbProjectionMode', this.usbMode);
            if (this.has_capture_session()) {
              this.pendingRestartMode = this.usbMode;
              if (this.stop() !== 0) this.pendingRestartMode = -1;
            }
          })
        }, (option: UsbProjectionModeOption): string => String(option.mode) + '_' + String(this.usbMode))
      }
      .width('100%')

      this.opt_line(t_key('UsbProjectionPerDeviceHint'))
      this.wireless_settings_block()

      this.section_divider()
      Row() {
        Text(t_key('PictureSettingsTitle'))
          .fontSize(13).fontWeight(600).fontColor(this.themePalette().TEXT).layoutWeight(1)
        Button(t_key('MoreImageSettingsButton'))
          .fontSize(12).fontColor(this.themePalette().TEXT)
          .backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT })
          .borderRadius(12)
          .height(30)
          .onClick((): void => { this.run_tool_action('image'); })
      }
      .width('100%').margin({ bottom: 6 })

      this.opt_line(t_key('VideoSettingsAutomaticHelp'))
      Row() {
        Column() {
          Text(t_key('RenderResolutionLimit')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ bottom: 4 })
          MaterialSelect({
            options: RESOLUTION_PRESETS,
            selectedIndex: this.resolutionPreset,
            onSelect: (index: number): void => { this.resolutionPreset = index; },
          })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1).margin({ right: 6 })

        Column() {
          Text(t_key('TargetFrameRate')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ bottom: 4 })
          MaterialSelect({
            options: FRAME_RATE_OPTIONS,
            selectedIndex: this.frameRateIndex,
            onSelect: (index: number): void => { this.frameRateIndex = index; },
          })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1).margin({ left: 6 })
      }
      .width('100%').margin({ top: 8, bottom: 8 })

      Text(t_key('DecoderPreferenceLabel'))
        .fontSize(12).fontColor(this.themePalette().TEXT).width('100%').margin({ bottom: 4 })
      MaterialSelect({
        options: DECODER_PREFERENCE_OPTIONS,
        selectedIndex: this.decoderPreference,
        onSelect: (index: number): void => { this.decoderPreference = index; },
      })
      this.opt_line(t_key('VideoPipelinePreferenceHelp'))

      Column() {
        this.check_row(t_key('FrameInterpolationLabel'), this.frameInterpolationEnabled, true, 'frameInterpolation')
        if (this.frameInterpolationEnabled) {
          this.opt_line(t_key('FrameInterpolationHelp'))
          Text(t_key('InterpolationModeLabel')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ top: 4, bottom: 4 })
          MaterialSelect({
            options: [{ value: 'RIFE' }, { value: 'DLSS' }, { value: 'FSR' }],
            selectedIndex: this.interpolationModeIdx,
            onSelect: (index: number): void => { this.interpolationModeIdx = index; this.save_ui_pref('interpolationModeIdx', index); },
          })
        }
      }
      .width('100%').padding(8).margin({ top: 8 }).borderRadius(12)
      .border({ width: 1, color: this.themePalette().BORDER_SOFT })

      this.status_line(this.settingsStatus)

      this.section_divider()
      this.sec_title(t_key('ProjectionAudioTitle'))
      Column() {
        Row() {
          Row() {
            Row().width(6).height(6).borderRadius(3).backgroundColor(this.projectionAudioRoute === 0 ? this.themePalette().ACCENT : this.themePalette().MUTED_TEXT)
            Text(t_key('ProjectionAudioWindows')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ left: 6 })
          }.padding(8).layoutWeight(1).justifyContent(FlexAlign.Center).borderRadius(8)
          .backgroundColor(this.projectionAudioRoute === 0 ? this.themePalette().CONTROL_FILL : Color.Transparent)
          .onClick((): void => { this.set_flag('audioRoute0', true); })

          Row() {
            Row().width(6).height(6).borderRadius(3).backgroundColor(this.projectionAudioRoute === 1 ? this.themePalette().ACCENT : this.themePalette().MUTED_TEXT)
            Text(t_key('ProjectionAudioDevice')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ left: 6 })
          }.padding(8).layoutWeight(1).justifyContent(FlexAlign.Center).borderRadius(8)
          .backgroundColor(this.projectionAudioRoute === 1 ? this.themePalette().CONTROL_FILL : Color.Transparent)
          .onClick((): void => { this.set_flag('audioRoute1', true); })
        }
        .width('100%')

        if (this.projectionAudioRoute === 0) {
          Row() {
            Text(t_key('PlaybackVolume')).fontSize(12).fontColor(this.themePalette().TEXT).layoutWeight(1)
            Text(Math.round(this.volume) + '%').fontSize(12).fontColor(this.themePalette().MUTED_TEXT)
          }.width('100%').margin({ top: 8 })
          Slider({ value: this.volume, min: 0, max: 100, step: 1 })
            .selectedColor(this.themePalette().ACCENT)
            .onChange((value: number, mode: SliderChangeMode): void => {
              this.volume = value;
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                setAudioVolume(value / 100.0);
              }
            })
            .width('100%')
          this.check_row(t_key('ProjectionAudioSync'), this.projectionLipSync, true, 'projectionLipSync')
        }
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      this.section_divider()
      this.sec_title(t_key('BluetoothObsTitle'))
      this.opt_line(t_key('BluetoothObsBluetoothRequirement'))
      Column() {
        this.check_row(t_key('BluetoothObsEnable'), this.bluetoothObsEnabled, true, 'bluetoothObs')
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      this.section_divider()
      this.sec_title(t_key('UsbActionsTitle'))
      Column() {
        this.check_row(t_key('UsbAutoMirroringTitle'), this.usbAutoMirroring, true, 'usbAutoMirroring')
        this.opt_line(t_key('UsbAutoMirroringDescription'))
        Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ top: 4, bottom: 4 })
        this.check_row(t_key('UsbAutoPreviewTitle'), this.usbAutoPreview, true, 'usbAutoPreview')
        this.opt_line(t_key('UsbAutoPreviewDescription'))
        Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ top: 4, bottom: 4 })
        this.check_row(t_key('UsbAutoVirtualCameraTitle'), this.usbAutoVirtualCamera, true, 'usbAutoVirtualCamera')
        this.opt_line(t_key('UsbAutoVirtualCameraDescription'))
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      this.section_divider()
      this.sec_title(t_key('IndependentWindowLayoutTitle'))
      this.opt_line(t_key('IndependentWindowLayoutGlobalHelp'))
      MaterialSelect({
        options: [
          { value: t_key('IndependentWindowLayoutUseLast') },
          { value: t_key('IndependentWindowLayoutAutomatic') },
          { value: t_key('IndependentWindowLayoutPreset') },
          { value: t_key('IndependentWindowLayoutCustom') },
        ],
        selectedIndex: this.independentLayoutMode,
        onSelect: (index: number): void => { this.independentLayoutMode = index; this.save_ui_pref('independentLayoutMode', index); },
      }).margin({ top: 4, bottom: 6 })
      if (this.independentLayoutMode === 2) {
        this.btn_row(t_key('IndependentWindowLayoutSaveCurrent'), 'layout_save_preset')
      }
      if (this.independentLayoutMode === 3) {
        this.opt_line(t_key('IndependentWindowLayoutHelp'))
        Row() {
          TextInput({ text: this.layoutXText, placeholder: t_key('IndependentWindowLayoutX') })
            .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL).borderRadius(8)
            .layoutWeight(1).margin({ right: 4 })
            .onChange((v: string): void => { this.layoutXText = v; })
          TextInput({ text: this.layoutYText, placeholder: t_key('IndependentWindowLayoutY') })
            .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL).borderRadius(8)
            .layoutWeight(1).margin({ left: 4 })
            .onChange((v: string): void => { this.layoutYText = v; })
        }.width('100%').margin({ top: 6 })
        Row() {
          TextInput({ text: this.layoutWText, placeholder: t_key('IndependentWindowLayoutWidth') })
            .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL).borderRadius(8)
            .layoutWeight(1).margin({ right: 4 })
            .onChange((v: string): void => { this.layoutWText = v; })
          TextInput({ text: this.layoutHText, placeholder: t_key('IndependentWindowLayoutHeight') })
            .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL).borderRadius(8)
            .layoutWeight(1).margin({ left: 4 })
            .onChange((v: string): void => { this.layoutHText = v; })
        }.width('100%').margin({ top: 6 })
      }

      this.btn_row(t_key('AdvancedSettings'), 'advanced_settings')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ bottom: 24 })
  }

  @Builder
  wireless_settings_block() {
    Column() {
      Text(t_key('WirelessReceiverTitle'))
        .fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.themePalette().TEXT)
        .width('100%').margin({ top: 12, bottom: 6 })
      this.check_row(t_key('WirelessServiceAlwaysOn'), this.wirelessAutoStart, true, 'wirelessAutoStart')

      MaterialSelect({
        options: WIRELESS_PROFILE_OPTIONS,
        selectedIndex: this.wirelessProfile,
        onSelect: (index: number): void => { this.wirelessProfile = index; },
      }).margin({ top: 4 })
      this.opt_line(t_key('WirelessResolutionHelp'))

      Text(t_key('WirelessReceiverNameLabel')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ top: 6, bottom: 4 })
      TextInput({ text: this.wirelessName, placeholder: t_key('WirelessReceiverNameLabel') })
        .fontSize(12).fontColor(this.themePalette().TEXT)
        .backgroundColor(this.themePalette().CONTROL_FILL)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT })
        .borderRadius(8)
        .onChange((v: string): void => { this.wirelessName = v; })

      Text(t_key('WirelessRaopPortLabel')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ top: 8, bottom: 4 })
      TextInput({ text: this.wirelessRaopPort, placeholder: '5001' })
        .fontSize(12).fontColor(this.themePalette().TEXT)
        .backgroundColor(this.themePalette().CONTROL_FILL)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT })
        .borderRadius(8)
        .onChange((v: string): void => { this.wirelessRaopPort = v; this.save_ui_pref('wirelessRaopPort', v); })
      this.opt_line(t_key('WirelessRaopPortHelp'))

      Button(t_key('ApplyWirelessSettings'))
        .fontSize(13).fontColor(this.themePalette().TEXT)
        .backgroundColor(this.themePalette().CONTROL_FILL)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT })
        .borderRadius(12)
        .width('100%').height(40)
        .margin({ top: 10 })
        .enabled(!this.airplayTransitioning)
        .onClick((): void => { this.apply_wireless(); })

      Row() {
        Ellipse().width(6).height(6).fill(this.airplay_running() ? this.themePalette().SUCCESS : this.themePalette().MUTED_TEXT)
        Text(this.wireless_applied_text()).fontSize(12).fontColor(this.themePalette().MUTED_TEXT).margin({ left: 8 }).layoutWeight(1)
      }
      .width('100%').margin({ top: 8 })
    }
    .width('100%')
  }

  @Builder
  settings_control_page() {
    Column() {
      this.sec_title(t_key('ControlInputTitle'))
      Row() {
        MaterialSelect({
          options: this.control_input_mode_options(),
          selectedIndex: this.controlInputModeIdx,
          onSelect: (index: number): void => {
            this.controlInputModeIdx = index;
            this.save_ui_pref('controlInputModeIdx', index);
          },
        }).layoutWeight(1)
        Stack({ alignContent: Alignment.Center }) {
          Text('i').fontSize(12).fontColor(this.themePalette().ACCENT).fontWeight(FontWeight.Bold)
        }
        .width(28).height(28).borderRadius(14)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT })
        .margin({ left: 8 })
        .onClick((): void => { this.do_action('control_input_info'); })
      }
      .width('100%')
      this.opt_line(t_key('ControlInputCameraWarning'))
      this.btn_row(t_key('ControlInputReconnect'), 'control_reconnect')

      this.section_divider()
      this.sec_title(t_key('MirroringAutoControlTitle'))
      MaterialSelect({
        options: this.mirroring_auto_options(),
        selectedIndex: this.mirroringAutoControlMode,
        onSelect: (index: number): void => {
          this.mirroringAutoControlMode = index;
          this.save_ui_pref('mirroringAutoControlMode', index);
          this.autoControlSessionTried = false;
          this.apply_mirroring_auto_control();
        },
      })
      this.opt_line(t_key('MirroringAutoControlDescription'))

      this.section_divider()
      this.sec_title(t_key('FlowTitle'))
      this.opt_line(t_key('FlowHelp'))
      Row() {
        FluentSymbol({ iconName: 'Play20', iconSize: 16, iconColor: this.themePalette().TEXT })
        Text(t_key('FlowOpen')).fontSize(13).fontColor(this.themePalette().TEXT).margin({ left: 8 })
      }
      .justifyContent(FlexAlign.Center).width('100%').height(40)
      .backgroundColor(this.themePalette().CONTROL_FILL)
      .border({ width: 1, color: this.themePalette().BORDER_SOFT })
      .borderRadius(12).margin({ top: 6 })
      .onClick((): void => { this.do_action('flow_open'); })

      this.section_divider()
      this.sec_title(t_key('PreviewInputTitle'))
      Column() {
        this.check_row(t_key('FrameButtonsLabel'), this.previewFrameButtons, true, 'previewFrameButtons')
        this.opt_line(t_key('FrameButtonsDescription'))
        Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ top: 4, bottom: 4 })
        this.check_row(t_key('BackgroundPreviewInput'), this.previewBackgroundInput, true, 'previewBackgroundInput')
        this.opt_line(t_key('BackgroundPreviewInputDescription'))
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      this.section_divider()
      this.sec_title(t_key('SettingsKeyboard'))
      this.opt_line(t_key('NativeKeyboardDescription'))
      Row() {
        Button(this.nativeKeyboardShown ? t_key('NativeKeyboardShown') : t_key('NativeKeyboardHidden'))
          .fontSize(12).fontColor(this.themePalette().TEXT)
          .backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT })
          .borderRadius(12).height(40).layoutWeight(1).margin({ right: 4 })
          .onClick((): void => { this.do_action('toggle_native_keyboard'); })
        Button(t_key('OpenShortcutSettings'))
          .fontSize(12).fontColor(this.themePalette().TEXT)
          .backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT })
          .borderRadius(12).height(40).layoutWeight(1).margin({ left: 4 })
          .onClick((): void => { this.do_action('shortcut_settings'); })
      }
      .width('100%').margin({ top: 6 })

      this.section_divider()
      this.sec_title(t_key('MappingTitle'))
      this.opt_line(t_key('MappingDescription'))
      Row() {
        FluentSymbol({ iconName: 'Keyboard20', iconSize: 16, iconColor: this.themePalette().TEXT })
        Text(t_key('MappingManage')).fontSize(13).fontColor(this.themePalette().TEXT).margin({ left: 8 })
      }
      .justifyContent(FlexAlign.Center).width('100%').height(40)
      .backgroundColor(this.themePalette().CONTROL_FILL)
      .border({ width: 1, color: this.themePalette().BORDER_SOFT })
      .borderRadius(12).margin({ top: 6 })
      .onClick((): void => { this.do_action('keyboard_mapping'); })

      this.section_divider()
      this.sec_title(t_key('ClipboardGroup'))
      Column() {
        this.check_row(t_key('ClipboardAutoSyncToWindows'), this.clipboardAutoSync, true, 'clipboardAutoSync')
        this.check_row(t_key('ImageClipboard'), this.clipboardImageCopy, true, 'clipboardImageCopy')
        this.opt_line(t_key('ImageHelp'))
        Row() {
          Button(t_key('PushImage'))
            .fontSize(12).fontColor(this.themePalette().TEXT)
            .backgroundColor(this.themePalette().CONTROL_FILL)
            .border({ width: 1, color: this.themePalette().BORDER_SOFT })
            .borderRadius(12).height(38).layoutWeight(1).margin({ right: 4 })
            .onClick((): void => { this.do_action('clipboard_push'); })
          Button(t_key('PullImage'))
            .fontSize(12).fontColor(this.themePalette().TEXT)
            .backgroundColor(this.themePalette().CONTROL_FILL)
            .border({ width: 1, color: this.themePalette().BORDER_SOFT })
            .borderRadius(12).height(38).layoutWeight(1).margin({ left: 4 })
            .onClick((): void => { this.do_action('clipboard_pull'); })
        }.width('100%').margin({ top: 6 })
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      this.section_divider()
      this.sec_title(t_key('BluetoothPointerModeTitle'))
      MaterialSelect({
        options: [
          { value: t_key('BluetoothModeHidden') },
          { value: t_key('BluetoothModeVisual') },
          { value: t_key('BluetoothModeAbsolute') },
        ],
        selectedIndex: this.bluetoothPointerMode,
        onSelect: (index: number): void => {
          this.bluetoothPointerMode = index;
          this.save_ui_pref('bluetoothPointerMode', index);
        },
      })
      this.opt_line(this.bluetoothPointerHint())

      this.section_divider()
      this.sec_title(t_key('SettingsMouseDirection'))
      this.opt_line(t_key('DeviceControlSettingsScope'))
      this.opt_line(t_key('SettingsScopeMouseDirection'))
      this.opt_line(t_key('BluetoothMouseDirectionHelp'))
      Row() {
        Column() {
          Text(t_key('BluetoothPortraitMouseDirection')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ bottom: 4 })
          MaterialSelect({
            options: this.bluetooth_direction_options(),
            selectedIndex: this.mousePortraitDir,
            onSelect: (index: number): void => { this.mousePortraitDir = index; },
          })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1).margin({ right: 4 })
        Column() {
          Text(t_key('BluetoothLandscapeMouseDirection')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ bottom: 4 })
          MaterialSelect({
            options: this.bluetooth_direction_options(),
            selectedIndex: this.mouseLandscapeDir,
            onSelect: (index: number): void => { this.mouseLandscapeDir = index; },
          })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1).margin({ left: 4 })
      }.width('100%').margin({ top: 6 })
      Row() {
        this.check_row(t_key('BluetoothReverseHorizontal'), this.mouseReverseH, true, 'mouseReverseH')
        this.check_row(t_key('BluetoothReverseVertical'), this.mouseReverseV, true, 'mouseReverseV')
      }.width('100%')
      this.btn_row(t_key('SettingsApplyMouseDirection'), 'apply_mouse_direction')

      this.section_divider()
      this.sec_title(t_key('SettingsBluetoothMouse'))
      this.opt_line(t_key('DeviceControlSettingsScope'))
      Row() {
        Text(t_key('BluetoothMouseSensitivity')).fontSize(12).fontColor(this.themePalette().TEXT).layoutWeight(1)
        Text(String(this.bluetoothSensitivity) + '%').fontSize(12).fontColor(this.themePalette().MUTED_TEXT)
      }.width('100%')
      Slider({ value: this.bluetoothSensitivity, min: 20, max: 300, step: 5 })
        .selectedColor(this.themePalette().ACCENT)
        .onChange((value: number, mode: SliderChangeMode): void => {
          this.bluetoothSensitivity = value;
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            ReverseControlInput.shared().setSensitivity(value);
            this.save_ui_pref('bluetoothSensitivity', value);
          }
        })
        .width('100%')
      Row() {
        Text(t_key('BluetoothWheelSensitivity')).fontSize(12).fontColor(this.themePalette().TEXT).layoutWeight(1)
        Text(String(this.bluetoothWheelSensitivity) + '%').fontSize(12).fontColor(this.themePalette().MUTED_TEXT)
      }.width('100%').margin({ top: 6 })
      Slider({ value: this.bluetoothWheelSensitivity, min: 20, max: 300, step: 5 })
        .selectedColor(this.themePalette().ACCENT)
        .onChange((value: number, mode: SliderChangeMode): void => {
          this.bluetoothWheelSensitivity = value;
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.save_ui_pref('bluetoothWheelSensitivity', value);
          }
        })
        .width('100%')
      this.btn_row(t_key('SettingsApplyBluetoothSensitivity'), 'apply_bt_sensitivity')
      this.check_row(t_key('WheelZoom'), this.wheelZoomEnabled, true, 'wheelZoom')
      this.opt_line(t_key('WheelHelp'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ bottom: 24 })
  }

  @Builder
  settings_application_page() {
    Column() {
      this.sec_title(t_key('AppPreferencesTitle'))
      Column() {
        this.pref_row(t_key('LanguageToolTip'), this.safe_label(this.language_labels(), language_display_index(this.languageIndex)),
          this.language_labels(), language_display_index(this.languageIndex), 'language')
        Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 8, right: 8 })
        this.pref_row(t_key('ThemeTitle'), this.safe_label(this.theme_labels(), this.themeIndex),
          this.theme_labels(), this.themeIndex, 'theme')
        Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 8, right: 8 })
        this.pref_row(t_key('ApplicationModeLabel'),
          this.appModeTray ? t_key('ApplicationModeTray') : this.safe_label(this.app_mode_labels(), this.appMode),
          this.app_mode_labels(), this.appModeTray ? 2 : this.appMode, 'appMode')
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      Column() {
        this.check_row(t_key('HideInterfaceDescriptionsLabel'), this.hideInterfaceDescriptions, true, 'hideInterfaceDescriptions')
        Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 8, right: 8 })
        this.check_row(t_key('HidePreviewToolbarLabel'), this.hidePreviewToolbar, true, 'hidePreviewToolbar')
        Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 8, right: 8 })
        this.check_row(t_key('HidePreviewStatusBarLabel'), this.hidePreviewStatusBar, true, 'hidePreviewStatusBar')
      }
      .width('100%').padding(8).margin({ top: 10 }).borderRadius(12)
      .border({ width: 1, color: this.themePalette().BORDER_SOFT })

      Row() {
        Button(t_key('ToolbarCustomize'))
          .fontSize(12).fontColor(this.themePalette().TEXT)
          .backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT })
          .borderRadius(12).height(40).layoutWeight(1).margin({ right: 4 })
          .onClick((): void => { this.open_toolbar_customize(false); })
        Button(t_key('StatusBarCustomize'))
          .fontSize(12).fontColor(this.themePalette().TEXT)
          .backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT })
          .borderRadius(12).height(40).layoutWeight(1).margin({ left: 4 })
          .onClick((): void => { this.open_toolbar_customize(true); })
      }
      .width('100%').margin({ top: 8 })
      this.opt_line(this.app_mode_visibility_hint())
      this.status_line(this.settingsStatus)

      this.section_divider()
      this.sec_title(t_key('MainPreviewAppearanceTitle'))
      Column() {
        this.check_row(t_key('MainPreviewRoundedCorners'), this.mainPreviewRoundedCorners, true, 'mainPreviewRoundedCorners')
        Divider().color(this.themePalette().CONTROL_DIVIDER).margin({ left: 8, right: 8 })
        this.check_row(t_key('MainPreviewPhoneFrame'), this.mainPreviewPhoneFrame, this.mainPreviewRoundedCorners, 'mainPreviewPhoneFrame')
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      this.section_divider()
      this.sec_title(t_key('IndependentPreviewAppearanceTitle'))
      Column() {
        this.check_row(t_key('MainPreviewPhoneFrame'), false, false, 'noop_frame')
        this.opt_line(t_key('ProjectionPhoneFrameHelp'))
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })
      Text(t_key('PreviewDeviceFrameColorLabel')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ top: 8, bottom: 4 })
      this.opt_line(t_key('PreviewDeviceFrameColorHelp'))
      MaterialSelect({
        options: this.frame_color_options(),
        selectedIndex: this.projectionFrameColorIdx,
        onSelect: (index: number): void => { this.projectionFrameColorIdx = index; this.save_ui_pref('projectionFrameColorIdx', index); },
      })

      this.section_divider()
      this.sec_title(t_key('UsbDeviceStatusTitle'))
      Column() {
        this.opt_line(t_key('UsbHealthTitle'))
        this.opt_line(t_key('UsbHealthDescription'))
        Row() {
          Button(t_key('UsbHealthRefresh'))
            .fontSize(12).fontColor(this.themePalette().TEXT)
            .backgroundColor(this.themePalette().CONTROL_FILL)
            .border({ width: 1, color: this.themePalette().BORDER_SOFT })
            .borderRadius(12).height(32)
            .onClick((): void => { this.refresh(); })
          Text(this.driverState).fontSize(12).fontColor(this.themePalette().MUTED_TEXT).margin({ left: 10 }).layoutWeight(1).maxLines(1)
        }.width('100%').margin({ top: 6 })
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      this.section_divider()
      this.sec_title(t_key('FileDropBehavior'))
      MaterialSelect({
        options: [
          { value: t_key('FileDropSharedFiles') },
          { value: t_key('FileDropNekoDrop') },
          { value: t_key('LanSession') },
        ],
        selectedIndex: this.fileDropBehavior,
        onSelect: (index: number): void => { this.fileDropBehavior = index; this.save_ui_pref('fileDropBehavior', index); },
      })
      if (this.fileDropBehavior === 2) {
        this.btn_row(t_key('TransferTitle'), 'open_transfer_window')
      } else if (this.fileDropBehavior === 1) {
        this.opt_line(t_key('NekoDropUsage'))
        Row() {
          Button(t_key('NekoDropAuto'))
            .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
            .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12).height(36)
            .layoutWeight(1).margin({ right: 4 })
            .onClick((): void => { this.do_action('nekodrop_auto'); })
          Button(t_key('NekoDropBrowse'))
            .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
            .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12).height(36)
            .layoutWeight(1).margin({ left: 4 })
            .onClick((): void => { this.do_action('nekodrop_browse'); })
        }.width('100%').margin({ top: 6 })
      }

      this.section_divider()
      this.sec_title(t_key('IpaProfilesTitle'))
      this.btn_row(t_key('IpaManageProfiles'), 'ipa_profiles')

      this.section_divider()
      this.sec_title(t_key('NetworkProxyTitle'))
      this.opt_line(t_key('NetworkProxyModeLabel'))
      MaterialSelect({
        options: [
          { value: t_key('NetworkProxyModeDefault') },
          { value: t_key('NetworkProxyModeDirect') },
          { value: t_key('NetworkProxyModeManual') },
        ],
        selectedIndex: this.networkProxyMode,
        onSelect: (index: number): void => { this.networkProxyMode = index; this.save_ui_pref('networkProxyMode', index); },
      })
      Text(t_key('NetworkProxyAddressLabel')).fontSize(12).fontColor(this.themePalette().TEXT).margin({ top: 8, bottom: 4 })
      TextInput({ text: this.networkProxyAddress, placeholder: t_key('NetworkProxyAddressLabel') })
        .fontSize(12).fontColor(this.themePalette().TEXT)
        .backgroundColor(this.themePalette().CONTROL_FILL)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT })
        .borderRadius(8).enabled(false)
      this.opt_line(t_key('NetworkProxyAddressHelp'))
      this.opt_line(t_key('NetworkProxyRestartHelp'))

      this.section_divider()
      this.sec_title(t_key('SettingsMaintenance'))
      this.btn_row(t_key('SetupReopen'), 'setup_reopen')
      this.btn_row(t_key('AboutTitle'), 'about_open')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ bottom: 24 })
  }

  @Builder
  section_divider() {
    Column()
      .width('100%')
      .height(1)
      .backgroundColor(this.themePalette().BORDER_SOFT)
      .margin({ top: 14, bottom: 14 })
  }

  // ───────────────────── 右侧第三抽屉：DeviceHubPanel ─────────────────────

  @Builder
  device_hub_panel() {
    Column() {
      // Row 0: Hub 标题 + HeaderRefresh / HeaderMore / CloseHubButton
      Row() {
        Text(t_key('DeviceHubPanelTitle'))
          .fontSize(14).fontWeight(600).fontColor(this.themePalette().TEXT).layoutWeight(1).maxLines(1)

        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'ArrowClockwise20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(32).height(32).borderRadius(8).margin({ right: 4 }).hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.refresh(); })

        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'MoreHorizontal20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(32).height(32).borderRadius(8).margin({ right: 4 }).hoverEffect(HoverEffect.Highlight)
        .bindMenu([
          { value: t_key('DeviceHubPanelInstallApp'), action: (): void => { this.send_files_to_device_flow(); } },
          { value: t_key('DeviceHubPanelInstallProfile'), action: (): void => { this.missing_backend(t_key('DeviceHubPanelInstallProfile')); } },
          { value: t_key('DeviceHubExportCrashes'), action: (): void => { this.missing_backend(t_key('DeviceHubExportCrashes')); } },
          { value: t_key('DeviceHubRefresh'), action: (): void => { this.refresh(); } },
        ])

        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'Dismiss20', iconSize: 16, iconColor: this.themePalette().TEXT })
        }
        .width(32).height(32).borderRadius(8).hoverEffect(HoverEffect.Highlight)
        .onClick((): void => { this.showDeviceHubPanel = false; })
      }
      .width('100%')

      // Row 1: DeviceSummary
      Column() {
        Text(this.has_device() ? (t_key('DeviceHubPanelConnected') + ' · ' + this.current_device_label()) : t_key('DeviceHubPanelNoDevice'))
          .fontSize(12).fontColor(this.themePalette().TEXT).width('100%')
        Text(t_key('DeviceHubPanelFollowsSelection'))
          .fontSize(11).fontColor(this.themePalette().MUTED_TEXT).width('100%').margin({ top: 2 })
      }
      .width('100%').alignItems(HorizontalAlign.Start).margin({ top: 8, bottom: 8 })

      // Row 2: PageTabs（6 等宽）
      Row() {
        this.hub_tab(t_key('DeviceHubPanelInfoTab'), 0)
        this.hub_tab(t_key('DeviceHubApplications'), 1)
        this.hub_tab(t_key('DeviceHubProfiles'), 2)
        this.hub_tab(t_key('DeviceHubPanelFilesTab'), 3)
        this.hub_tab(t_key('DeviceHubPanelLogsTab'), 4)
        this.hub_tab(t_key('DeviceHubPanelControlsTab'), 5)
      }
      .width('100%').margin({ bottom: 10 })

      // Row 3: 内容区（未连接设备显示 ConnectionPrompt，已连接显示 6 页之一）
      if (!this.has_device()) {
        Scroll() {
          this.hub_connection_prompt()
        }
        .width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
      } else {
        Scroll() {
          Column() {
            if (this.deviceHubTab === 0) {
              this.hub_info_page()
            } else if (this.deviceHubTab === 1) {
              this.hub_apps_page()
            } else if (this.deviceHubTab === 2) {
              this.hub_profiles_page()
            } else if (this.deviceHubTab === 3) {
              this.hub_files_toolbar()
              this.hub_files_page()
            } else if (this.deviceHubTab === 4) {
              this.hub_logs_page()
            } else {
              this.hub_controls_page()
            }
          }
          .width('100%')
        }
        .width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
      }

      // Row 4: 底部 StatusText
      Text(this.hub_status_text())
        .fontSize(11).fontColor(this.themePalette().MUTED_TEXT).width('100%')
        .margin({ top: 8 }).maxLines(2)
    }
    .width(316)
    .height('100%')
    .padding(16)
    .backgroundColor(this.themePalette().CONTROL_FILL)
    .borderRadius(16)
    .border({ width: 1, color: this.themePalette().BORDER_SOFT })
  }

  @Builder
  hub_tab(label: string, idx: number) {
    Column() {
      Text(label)
        .fontSize(11)
        .fontWeight(this.deviceHubTab === idx ? 600 : FontWeight.Normal)
        .fontColor(this.deviceHubTab === idx ? this.themePalette().TEXT : this.themePalette().MUTED_TEXT)
        .textAlign(TextAlign.Center).maxLines(1)
      Divider()
        .color(this.deviceHubTab === idx ? this.themePalette().ACCENT : Color.Transparent)
        .strokeWidth(2).width('60%')
    }
    .height(40)
    .justifyContent(FlexAlign.SpaceBetween)
    .padding({ top: 6 })
    .layoutWeight(1)
    .onClick((): void => { this.deviceHubTab = idx; })
  }

  @Builder
  hub_connection_prompt() {
    Column() {
      Row() {
        FluentSymbol({ iconName: 'PhoneDesktop24', iconSize: 20, iconColor: this.themePalette().MUTED_TEXT })
        Text(this.selectedUdid.length > 0 ? t_key('DeviceHubPanelOffline') : t_key('DeviceHubPanelNoDevice'))
          .fontSize(13).fontWeight(600).fontColor(this.themePalette().TEXT).margin({ left: 8 }).layoutWeight(1)
      }.width('100%').margin({ bottom: 8 })
      Text(t_key('DeviceHubPanelChooseFromSidebar'))
        .fontSize(12).fontColor(this.themePalette().MUTED_TEXT).width('100%')
      Button(t_key('DeviceHubPrepare'))
        .fontSize(12).fontColor(this.themePalette().TEXT)
        .backgroundColor(this.themePalette().CONTROL_FILL)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT })
        .borderRadius(12).margin({ top: 10 }).width('100%')
        .onClick((): void => { this.refresh(); })
    }
    .width('100%').padding(12).borderRadius(12)
    .backgroundColor(this.themePalette().PREVIEW_PANEL_ALT)
    .border({ width: 1, color: this.themePalette().BORDER_SOFT })
  }

  @Builder
  hub_kv(key: string, val: string) {
    Row() {
      Text(key).fontSize(12).fontColor(this.themePalette().MUTED_TEXT).layoutWeight(1)
      Text(val).fontSize(12).fontColor(this.themePalette().TEXT).textAlign(TextAlign.End).maxLines(1).layoutWeight(2)
    }
    .width('100%').padding({ top: 5, bottom: 5 })
    .border({ width: { bottom: 1 }, color: this.themePalette().CONTROL_DIVIDER })
  }

  @Builder
  hub_info_page() {
    Column() {
      this.sec_title(t_key('DeviceHubPanelDeviceDetails'))
      Text(t_key('DeviceHubScreenState')).fontSize(12).fontColor(this.themePalette().MUTED_TEXT).width('100%').margin({ bottom: 4 })
      Text(this.is_streaming() || this.airplay_mirroring() ? t_key('DeviceHubPanelMediaRunning') : t_key('DeviceHubPanelMediaStopped'))
        .fontSize(12).fontColor(this.themePalette().TEXT).width('100%').margin({ bottom: 8 })

      Column() {
        this.hub_kv(t_key('DeviceHubPanelField_DeviceName'), this.current_device_label())
        this.hub_kv(t_key('DeviceHubPanelField_ProductType'), this.selectedModel.length > 0 ? this.selectedModel : '—')
        this.hub_kv(t_key('DeviceHubPanelField_ProductVersion'), this.selectedOs.length > 0 ? this.selectedOs : '—')
        this.hub_kv(t_key('DeviceHubPanelField_UniqueDeviceID'), this.selectedUdid)
      }
      .width('100%').padding(8).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })
      this.opt_line(t_key('DeviceHubPanelInfoHint'))

      this.section_divider()
      this.sec_title(t_key('DeviceHubPanelDiagnostics'))
      Row() {
        Button(t_key('DeviceHubCapabilities'))
          .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12).height(34)
          .layoutWeight(1).margin({ right: 4 })
          .onClick((): void => { this.do_action('hub_capabilities'); })
        Button(t_key('DeviceHubTunnel'))
          .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12).height(34)
          .layoutWeight(1).margin({ left: 4 })
          .onClick((): void => { this.do_action('hub_tunnel'); })
      }.width('100%')
      this.hub_kv(t_key('DeviceHubPanelBattery'), '—')
      this.hub_kv('UDID', this.selectedUdid.length > 12 ? this.selectedUdid.substring(0, 12) + '…' : this.selectedUdid)
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  hub_apps_page() {
    Column() {
      Stack({ alignContent: Alignment.Start }) {
        TextInput({ text: this.appSearchText, placeholder: t_key('DeviceHubPanelSearchApps') })
          .fontSize(12).fontColor(this.themePalette().TEXT)
          .backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT })
          .borderRadius(8).height(36)
          .onChange((v: string): void => { this.appSearchText = v; })
      }
      .width('100%')

      Row() {
        MaterialSelect({
          options: [
            { value: t_key('DeviceHubAllApps') },
            { value: t_key('DeviceHubUserApps') },
            { value: t_key('DeviceHubSystemApps') },
            { value: t_key('DeviceHubDeveloperApps') },
            { value: t_key('DeviceHubClipApps') },
            { value: t_key('DeviceHubProcesses') },
          ],
          selectedIndex: this.appFilterIndex,
          onSelect: (index: number): void => { this.appFilterIndex = index; },
        }).layoutWeight(1)
      }
      .width('100%').margin({ top: 8 })
      this.check_row(t_key('DeviceHubPanelHiddenApps'), this.appIncludeHidden, true, 'appIncludeHidden')

      Column() {
        Text(t_key('DeviceHubPanelNoResults')).fontSize(13).fontColor(this.themePalette().TEXT).textAlign(TextAlign.Center)
        Text(t_key('DeviceHubPanelSearchEmptyHint')).fontSize(12).fontColor(this.themePalette().MUTED_TEXT)
          .textAlign(TextAlign.Center).margin({ top: 6 })
        Button(t_key('DeviceHubPanelResetFilters'))
          .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12)
          .margin({ top: 10 })
          .onClick((): void => { this.appSearchText = ''; this.appFilterIndex = 0; this.appIncludeHidden = false; })
        Button(t_key('DeviceHubPanelInstallApp'))
          .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12)
          .margin({ top: 8 })
          .onClick((): void => { this.send_files_to_device_flow(); })
      }
      .width('100%').padding(12).margin({ top: 8 }).borderRadius(12)
      .border({ width: 1, color: this.themePalette().BORDER_SOFT })

      Text(t_key('DeviceHubPanelAppCount').replace('{0}', '0').replace('{1}', '0'))
        .fontSize(11).fontColor(this.themePalette().MUTED_TEXT).margin({ top: 8 })
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  hub_profiles_page() {
    Column() {
      Text(t_key('DeviceHubPanelNoProfiles')).fontSize(13).fontColor(this.themePalette().TEXT).textAlign(TextAlign.Center)
      Text(t_key('DeviceHubPanelProfilesEmptyHint')).fontSize(12).fontColor(this.themePalette().MUTED_TEXT)
        .textAlign(TextAlign.Center).margin({ top: 6 })
      Button(t_key('DeviceHubPanelInstallProfile'))
        .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12)
        .margin({ top: 10 })
        .onClick((): void => { this.missing_backend(t_key('DeviceHubPanelInstallProfile')); })
    }
    .width('100%').padding(12).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })
  }

  @Builder
  hub_files_toolbar() {
    Column() {
      Row() {
        Button(t_key('DeviceHubPanelImportFiles'))
          .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12).height(34)
          .layoutWeight(1).margin({ right: 4 })
          .onClick((): void => { this.send_files_to_device_flow(); })
        MaterialSelect({
          options: [
            { value: t_key('DeviceHubPanelMediaFiles') },
            { value: t_key('DeviceHubPanelCrashFiles') },
          ],
          selectedIndex: this.hubFileRoot,
          onSelect: (index: number): void => { this.hubFileRoot = index; this.hubFilePath = '/'; },
        }).layoutWeight(1)
      }.width('100%')

      Row() {
        Button('↑')
          .fontSize(14).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(8).width(32).height(32)
          .onClick((): void => { this.hubFilePath = '/'; })
        TextInput({ text: this.hubFilePath })
          .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .borderRadius(8).height(32).layoutWeight(1).margin({ left: 6, right: 6 })
          .onChange((v: string): void => { this.hubFilePath = v; })
        Button(t_key('DeviceHubBrowse'))
          .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(8).height(32)
          .onClick((): void => { this.launch_subwindow((ctx: common.Context): void => { open_file_manager(ctx); }); })
      }.width('100%').margin({ top: 8, bottom: 8 })
    }.width('100%')
  }

  @Builder
  hub_files_page() {
    Column() {
      Column() {
        Text(t_key('DeviceHubPanelEmptyFolder')).fontSize(13).fontColor(this.themePalette().TEXT).textAlign(TextAlign.Center)
        Text(t_key('DeviceHubPanelFilesEmptyHint')).fontSize(12).fontColor(this.themePalette().MUTED_TEXT)
          .textAlign(TextAlign.Center).margin({ top: 6 })
      }
      .width('100%').padding(12).borderRadius(12).border({ width: 1, color: this.themePalette().BORDER_SOFT })

      Button(t_key('DeviceHubPanelLoadMore'))
        .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12)
        .margin({ top: 8 })
        .onClick((): void => { this.launch_subwindow((ctx: common.Context): void => { open_file_manager(ctx); }); })
    }.width('100%')
  }

  @Builder
  hub_logs_page() {
    Column() {
      Row() {
        Button(t_key('DeviceHubStartLog'))
          .fontSize(11).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12).height(32)
          .layoutWeight(1).margin({ right: 4 })
          .onClick((): void => { this.missing_backend(t_key('DeviceHubStartLog')); })
        Button(t_key('DeviceHubStopLog'))
          .fontSize(11).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
          .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(12).height(32)
          .layoutWeight(1).margin({ right: 4 })
          .onClick((): void => { this.missing_backend(t_key('DeviceHubStopLog')); })
        Stack({ alignContent: Alignment.Center }) {
          FluentSymbol({ iconName: 'Save20', iconSize: 15, iconColor: this.themePalette().TEXT })
        }
        .width(32).height(32).borderRadius(8).backgroundColor(this.themePalette().CONTROL_FILL)
        .onClick((): void => { this.missing_backend(t_key('DeviceHubSaveLog')); })
      }.width('100%')
      this.check_row(t_key('DeviceHubPanelFollowLogs'), this.logFollowEnabled, true, 'logFollowEnabled')
      TextInput({ text: this.logSearchText, placeholder: t_key('DeviceHubPanelFilterLogs') })
        .fontSize(12).fontColor(this.themePalette().TEXT).backgroundColor(this.themePalette().CONTROL_FILL)
        .border({ width: 1, color: this.themePalette().BORDER_SOFT }).borderRadius(8).height(34)
        .margin({ top: 4, bottom: 8 })
        .onChange((v: string): void => { this.logSearchText = v; })

      Column() {
        Text(t_key('DeviceHubPanelLogsIdle')).fontSize(13).fontColor(this.themePalette().TEXT).textAlign(TextAlign.Center)
        Text(t_key('DeviceHubPanelLogHint')).fontSize(12).fontColor(this.themePalette().MUTED_TEXT)
          .textAlign(TextAlign.Center).margin({ top: 6 })
      }
      .width('100%').height(180).justifyContent(FlexAlign.Center).padding(12).borderRadius(12)
      .backgroundColor(this.themePalette().PREVIEW_PANEL_ALT)
      .border({ width: 1, color: this.themePalette().BORDER_SOFT })
    }.width('100%')
  }

  @Builder
  hub_controls_page() {
    Column() {
      Text(t_key('DeviceHubPanelControlsHint')).fontSize(12).fontColor(this.themePalette().MUTED_TEXT).margin({ bottom: 8 })

      this.sec_title(t_key('DeviceHubPanelPower'))
      Column() {
        this.btn_row(t_key('DeviceHubSleep'), 'hub_sleep')
        this.btn_row(t_key('DeviceHubRestart'), 'hub_restart')
        this.btn_row(t_key('DeviceHubShutdown'), 'hub_shutdown')
      }.width('100%')

      this.section_divider()
      this.sec_title(t_key('DeviceHubPanelPhoneButtons'))
      Column() {
        this.btn_row(t_key('DeviceHubHome'), 'hub_home')
        this.btn_row(t_key('DeviceHubVolumeUp'), 'hub_vol_up')
        this.btn_row(t_key('DeviceHubVolumeDown'), 'hub_vol_down')
      }.width('100%')

      this.section_divider()
      this.sec_title(t_key('DeviceHubPhoneSettings'))
      Column() {
        this.btn_row(t_key('DeviceHubReadSettings'), 'hub_read_settings')
      }.width('100%')
    }.width('100%')
  }

  // ── 辅助普通方法（build / @Builder 内不声明局部变量）──

  private safe_label(list: string[], idx: number): string {
    if (list.length === 0) return '';
    const i: number = Math.max(0, Math.min(idx, list.length - 1));
    return list[i];
  }

  private make_menu(labels: string[], selected: number, onPick: (index: number) => void): HubMenuActionItem[] {
    return labels.map((label: string, idx: number): HubMenuActionItem => {
      const item: HubMenuActionItem = {
        value: (idx === selected ? '✓ ' : '') + label,
        action: (): void => { onPick(idx); }
      };
      return item;
    });
  }

  private language_labels(): string[] {
    return language_options().map((o: SelectOption): string => String(o.value));
  }

  private theme_labels(): string[] {
    return theme_options().map((o: SelectOption): string => String(o.value));
  }

  private app_mode_labels(): string[] {
    return this.application_mode_options().map((o: SelectOption): string => String(o.value));
  }

  private bluetooth_direction_options(): SelectOption[] {
    return [
      { value: t_key('BluetoothMouseDirectionUp') },
      { value: t_key('BluetoothMouseDirectionRight') },
      { value: t_key('BluetoothMouseDirectionDown') },
      { value: t_key('BluetoothMouseDirectionLeft') },
    ];
  }

  private frame_color_options(): SelectOption[] {
    const keys: string[] = [
      'DeviceFrameColorAuto', 'DeviceFrameColor_black', 'DeviceFrameColor_white',
      'DeviceFrameColor_gold', 'DeviceFrameColor_silver', 'DeviceFrameColor_black-titanium',
      'DeviceFrameColor_white-titanium', 'DeviceFrameColor_natural-titanium',
    ];
    return keys.map((k: string): SelectOption => ({ value: t_key(k) }));
  }

  private bluetoothPointerHint(): string {
    if (this.bluetoothPointerMode === 1) return t_key('BluetoothModeVisualHint');
    if (this.bluetoothPointerMode === 2) return t_key('BluetoothModeAbsoluteHint');
    return t_key('BluetoothModeHiddenHint');
  }

  private app_mode_visibility_hint(): string {
    if (this.appModeTray || this.appMode === 2) return t_key('ApplicationModeTrayVisibilityHint');
    if (this.appMode === 0) return t_key('ApplicationModeLightweightVisibilityHint');
    return '';
  }

  private hub_status_text(): string {
    if (!this.has_device()) return t_key('DeviceHubPanelReconnectHint');
    return t_key('DeviceHubPanelRecoveryShort');
  }

  private set_flag(tag: string, val: boolean): void {
    if (tag === 'frameInterpolation') {
      if (val) {
        this.frameInterpolationEnabled = false;
        this.missing_backend(t_key('FrameInterpolationLabel'));
      } else {
        this.frameInterpolationEnabled = false;
      }
      return;
    }
    if (tag === 'bluetoothObs') {
      if (val) {
        this.bluetoothObsEnabled = false;
        this.missing_backend(t_key('BluetoothObsEnable'));
      } else {
        this.bluetoothObsEnabled = false;
      }
      return;
    }
    if (tag === 'usbAutoMirroring') {
      this.usbAutoMirroring = val;
      this.save_ui_pref('usbAutoMirroring', val);
      if (val) this.missing_backend(t_key('UsbAutoMirroringTitle'));
      return;
    }
    if (tag === 'usbAutoPreview') {
      this.usbAutoPreview = val;
      this.save_ui_pref('usbAutoPreview', val);
      return;
    }
    if (tag === 'usbAutoVirtualCamera') {
      if (val) {
        this.usbAutoVirtualCamera = false;
        this.missing_backend(t_key('UsbAutoVirtualCameraTitle'));
      } else {
        this.usbAutoVirtualCamera = false;
      }
      return;
    }
    if (tag === 'wirelessAutoStart') {
      this.wirelessAutoStart = val;
      this.save_ui_pref('wirelessAutoStart', val);
      if (!val && this.airplay_running()) this.apply_wireless();
      else if (val && !this.airplay_running()) this.apply_wireless();
      return;
    }
    if (tag === 'audioRoute0' || tag === 'audioRoute1') {
      this.projectionAudioRoute = tag === 'audioRoute0' ? 0 : 1;
      this.audioEnabled = tag === 'audioRoute0';
      const res: number = setAudioEnabled(this.audioEnabled);
      if (res !== 0) this.settingsStatus = t_key('AudioStateUpdateFailed');
      return;
    }
    if (tag === 'hideInterfaceDescriptions') {
      this.hideInterfaceDescriptions = val;
      this.save_ui_pref('hideInterfaceDescriptions', val);
      return;
    }
    if (tag === 'hidePreviewToolbar') {
      this.hidePreviewToolbar = val;
      this.save_ui_pref('hidePreviewToolbar', val);
      return;
    }
    if (tag === 'hidePreviewStatusBar') {
      this.hidePreviewStatusBar = val;
      this.save_ui_pref('hidePreviewStatusBar', val);
      return;
    }
    if (tag === 'clipboardAutoSync' || tag === 'clipboardImageCopy') {
      if (val) this.missing_backend(t_key('ClipboardGroup'));
      if (tag === 'clipboardAutoSync') this.clipboardAutoSync = false; else this.clipboardImageCopy = false;
      return;
    }
    if (tag === 'projectionLipSync') {
      this.projectionLipSync = val;
      this.save_ui_pref('projectionLipSync', val);
      return;
    }
    if (tag === 'previewFrameButtons') {
      this.previewFrameButtons = val;
      this.save_ui_pref('previewFrameButtons', val);
      return;
    }
    if (tag === 'previewBackgroundInput') {
      this.previewBackgroundInput = val;
      this.save_ui_pref('previewBackgroundInput', val);
      return;
    }
    if (tag === 'mouseReverseH') { this.mouseReverseH = val; this.save_ui_pref('mouseReverseH', val); return; }
    if (tag === 'mouseReverseV') { this.mouseReverseV = val; this.save_ui_pref('mouseReverseV', val); return; }
    if (tag === 'wheelZoom') {
      this.wheelZoomEnabled = val;
      this.save_ui_pref('wheelZoomEnabled', val);
      return;
    }
    if (tag === 'mainPreviewRoundedCorners') {
      this.mainPreviewRoundedCorners = val;
      this.save_ui_pref('mainPreviewRoundedCorners', val);
      return;
    }
    if (tag === 'mainPreviewPhoneFrame') {
      this.mainPreviewPhoneFrame = val;
      this.save_ui_pref('mainPreviewPhoneFrame', val);
      return;
    }
    if (tag === 'appIncludeHidden') { this.appIncludeHidden = val; this.save_ui_pref('appIncludeHidden', val); return; }
    if (tag === 'logFollowEnabled') { this.logFollowEnabled = val; this.save_ui_pref('logFollowEnabled', val); return; }
  }

  private on_pref_pick(tag: string, idx: number): void {
    if (tag === 'language') {
      const dispIdx: number = Math.max(0, Math.min(idx, LANGUAGE_UI_ORDER.length - 1));
      const realIndex: number = LANGUAGE_UI_ORDER[dispIdx];
      set_language(realIndex);
      this.languageIndex = realIndex;
      this.langRevision = this.langRevision + 1;
              this.refresh_segment_tab_options();
      setTimeout((): void => { save_language_preference(realIndex); }, 0);
      return;
    }
    if (tag === 'theme') {
      save_theme_preference(idx);
      this.themeIndex = idx;
      AppStorage.setOrCreate(THEME_PREF_KEY, idx);
      recomputeThemeScheme();
      this.sync_system_color_mode();
      return;
    }
    if (tag === 'appMode') {
      if (idx === 2) {
        this.appModeTray = true;
        this.open_tray_panel_now();
      } else {
        this.appModeTray = false;
        this.appMode = idx;
      }
    }
  }

  private do_action(tag: string): void {
    if (tag === 'protocol_info') {
      this.launch_subwindow((ctx: common.Context): void => { open_projection_protocol_info(ctx); });
    } else if (tag === 'control_input_info') {
      this.launch_subwindow((ctx: common.Context): void => { open_control_input_mode_info(ctx, 0, 'ControlInputAutoHint'); });
    } else if (tag === 'control_reconnect') {
      if (this.has_device() && (this.is_streaming() || this.airplay_mirroring())) {
        this.show_reverse_control_status_now();
      } else {
        this.missing_backend(t_key('ControlInputReconnect'));
      }
    } else if (tag === 'flow_open') {
      const ctx: common.Context | null = this.appContext;
      if (ctx !== null) open_ocr_workflow(ctx);
    } else if (tag === 'shortcut_settings') {
      this.launch_subwindow((ctx: common.Context): void => { open_shortcut_settings(ctx); });
    } else if (tag === 'keyboard_mapping') {
      this.launch_subwindow((ctx: common.Context): void => { open_keyboard_mapping(ctx); });
    } else if (tag === 'toggle_native_keyboard') {
      this.missing_backend(t_key('NativeKeyboardDescription'));
    } else if (tag === 'clipboard_push' || tag === 'clipboard_pull') {
      this.missing_backend(t_key('ClipboardGroup'));
    } else if (tag === 'apply_mouse_direction') {
      this.settingsStatus = t_key('SettingsApplyMouseDirection');
      this.missing_backend(t_key('SettingsMouseDirection'));
    } else if (tag === 'apply_bt_sensitivity') {
      ReverseControlInput.shared().setSensitivity(this.bluetoothSensitivity);
    } else if (tag === 'advanced_settings') {
      this.launch_subwindow((ctx: common.Context): void => { open_advanced_settings(ctx, { width: 1280, height: 720, previewOnly: false }); });
    } else if (tag === 'open_transfer_window') {
      this.launch_subwindow((ctx: common.Context): void => { open_transfer_window(ctx); });
    } else if (tag === 'ipa_profiles') {
      const ctx: common.Context | null = this.appContext;
      if (ctx !== null) open_ipa_signing_profiles(ctx, this.selectedUdid);
    } else if (tag === 'setup_reopen') {
      this.launch_subwindow((ctx: common.Context): void => { open_first_run(ctx); });
    } else if (tag === 'about_open') {
      this.launch_subwindow((ctx: common.Context): void => { open_about(ctx, 0); });
    } else if (tag === 'layout_save_preset') {
      this.missing_backend(t_key('IndependentWindowLayoutSaveCurrent'));
    } else if (tag === 'nekodrop_auto' || tag === 'nekodrop_browse') {
      this.missing_backend(t_key('FileDropNekoDrop'));
    } else if (tag === 'hub_sleep' || tag === 'hub_restart' || tag === 'hub_shutdown' ||
               tag === 'hub_home' || tag === 'hub_vol_up' || tag === 'hub_vol_down' ||
               tag === 'hub_read_settings' || tag === 'hub_tunnel') {
      this.missing_backend(t_key('DeviceHubTitle'));
    } else if (tag === 'hub_capabilities') {
      this.settingsStatus = t_key('DeviceHubPanelUnsupported');
      this.missing_backend(t_key('DeviceHubCapabilities'));
    }
  }

  // ═══════════════════════════ FooterPanel ═══════════════════════════

  @Builder
  footer() {
    Row() {
      Text('本机 USB / AirPlay，无云端中转')              // Strings: FooterConnectivity
        .fontSize(10)
        .fontColor(this.themePalette().MUTED_TEXT)
      Blank()
      Text(this.version_text()).fontSize(10).fontColor(this.themePalette().MUTED_TEXT)
    }
    .width('100%')
    .margin({ top: 16 })
  }

  // ═══════════════════════════ 组装（AppShell） ═══════════════════════════

  /**
   * 根容器背景色：**固定为不透明实色**（主题色板的 BACKGROUND）。
   *
   * ★ 2026-10-23 移除半透明与磨砂（用户要求）。原实现是根容器挂带 alpha 的
   *   Fluent 底色 + backgroundEffect(radius 32) 磨砂；代价是窗口缩放 / 最大化 /
   *   还原 / 最小化这些系统动画期间，全窗模糊**每帧都要重算** —— 项目注释此前已
   *   自己认定这是掉帧最大单一来源，并只为「恢复动画」做了临时让路，覆盖不全。
   *   现在一律走不透明 BACKGROUND，与内容区背景同源：纯色 Fluent 观感，
   *   系统动画里不再有全窗模糊重算。
   */
  private root_background_color(): string {
    return this.themePalette().BACKGROUND;
  }

build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row() {
        this.nav_rail()

        Column() {
          this.header()

          Row() {
            if (this.showDevicePanel || this.showMirroringPanel) {
              this.left_panel()
              Column().width(18)
            }

            this.center_panel()

            if (this.showDeviceHubPanel) {
              Column().width(18)
              this.device_hub_panel()
            } else if (this.showControlPanel) {
              Column().width(18)
              this.control_panel()
            }
          }
          .width('100%')
          .layoutWeight(1)
          .alignItems(VerticalAlign.Top)
        }
        .layoutWeight(1)
        .height('100%')
        .padding({ left: 12, right: 18, top: 18, bottom: 18 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.root_background_color())

      if (this.comingSoonText.length > 0) {
        this.coming_soon_toast()
      }
    }
    .width('100%')
    .height('100%')
    .key('lang-' + String(this.languageIndex))
  }

  /**
   * 「敬请期待」浮层。
   * 配色与导航项气泡共用同一组 TOOLTIP_* 色键，观感统一；不遮罩、不拦点击，
   * 到时间自己消失（见 show_coming_soon 的定时器）。
   */
  @Builder
  coming_soon_toast() {
    Text(this.comingSoonText)
      .fontSize(13)
      .fontColor(this.themePalette().TOOLTIP_FOREGROUND)
      .padding({ left: 18, right: 18, top: 11, bottom: 11 })
      .backgroundColor(this.themePalette().TOOLTIP_BACKGROUND)
      .border({ width: 1, color: this.themePalette().TOOLTIP_BORDER })
      .borderRadius(16)   // tooltip 气泡：分级表里 SURFACE 档的明列项，保留
      .margin({ bottom: 34 })
  }
}
