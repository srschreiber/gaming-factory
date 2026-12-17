# Game Factory: tile many screenshots into one labelled contact sheet so a judge can read one image.
#
#   contact-sheet.ps1 -Dir <folder with pngs> -OutFile <sheet.png> [-Max 24] [-Cols 6] [-TileWidth 400] [-Filter *.png]
#
# Picks -Max images spread evenly over the run (by name order), labels each with its file name.
param(
    [Parameter(Mandatory)][string]$Dir,
    [Parameter(Mandatory)][string]$OutFile,
    [int]$Max = 24,
    [int]$Cols = 6,
    [int]$TileWidth = 400,
    [string]$Filter = "*.png"
)
Add-Type -AssemblyName System.Drawing
$all = @(Get-ChildItem $Dir -Filter $Filter | Where-Object { $_.FullName -ne (Resolve-Path -LiteralPath $OutFile -ErrorAction SilentlyContinue) } | Sort-Object Name)
if (-not $all.Count) { "no images in $Dir"; return }
$pick = if ($all.Count -le $Max) { $all } else { 0..($Max - 1) | ForEach-Object { $all[[int]($_ * ($all.Count - 1) / ($Max - 1))] } }
$first = [Drawing.Image]::FromFile($pick[0].FullName)
$th = [int]($TileWidth * $first.Height / $first.Width); $first.Dispose()
$rows = [math]::Ceiling($pick.Count / $Cols)
$sheet = New-Object Drawing.Bitmap ($Cols * $TileWidth), ($rows * ($th + 18))
$g = [Drawing.Graphics]::FromImage($sheet)
$g.Clear([Drawing.Color]::Black)
$font = New-Object Drawing.Font "Consolas", 9
for ($i = 0; $i -lt $pick.Count; $i++) {
    $img = [Drawing.Image]::FromFile($pick[$i].FullName)
    $x = ($i % $Cols) * $TileWidth; $y = [math]::Floor($i / $Cols) * ($th + 18)
    $g.DrawImage($img, $x, $y + 18, $TileWidth, $th)
    $g.DrawString($pick[$i].Name, $font, [Drawing.Brushes]::White, $x + 2, $y + 2)
    $img.Dispose()
}
$sheet.Save($OutFile, [Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $sheet.Dispose()
"sheet: $OutFile ($($pick.Count) of $($all.Count) images)"
