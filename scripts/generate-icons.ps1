# Local vector artwork. No external image/font/download is used.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (!('TunnelIconDrawing' -as [type])) {
  Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System.Drawing;
using System.Drawing.Drawing2D;
public static class TunnelIconDrawing {
  public static Bitmap Render(int size) {
    var image = new Bitmap(size, size);
    using (var g = Graphics.FromImage(image)) {
      g.SmoothingMode = SmoothingMode.AntiAlias;
      g.Clear(Color.FromArgb(8, 15, 22));
      g.ScaleTransform(size / 256f, size / 256f);
      using (var porcelain = new SolidBrush(Color.FromArgb(190, 220, 238)))
      using (var shadow = new SolidBrush(Color.FromArgb(57, 94, 121)))
      using (var dark = new SolidBrush(Color.FromArgb(19, 43, 62)))
      using (var light = new SolidBrush(Color.FromArgb(232, 244, 249)))
      using (var line = new Pen(Color.FromArgb(73, 112, 140), 5)) {
        g.FillRectangle(porcelain, 65, 28, 126, 79);
        g.DrawRectangle(line, 65, 28, 126, 79);
        g.FillRectangle(shadow, 155, 46, 20, 9);
        g.FillPolygon(porcelain, new PointF[] {
          new PointF(72,145), new PointF(92,222),
          new PointF(176,222), new PointF(162,145)});
        g.FillRectangle(shadow, 88, 217, 92, 10);
        g.FillEllipse(shadow, 39, 101, 178, 83);
        g.FillEllipse(light, 39, 91, 178, 83);
        g.DrawEllipse(line, 39, 91, 178, 83);
        g.FillEllipse(dark, 67, 108, 122, 44);
        g.FillEllipse(shadow, 80, 124, 96, 23);
      }
    }
    return image;
  }
}
'@
}
$root = Split-Path $PSScriptRoot -Parent
$app = Join-Path $root 'apps\tunnel'
$sizes = @(16, 24, 32, 48, 64, 128, 256)
$images = @()
foreach ($size in $sizes) {
  $bitmap = [TunnelIconDrawing]::Render($size)
  $stream = New-Object IO.MemoryStream
  $bitmap.Save($stream, [Drawing.Imaging.ImageFormat]::Png)
  $images += ,$stream.ToArray()
  $stream.Dispose()
  $bitmap.Dispose()
}
$output = New-Object IO.MemoryStream
$writer = New-Object IO.BinaryWriter($output)
$writer.Write([uint16]0)
$writer.Write([uint16]1)
$writer.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
  $dimension = if ($sizes[$i] -eq 256) { 0 } else { $sizes[$i] }
  $writer.Write([byte]$dimension)
  $writer.Write([byte]$dimension)
  $writer.Write([byte]0)
  $writer.Write([byte]0)
  $writer.Write([uint16]1)
  $writer.Write([uint16]32)
  $writer.Write([uint32]$images[$i].Length)
  $writer.Write([uint32]$offset)
  $offset += $images[$i].Length
}
foreach ($bytes in $images) { $writer.Write([byte[]]$bytes) }
$writer.Flush()
$icon = $output.ToArray()
[IO.File]::WriteAllBytes((Join-Path $app 'assets\tray.ico'), $icon)
[IO.File]::WriteAllBytes((Join-Path $app 'windows\runner\resources\app_icon.ico'), $icon)
$writer.Dispose()
$output.Dispose()
$densities = @{mdpi = 48; hdpi = 72; xhdpi = 96; xxhdpi = 144; xxxhdpi = 192}
foreach ($density in $densities.Keys) {
  $bitmap = [TunnelIconDrawing]::Render($densities[$density])
  $path = Join-Path $app "android\app\src\main\res\mipmap-$density\ic_launcher.png"
  $bitmap.Save($path, [Drawing.Imaging.ImageFormat]::Png)
  $bitmap.Dispose()
}
Write-Output 'Icone del gabinetto generate localmente per Windows e Android.'
