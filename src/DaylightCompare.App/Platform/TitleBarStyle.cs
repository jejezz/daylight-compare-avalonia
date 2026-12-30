// From jejezz/application-release-templates avalonia/ (conventions/title-bar.md)
using System.Runtime.InteropServices;
using System.Runtime.Versioning;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
using Avalonia.Platform;
using Avalonia.Threading;

namespace DaylightCompare.App.Platform;

/// <summary>
/// 제목 표시줄을 바로 아래 면과 같은 색으로 잇는다 (conventions/title-bar.md). 제목 표시줄은 그대로 OS가 그리므로
/// 창 단추·스냅 배치·끌기는 OS 것이고, 색과 제목 표시 여부만 정한다.
/// <list type="bullet">
/// <item>Windows 11: DWM 색 속성. Windows 10은 색 속성을 모르므로 제목만 숨는다. Windows 고대비 테마에서는 칠하지 않는다.</item>
/// <item>macOS: 투명 제목 표시줄 + 창 배경색. 글자·신호등 단추는 창의 밝기(ThemeVariant)를 따른다.</item>
/// <item>Linux: 창 관리자가 그리므로 아무 일도 하지 않는다.</item>
/// </list>
/// 창의 <c>Title</c>은 늘 채워 둔다 — 작업 표시줄, Alt+Tab, Mission Control, 화면 낭독기가 읽는다.
/// </summary>
static partial class TitleBarStyle
{
    /// <summary>제목 표시줄에서 제목을 숨기는 OS인가 (숨기면 앱 바가 파일 이름을 대신 보인다).</summary>
    public static bool HidesTitle => OperatingSystem.IsWindows() || OperatingSystem.IsMacOS();

    /// <summary>창의 생성자에서 한 번 부른다.</summary>
    /// <param name="background">제목 표시줄 바로 아래에 닿는 면의 색 리소스 (예: <c>AppSurface</c>).</param>
    /// <param name="hideTitle">앱 바에 같은 이름이 있어 제목·아이콘을 숨긴다. 앱 바가 없는 창은 <c>false</c>.</param>
    /// <param name="line">면 위에 섞어 창 테두리로 쓸 구분선 색 리소스 (Windows 11).</param>
    public static void Attach(Window window, string background, bool hideTitle = false, string line = "AppStrokeStrong")
    {
        if (!HidesTitle || window.TryGetPlatformHandle() is null) return; // Linux, 헤드리스 시험
        bool queued = false, closed = false;
        void Apply()
        {
            if (!closed) Paint(window, background, line, hideTitle);
        }
        // 테마를 바꾸면 리소스가 하나씩 여러 번 바뀐다. 다 바뀐 뒤에 한 번만 칠한다
        void Queue()
        {
            if (queued) return;
            queued = true;
            Dispatcher.UIThread.Post(() => { queued = false; Apply(); });
        }
        Apply();
        window.Opened += (_, _) => Apply(); // macOS에서는 창을 띄울 때 Avalonia가 장식을 다시 정한다
        // Activated 이벤트가 올 때는 IsActive가 아직 옛 값일 수 있어 값이 바뀐 뒤에 칠한다
        window.PropertyChanged += (_, e) =>
        {
            if (e.Property == WindowBase.IsActiveProperty) Apply();
            else if (e.Property == Window.WindowStateProperty) Queue();
        };
        window.ResourcesChanged += (_, _) => Queue(); // 앱의 색 구성
        window.ActualThemeVariantChanged += (_, _) => Queue(); // 라이트·다크
        var platform = Application.Current?.PlatformSettings;
        void OnSystemColors(object? sender, PlatformColorValues e) => Queue(); // Windows 고대비 켜기·끄기
        if (platform is not null) platform.ColorValuesChanged += OnSystemColors;
        window.Closed += (_, _) =>
        {
            closed = true;
            if (platform is not null) platform.ColorValuesChanged -= OnSystemColors;
        };
    }

    static void Paint(Window window, string background, string line, bool hideTitle)
    {
        var colors = ColorsFor(window, background, line, window.IsActive);
        if (OperatingSystem.IsWindows())
        {
            if (window.TryGetPlatformHandle() is { HandleDescriptor: "HWND" } h) PaintWindows(h.Handle, colors, hideTitle);
        }
        else if (OperatingSystem.IsMacOS())
        {
            if (window.TryGetPlatformHandle() is IMacOSTopLevelPlatformHandle { NSWindow: not 0 } h && colors is { } c)
                PaintMac(h.NSWindow, c.Caption, hideTitle, window.WindowState == WindowState.FullScreen);
        }
    }

    /// <summary>제목 표시줄의 면과 글자색, 창 테두리색. 면이나 글자색이 없으면 null (OS 기본색으로 둔다).</summary>
    internal static (Color Caption, Color Text, Color Border)? ColorsFor(Window window, string background, string line, bool active) =>
        ColorOf(window, background) is { } back && ColorOf(window, active ? "AppTextHi" : "AppTextMid") is { } fore
            ? (back, fore, ColorOf(window, line) is { } stroke ? Over(stroke, back) : back)
            : null;

