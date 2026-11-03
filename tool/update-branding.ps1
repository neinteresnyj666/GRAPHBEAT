# Generates platform-size copies from the unchanged owner-supplied logo.
Add-Type -AssemblyName System.Drawing
$projectRoot = Split-Path -Parent $PSScriptRoot
$source = [System.Drawing.Image]::FromFile((Join-Path $projectRoot 'assets/branding/logo.png'))
function Write-LogoPng([string]$destination, [int]$size) {
  $bitmap = [System.Drawing.Bitmap]::new($size, $size)
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $graphics.DrawImage($source, 0, 0, $size, $size)
  $graphics.Dispose()
  $bitmap.Save($destination, [System.Drawing.Imaging.ImageFormat]::Png)
  $bitmap.Dispose()
}
try {
  $targets = @('web/icons','android/app/src/main/res','ios/Runner/Assets.xcassets/AppIcon.appiconset','macos/Runner/Assets.xcassets/AppIcon.appiconset')
  foreach ($target in $targets) {
    Get-ChildItem -LiteralPath (Join-Path $projectRoot $target) -Recurse -Filter '*.png' | ForEach-Object {
      $existing = [System.Drawing.Image]::FromFile($_.FullName)
      $size = $existing.Width
      $existing.Dispose()
      Write-LogoPng $_.FullName $size
    }
  }
  Write-LogoPng (Join-Path $projectRoot 'web/favicon.png') 64
  Write-LogoPng (Join-Path $projectRoot 'web/branding.png') 192
  # ICO embeds a 256px PNG using the standard single-image ICO directory.
  $tempPng = Join-Path $projectRoot 'windows/runner/resources/logo-256.png'
  Write-LogoPng $tempPng 256
  $bytes = [IO.File]::ReadAllBytes($tempPng)
  $stream = [IO.File]::Create((Join-Path $projectRoot 'windows/runner/resources/app_icon.ico'))
  $writer = [IO.BinaryWriter]::new($stream)
  $writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]1)
  $writer.Write([byte]0); $writer.Write([byte]0); $writer.Write([byte]0); $writer.Write([byte]0)
  $writer.Write([uint16]1); $writer.Write([uint16]32)
  $writer.Write([uint32]$bytes.Length); $writer.Write([uint32]22); $writer.Write($bytes)
  $writer.Dispose()
  Remove-Item -LiteralPath $tempPng
} finally { $source.Dispose() }
