$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Join-Path (Get-Location) 'exports/ui-kit'
$font = [System.Drawing.Font]::new('Segoe UI', 9)
$white = [System.Drawing.Brushes]::White
# Separate the existing header/cell art from the empty rendered grid.
$grid = [System.Drawing.Bitmap]::new((Join-Path $root '04_notation/custompaint_notationpainter_empty.png'))
$parts = @(
  @('measure_header',0,0,2022,132),
  @('beat_header',0,132,505,132),
  @('grid_cell',0,264,126,174)
)
foreach ($part in $parts) {
  $crop = $grid.Clone([System.Drawing.Rectangle]::new($part[1],$part[2],$part[3],$part[4]),[System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $crop.Save((Join-Path $root "07_parts/$($part[0]).png"))
  $crop.Dispose()
}
$grid.Dispose()
# The reference view uses the corrected exported button typography.
$referencePath = Join-Path $root '00_reference/full_interface.png'
$refSource = [System.Drawing.Bitmap]::new($referencePath)
$reference = [System.Drawing.Bitmap]::new($refSource)
$refSource.Dispose()
$rg = [System.Drawing.Graphics]::FromImage($reference)
foreach ($button in @(@('score_grid',28,206,176),@('score',210,206,92),@('grid',308,206,80))) {
  $im = [System.Drawing.Image]::FromFile((Join-Path $root "02_controls/textbutton_$($button[0]).png"))
  $rg.DrawImage($im,[System.Drawing.Rectangle]::new($button[1],$button[2],$button[3],48))
  $im.Dispose()
}
$rg.Dispose()
$reference.Save($referencePath)
$reference.Dispose()
$files = @(Get-ChildItem $root -Filter '*.png' -Recurse | Sort-Object FullName)
$cards = foreach ($file in $files) {
  $relative = $file.FullName.Substring($root.Length + 1).Replace('\','/')
  $label = [System.Net.WebUtility]::HtmlEncode($relative)
  "<a href='$relative' download><div class='image'><img loading='lazy' src='$relative'></div><span>$label</span></a>"
}
$html = @"
<!doctype html><meta charset='utf-8'><title>OSTINATO — UI kit</title>
<style>body{background:#151515;color:#eee;font:15px system-ui;margin:32px}h1{font-size:28px}.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:16px}a{color:#ddd;text-decoration:none;border:1px solid #444;border-radius:12px;padding:12px;overflow:hidden}.image{height:180px;display:flex;align-items:center;justify-content:center;background:repeating-conic-gradient(#282828 0% 25%,#222 0% 50%) 50% / 20px 20px}img{max-width:100%;max-height:170px;object-fit:contain}span{display:block;font-size:11px;margin-top:12px;overflow-wrap:anywhere}</style>
<h1>OSTINATO — отдельные элементы интерфейса</h1><p>$($files.Count) PNG. Нажми на картинку, чтобы сохранить её. Мелкие элементы выгружены в 3×; для исходного размера уменьши их до 33,3%. Фоны и панели — отдельные файлы.</p><div class='grid'>
$($cards -join "`n")
</div>
"@
Set-Content -LiteralPath (Join-Path $root 'index.html') -Value $html -Encoding utf8
$previewFiles = @($files | Where-Object {$_.Directory.Name -eq '02_controls'}) + @($files | Where-Object {$_.Name -like 'diamond_*.png'}) + @($files | Where-Object {$_.Name -in @('logo_round.png','staff_lines_only.png','panel_window.png')})
$cols = 5
$rows = [math]::Ceiling($previewFiles.Count / $cols)
$sheet = [System.Drawing.Bitmap]::new(1400,[int]($rows*140+70))
$g = [System.Drawing.Graphics]::FromImage($sheet)
$g.Clear([System.Drawing.Color]::FromArgb(24,24,24))
$titleFont = [System.Drawing.Font]::new('Segoe UI',22)
$g.DrawString('OSTINATO / UI ELEMENTS',$titleFont,$white,20,12)
for($i=0;$i -lt $previewFiles.Count;$i++) {
  $file = $previewFiles[$i]
  $im = [System.Drawing.Image]::FromFile($file.FullName)
  $x = ($i % $cols)*280
  $y = [math]::Floor($i/$cols)*140+70
  $scale = [math]::Min(248/$im.Width,90/$im.Height)
  $w = [int]($im.Width*$scale); $h = [int]($im.Height*$scale)
  $g.DrawImage($im,[System.Drawing.Rectangle]::new([int]($x+(280-$w)/2),[int]($y+(94-$h)/2),$w,$h))
  $label = $file.BaseName.Replace('appiconbutton_','').Replace('textbutton_','').Replace('iconbutton_','')
  if($label.Length -gt 35){$label=$label.Substring(0,35)}
  $g.DrawString($label,$font,$white,[single]($x+12),[single]($y+102))
  $im.Dispose()
}
$g.Dispose()
$sheet.Save((Join-Path $root 'PREVIEW.png'))
$sheet.Dispose()
$titleFont.Dispose(); $font.Dispose()
@"
OSTINATO — набор для компоновки референса

$($files.Count) отдельных PNG + PREVIEW.png и каталог index.html.
Открой index.html для просмотра; перетаскивай PNG в свой графический редактор.
Мелкие компоненты — 3× (33,3% для исходного размера), общий фон — 1600×1100.
Прозрачный фон у отдельных кнопок, значков, надписей и нотных символов.
Сетка и панели сохраняют собственную заливку.

01_background: задник, логотип, пустые панели (шаблоны с палитрой приложения).
02_controls: кнопки, выпадающие поля, подписи инструментов.
03_blocks: готовые блоки интерфейса.
04_notation: нотный стан, сетка с нотами и без, ромбики, нотные головки.
05_icons: отдельные значки.
06_labels: надписи.
07_parts: заголовок такта, заголовок доли, ячейка сетки.
00_reference: общий вид для ориентира.

Нотные головки и ромбики включают normal, accent, ghost, open; ромбики также с выделением.
Файлы получены из Flutter-компонентов текущего проекта, а не сгенерированы по описанию.
"@ | Set-Content -LiteralPath (Join-Path $root 'README.txt') -Encoding utf8
Compress-Archive -Path (Join-Path $root '*') -DestinationPath (Join-Path (Split-Path $root) 'OSTINATO-UI-KIT.zip') -Force
Write-Output "Exported $($files.Count) PNG assets plus preview."