    /// <summary>반투명한 색을 불투명한 면 위에 놓았을 때 보이는 색.</summary>
    internal static Color Over(Color top, Color under)
    {
        byte Mix(byte t, byte u) => (byte)((t * top.A + u * (255 - top.A) + 127) / 255);
        return Color.FromRgb(Mix(top.R, under.R), Mix(top.G, under.G), Mix(top.B, under.B));
    }

    static Color? ColorOf(Window window, string key) =>
        window.TryFindResource(key, window.ActualThemeVariant, out var v) && v is ISolidColorBrush b ? b.Color : null;

    // ---- Windows ----

    [SupportedOSPlatform("windows")]
    static void PaintWindows(nint hwnd, (Color Caption, Color Text, Color Border)? colors, bool hideTitle)
    {
        uint caption = DefaultColor, text = DefaultColor, border = DefaultColor;
        if (colors is { } c && !HighContrast())
        {
            caption = ToColorRef(c.Caption);
            text = ToColorRef(c.Text); // 창 단추의 그림도 이 색을 따른다
            // 면과 같은 색이면 어두운 창끼리 겹쳤을 때 경계가 사라진다. DWM은 투명도를 버리므로(반투명한 흰색이 순백이 된다) 섞은 색이다
            border = ToColorRef(c.Border);
        }
        _ = DwmSetWindowAttribute(hwnd, CaptionColor, caption, sizeof(uint));
        _ = DwmSetWindowAttribute(hwnd, TextColor, text, sizeof(uint));
        _ = DwmSetWindowAttribute(hwnd, BorderColor, border, sizeof(uint));
        if (!hideTitle) return;
        var options = new ThemeOptions { Flags = NoCaption | NoIcon, Mask = NoCaption | NoIcon };
        _ = SetWindowThemeAttribute(hwnd, NonClient, options, (uint)Marshal.SizeOf<ThemeOptions>());
    }

    /// <summary>COLORREF는 0x00BBGGRR.</summary>
    internal static uint ToColorRef(Color c) => (uint)(c.R | c.G << 8 | c.B << 16);

    [SupportedOSPlatform("windows")]
    static bool HighContrast()
    {
        var info = new HighContrastInfo { Size = (uint)Marshal.SizeOf<HighContrastInfo>() };
        return SystemParametersInfo(GetHighContrast, info.Size, ref info, 0) && (info.Flags & 1) != 0;
    }

    const uint DefaultColor = 0xFFFFFFFF, BorderColor = 34, CaptionColor = 35, TextColor = 36;
    const uint NoCaption = 1, NoIcon = 2, GetHighContrast = 0x42;
    const int NonClient = 1;

    [StructLayout(LayoutKind.Sequential)]
    struct ThemeOptions { public uint Flags, Mask; }

    [StructLayout(LayoutKind.Sequential)]
    struct HighContrastInfo { public uint Size, Flags; public nint Scheme; }

    [LibraryImport("dwmapi.dll")]
    private static partial int DwmSetWindowAttribute(nint hwnd, uint attribute, in uint value, uint size);

    [LibraryImport("uxtheme.dll")]
    private static partial int SetWindowThemeAttribute(nint hwnd, int type, in ThemeOptions options, uint size);

    [LibraryImport("user32.dll", EntryPoint = "SystemParametersInfoW")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool SystemParametersInfo(uint action, uint param, ref HighContrastInfo info, uint update);

    // ---- macOS ----

    /// <summary>
    /// 제목 표시줄을 투명하게 하면 그 자리에 창 배경색이 보인다. 내용 영역은 Avalonia가 덮으므로 배경색은 제목 표시줄에만 보인다.
    /// 전체 화면에서는 메뉴 막대와 함께 내려오는 제목 표시줄이 내용 위에 겹치므로 투명을 끈다.
    /// </summary>
    [SupportedOSPlatform("macos")]
    static void PaintMac(nint window, Color caption, bool hideTitle, bool fullScreen)
    {
        var color = SendColor(GetClass("NSColor"), Selector("colorWithSRGBRed:green:blue:alpha:"),
            caption.R / 255d, caption.G / 255d, caption.B / 255d, 1);
        SendPointer(window, Selector("setBackgroundColor:"), color);
        SendBool(window, Selector("setTitlebarAppearsTransparent:"), fullScreen ? (byte)0 : (byte)1);
        if (hideTitle) SendPointer(window, Selector("setTitleVisibility:"), fullScreen ? 0 : 1); // NSWindowTitleHidden = 1
    }

    const string ObjC = "/usr/lib/libobjc.A.dylib";

    [LibraryImport(ObjC, EntryPoint = "objc_getClass", StringMarshalling = StringMarshalling.Utf8)]
    private static partial nint GetClass(string name);

    [LibraryImport(ObjC, EntryPoint = "sel_registerName", StringMarshalling = StringMarshalling.Utf8)]
    private static partial nint Selector(string name);

    [LibraryImport(ObjC, EntryPoint = "objc_msgSend")]
    private static partial nint SendColor(nint target, nint selector, double red, double green, double blue, double alpha);

    [LibraryImport(ObjC, EntryPoint = "objc_msgSend")]
    private static partial void SendPointer(nint target, nint selector, nint value);

    [LibraryImport(ObjC, EntryPoint = "objc_msgSend")]
    private static partial void SendBool(nint target, nint selector, byte value);
}
