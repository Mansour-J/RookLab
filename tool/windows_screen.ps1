# Saves what Windows itself says is on the screen, and lists the windows there, the one in front first:
#
#     powershell -File tool/windows_screen.ps1 <picture>
#
# The integration test compares that with what RookLab has taken. See integration_test/pictures.dart.
param([string]$Picture)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -IgnoreWarnings @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class Screen
{
    private delegate bool Visitor(IntPtr window, IntPtr nothing);
    private struct Place { public int Left, Top, Right, Bottom; }

    [DllImport("user32.dll")] private static extern bool EnumWindows(Visitor visitor, IntPtr nothing);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out Place place);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr window, StringBuilder text, int length);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr window, StringBuilder text, int length);

    public static List<string> Windows()
    {
        var all = new List<string>();
        EnumWindows((window, nothing) =>
        {
            Place place;
            if (!IsWindowVisible(window) || !GetWindowRect(window, out place)) return true;
            var title = new StringBuilder(200);
            var kind = new StringBuilder(200);
            GetWindowText(window, title, 200);
            GetClassName(window, kind, 200);
            all.Add(string.Format("{0},{1} to {2},{3}: {4} ({5})",
                place.Left, place.Top, place.Right, place.Bottom, title, kind));
            return true;
        }, IntPtr.Zero);
        return all;
    }
}
'@

$all = [Windows.Forms.SystemInformation]::VirtualScreen
$image = New-Object Drawing.Bitmap $all.Width, $all.Height
$canvas = [Drawing.Graphics]::FromImage($image)
$canvas.CopyFromScreen($all.Location, [Drawing.Point]::Empty, $all.Size)
$image.Save($Picture, [Drawing.Imaging.ImageFormat]::Png)
"All screens: $all, $($canvas.DpiX) dots per inch"
[Screen]::Windows()
