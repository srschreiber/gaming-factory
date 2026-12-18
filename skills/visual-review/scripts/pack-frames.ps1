# Visual review: pack captured frames into one JPEG sprite sheet that the review page plays as an animation.
#
#   pack-frames.ps1 -Dir <folder with pngs/jpgs> -Out <sheet.jpg> -Fps <frames per second of effect time>
#                   [-Width 640] [-Max 64] [-Filter *.png] [-Quality 88]
#
# Frames are taken in name order (numbers sort as numbers). More than -Max: every 2nd, 3rd, ... frame is kept and the
# fps is lowered to match, so the speed stays right. Writes <sheet>.json with the numbers for review.json.
param(
    [Parameter(Mandatory)][string]$Dir,
    [Parameter(Mandatory)][string]$Out,
    [Parameter(Mandatory)][double]$Fps,
    [int]$Width = 640,
    [int]$Max = 64,
    [string]$Filter = "*.png",
    [int]$Quality = 88
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
$all = @(Get-ChildItem -LiteralPath $Dir -Filter $Filter -File | Where-Object { $_.FullName -ne $Out } |
    Sort-Object { [regex]::Replace($_.Name, '\d+', { param($m) $m.Value.PadLeft(12, '0') }) })
if (-not $all.Count) { throw "no frames matching $Filter in $Dir" }
$step = [int][math]::Ceiling($all.Count / $Max)
$pick = @(for ($i = 0; $i -lt $all.Count; $i += $step) { $all[$i] })
$first = [Drawing.Image]::FromFile($pick[0].FullName)
$w = [math]::Min($Width, $first.Width); $h = [int][math]::Round($w * $first.Height / $first.Width); $first.Dispose()
$cols = [int][math]::Ceiling([math]::Sqrt($pick.Count * $h / $w)); $rows = [int][math]::Ceiling($pick.Count / $cols)
# phones refuse images much larger than this
if ($cols * $w -gt 8192 -or $rows * $h -gt 8192) { throw "sheet would be $($cols*$w)x$($rows*$h): lower -Width or -Max" }
$sheet = New-Object Drawing.Bitmap ($cols * $w), ($rows * $h)
$g = [Drawing.Graphics]::FromImage($sheet)
$g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.Clear([Drawing.Color]::Black)
for ($i = 0; $i -lt $pick.Count; $i++) {
    $img = [Drawing.Image]::FromFile($pick[$i].FullName)
    $g.DrawImage($img, ($i % $cols) * $w, [int][math]::Floor($i / $cols) * $h, $w, $h)
    $img.Dispose()
}
$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" }
$par = New-Object Drawing.Imaging.EncoderParameters 1
$par.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]$Quality)
$sheet.Save($Out, $codec, $par)
$g.Dispose(); $sheet.Dispose()
$meta = [ordered]@{ src = (Split-Path $Out -Leaf); cols = $cols; count = $pick.Count; w = $w; h = $h; fps = [math]::Round($Fps / $step, 2) }
$text = $meta | ConvertTo-Json -Compress
[IO.File]::WriteAllText([IO.Path]::ChangeExtension($Out, ".json"), $text)
"sheet: $Out ($($pick.Count) of $($all.Count) frames, $([math]::Round((Get-Item -LiteralPath $Out).Length / 1KB)) KB)"
$text
