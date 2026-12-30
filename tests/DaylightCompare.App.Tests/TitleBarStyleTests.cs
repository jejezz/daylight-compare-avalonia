// From jejezz/application-release-templates avalonia/ (conventions/title-bar.md)
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Media;
using DaylightCompare.App.Platform;

namespace DaylightCompare.App.Tests;

/// <summary>제목 표시줄의 색 계산. OS가 그리는 제목 표시줄 자체는 헤드리스에 없다 — 실제 창으로 확인한다.</summary>
public sealed class TitleBarStyleTests
{
    static Window Sample() => new()
    {
        Resources =
        {
            ["AppSurface"] = new SolidColorBrush(Colors.Navy),
            ["AppTextHi"] = new SolidColorBrush(Colors.White),
            ["AppTextMid"] = new SolidColorBrush(Colors.Silver),
            ["AppStrokeStrong"] = new SolidColorBrush(Colors.Gray),
        },
    };

    [AvaloniaFact]
    public void 면의_색은_활성_상태와_무관하고_글자색만_바뀐다()
    {
        var w = Sample();
        Assert.Equal((Colors.Navy, Colors.White, Colors.Gray), TitleBarStyle.ColorsFor(w, "AppSurface", "AppStrokeStrong", active: true));
        Assert.Equal((Colors.Navy, Colors.Silver, Colors.Gray), TitleBarStyle.ColorsFor(w, "AppSurface", "AppStrokeStrong", active: false));
    }

    [AvaloniaFact]
    public void 없는_색이면_OS_기본색으로_둔다() => Assert.Null(TitleBarStyle.ColorsFor(Sample(), "NoSuchColor", "AppStrokeStrong", active: true));

    [AvaloniaTheory]
    [InlineData("#33FFFFFF", "#151D27", "#444A52")] // 다크
    [InlineData("#24000000", "#FFFFFF", "#DBDBDB")] // 라이트
    public void 테두리는_구분선_색을_면_위에_섞은_불투명한_색이다(string line, string surface, string border)
    {
        var w = Sample();
        w.Resources["AppSurface"] = new SolidColorBrush(Color.Parse(surface));
        w.Resources["AppStrokeStrong"] = new SolidColorBrush(Color.Parse(line));
        Assert.Equal(Color.Parse(border), TitleBarStyle.ColorsFor(w, "AppSurface", "AppStrokeStrong", active: true)?.Border);
    }

    [AvaloniaFact]
    public void 구분선_색이_없으면_테두리를_면의_색으로_둔다() =>
        Assert.Equal(Colors.Navy, TitleBarStyle.ColorsFor(Sample(), "AppSurface", "NoSuchColor", active: true)?.Border);

    [AvaloniaFact]
    public void 색을_Windows의_순서로_바꾼다() => Assert.Equal(0x00332211u, TitleBarStyle.ToColorRef(Color.FromRgb(0x11, 0x22, 0x33)));
}
