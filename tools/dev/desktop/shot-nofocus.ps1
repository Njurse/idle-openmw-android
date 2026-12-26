# tools/dev/desktop/shot-nofocus.ps1
# Screenshot the OpenMW window by HANDLE (PrintWindow), without focusing it or moving the mouse.
# Falls back to nothing (exit 4) if the capture comes back black, so a picture of another app is
# never saved by mistake. Output is downscaled to -Width (default 1000) to keep files small.
param([string]$Process = "openmw", [string]$Out = "build/desktop/shot.png", [int]$Width = 1000)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public class W2 {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
$proc = Get-Process -Name $Process -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $proc) { Write-Error "no '$Process' window"; exit 2 }
$r = New-Object W2+RECT; [void][W2]::GetClientRect($proc.MainWindowHandle, [ref]$r)
$w = $r.Right - $r.Left; $h = $r.Bottom - $r.Top
if ($w -le 0) { Write-Error "no client area"; exit 3 }
$bmp = New-Object System.Drawing.Bitmap($w, $h)
$g = [System.Drawing.Graphics]::FromImage($bmp); $hdc = $g.GetHdc()
[void][W2]::PrintWindow($proc.MainWindowHandle, $hdc, 3)   # PW_CLIENTONLY | PW_RENDERFULLCONTENT
$g.ReleaseHdc($hdc); $g.Dispose()
# black check on a sample grid
$dark = 0; $n = 0
for ($x = 10; $x -lt $w; $x += [int]($w / 12)) { for ($y = 10; $y -lt $h; $y += [int]($h / 8)) { $n++; $c = $bmp.GetPixel($x, $y); if (($c.R + $c.G + $c.B) -lt 6) { $dark++ } } }
if ($dark -ge $n - 1) { $bmp.Dispose(); Write-Error "capture is black (window not capturable by handle)"; exit 4 }
$dir = Split-Path -Parent $Out; if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$nh = [int]($h * $Width / $w); $small = New-Object System.Drawing.Bitmap($Width, $nh)
$g2 = [System.Drawing.Graphics]::FromImage($small); $g2.DrawImage($bmp, 0, 0, $Width, $nh); $g2.Dispose()
$small.Save((Join-Path (Resolve-Path -LiteralPath $dir).Path (Split-Path -Leaf $Out)), [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose(); $small.Dispose()
"captured ${w}x${h} -> $Out"
