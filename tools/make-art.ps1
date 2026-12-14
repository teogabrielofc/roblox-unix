Add-Type -AssemblyName System.Drawing

$root = "C:\Users\teoga\Desktop\pastas\roblox-unix\art"
New-Item -ItemType Directory -Force -Path $root | Out-Null

function C([int]$r,[int]$g,[int]$b,[int]$a=255) {
  return [System.Drawing.Color]::FromArgb($a,$r,$g,$b)
}
function Brush([System.Drawing.Color]$c) {
  return New-Object System.Drawing.SolidBrush $c
}
function RoundRect([float]$x,[float]$y,[float]$w,[float]$h,[float]$r) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = $r * 2
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}
function Scanlines($g,[float]$x,[float]$y,[float]$w,[float]$h) {
  $pen = New-Object System.Drawing.Pen (C 0 0 0 55), 1
  for ($yy = $y; $yy -lt ($y + $h); $yy += 3) { $g.DrawLine($pen, $x, $yy, $x + $w, $yy) }
  $pen.Dispose()
}
function GlowText($g,[string]$text,$font,[float]$x,[float]$y,$color,[int]$glow) {
  for ($i = $glow; $i -ge 1; $i--) {
    $a = [Math]::Max(2, [int](22 - $i * 2))
    $b = Brush (C $color.R $color.G $color.B $a)
    $g.DrawString($text, $font, $b, ($x - $i), ($y - $i))
    $g.DrawString($text, $font, $b, ($x + $i), ($y + $i))
    $b.Dispose()
  }
  $fb = Brush $color
  $g.DrawString($text, $font, $fb, $x, $y)
  $fb.Dispose()
}
function Chip($g,[float]$x,[float]$y,[float]$size,[string]$label) {
  $body = Brush (C 8 26 18 255)
  $g.FillRectangle($body, $x, $y, $size, $size)
  $body.Dispose()
  $pen = New-Object System.Drawing.Pen (C 70 255 150 255), 3
  $g.DrawRectangle($pen, $x, $y, $size, $size)
  $pen.Dispose()
  $pin = New-Object System.Drawing.Pen (C 70 255 150 220), 4
  for ($i = 1; $i -le 4; $i++) {
    $off = $x + $size * $i / 5
    $g.DrawLine($pin, $off, $y - 9, $off, $y)
    $g.DrawLine($pin, $off, $y + $size, $off, $y + $size + 9)
    $off2 = $y + $size * $i / 5
    $g.DrawLine($pin, $x - 9, $off2, $x, $off2)
    $g.DrawLine($pin, $x + $size, $off2, $x + $size + 9, $off2)
  }
  $pin.Dispose()
  $f = New-Object System.Drawing.Font "Consolas", ($size * 0.16), ([System.Drawing.FontStyle]::Bold)
  $b = Brush (C 140 255 190 255)
  $fmt = New-Object System.Drawing.StringFormat
  $fmt.Alignment = [System.Drawing.StringAlignment]::Center
  $fmt.LineAlignment = [System.Drawing.StringAlignment]::Center
  $g.DrawString($label, $f, $b, (New-Object System.Drawing.RectangleF $x, $y, $size, $size), $fmt)
  $b.Dispose(); $f.Dispose(); $fmt.Dispose()
}

# ================= ICONE 512x512 =================
$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'ClearTypeGridFit'
$g.Clear((C 6 8 10))
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush ((New-Object System.Drawing.Point 0,0)), ((New-Object System.Drawing.Point 512,512)), (C 4 7 9), (C 8 20 14)
$g.FillRectangle($bg, 0, 0, 512, 512)
$bg.Dispose()

# titulo
$fTitle = New-Object System.Drawing.Font "Consolas", 84, ([System.Drawing.FontStyle]::Bold)
GlowText $g "RV32" $fTitle 14 6 (C 80 255 150 255) 4
$fTitle.Dispose()

# monitor
$glowPen = New-Object System.Drawing.Pen (C 40 255 130 40), 10
$p = RoundRect 46 100 420 320 18
$g.DrawPath($glowPen, $p); $g.DrawPath($glowPen, $p)
$glowPen.Dispose(); $p.Dispose()
$p = RoundRect 50 104 412 312 16
$b = Brush (C 10 14 17)
$g.FillPath($b, $p); $b.Dispose()
$pen = New-Object System.Drawing.Pen (C 40 90 60 255), 2
$g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()

$p = RoundRect 64 118 384 284 10
$b = Brush (C 3 6 5)
$g.FillPath($b, $p); $b.Dispose(); $p.Dispose()

$fMono = New-Object System.Drawing.Font "Consolas", 20
$b = Brush (C 80 255 160 255)
$g.DrawString("Linux 6.1.14", $fMono, $b, 80, 132); $b.Dispose()
$b = Brush (C 50 150 100 255)
$g.DrawString("riscv32 nommu", $fMono, $b, 80, 162); $b.Dispose()
$b = Brush (C 140 200 160 255)
$g.DrawString("~ # uname -a", $fMono, $b, 80, 202); $b.Dispose()
$b = Brush (C 80 255 160 255)
$g.DrawString("Linux buildroot", $fMono, $b, 80, 232); $b.Dispose()
$b = Brush (C 80 255 160 255)
$g.DrawString("~ #", $fMono, $b, 80, 272); $b.Dispose()
$b = Brush (C 180 255 200 255)
$g.FillRectangle($b, 152, 274, 12, 22); $b.Dispose()
$fMono.Dispose()

Scanlines $g 64 118 384 284

Chip $g 388 408 84 "RV32"

$bmp.Save((Join-Path $root "icon.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# ================= THUMBNAIL 1920x1080 =================
$bmp = New-Object System.Drawing.Bitmap 1920, 1080
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'ClearTypeGridFit'
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush ((New-Object System.Drawing.Point 0,0)), ((New-Object System.Drawing.Point 1920,1080)), (C 3 5 7), (C 7 18 12)
$g.FillRectangle($bg, 0, 0, 1920, 1080)
$bg.Dispose()

# glow de fundo
$vb = New-Object System.Drawing.Drawing2D.PathGradientBrush ((RoundRect 900 160 920 660 30))
$vb.CenterColor = (C 20 90 50 90)
$vb.SurroundColors = @((C 0 0 0 0))
$g.FillRectangle($vb, 0, 0, 1920, 1080)
$vb.Dispose()

# titulo esquerda
$fTitle = New-Object System.Drawing.Font "Consolas", 190, ([System.Drawing.FontStyle]::Bold)
GlowText $g "RV32" $fTitle 70 250 (C 90 255 160 255) 6
$fTitle.Dispose()
$fSub = New-Object System.Drawing.Font "Consolas", 42, ([System.Drawing.FontStyle]::Bold)
$b = Brush (C 200 255 220 255)
$g.DrawString("LINUX DE VERDADE", $fSub, $b, 84, 500); $b.Dispose()
$fSub.Dispose()
$fSmall = New-Object System.Drawing.Font "Consolas", 24
$b = Brush (C 70 150 105 255)
$g.DrawString("Linux 6.1.14  .  RISC-V  .  sem MMU", $fSmall, $b, 86, 570); $b.Dispose()
$b = Brush (C 55 110 80 255)
$g.DrawString("github.com/teogabrielofc/roblox-unix", $fSmall, $b, 86, 612); $b.Dispose()
$fSmall.Dispose()

# monitor
$glowPen = New-Object System.Drawing.Pen (C 40 255 130 32), 18
$p = RoundRect 900 170 920 660 26
$g.DrawPath($glowPen, $p); $g.DrawPath($glowPen, $p); $g.DrawPath($glowPen, $p)
$glowPen.Dispose(); $p.Dispose()
$p = RoundRect 910 180 900 640 22
$b = Brush (C 9 13 16)
$g.FillPath($b, $p); $b.Dispose()
$pen = New-Object System.Drawing.Pen (C 40 90 60 255), 3
$g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()

$p = RoundRect 934 204 852 592 12
$b = Brush (C 2 5 4)
$g.FillPath($b, $p); $b.Dispose(); $p.Dispose()

$fMono = New-Object System.Drawing.Font "Consolas", 21
$lines = @(
  @("[    0.000000] Linux version 6.1.14mini-rv32ima", "C 70 150 100"),
  @("[    0.000000] Machine model: riscv-minimal-nommu", "C 70 150 100"),
  @("[    0.000404] sched_clock: 64 bits at 1000kHz", "C 70 150 100"),
  @("[    0.110301] Console: colour dummy device 80x25", "C 70 150 100"),
  @("", "C 0 0 0"),
  @("~ # uname -a", "C 160 220 180"),
  @("Linux buildroot 6.1.14mini-rv32ima #19", "C 90 255 160"),
  @("       riscv32 GNU/Linux", "C 90 255 160"),
  @("", "C 0 0 0"),
  @("~ # _", "C 200 255 220")
)
$yy = 230
foreach ($ln in $lines) {
  if ($ln[0] -ne "") {
    $parts = $ln[1].Split(" ")
    $col = C ([int]$parts[1]) ([int]$parts[2]) ([int]$parts[3])
    $b = Brush $col
    $g.DrawString($ln[0], $fMono, $b, 962, $yy)
    $b.Dispose()
  }
  $yy += 36
}
$fMono.Dispose()

Scanlines $g 934 204 852 592

Chip $g 1725 120 120 "RV32"

# vinheta
$v = New-Object System.Drawing.Drawing2D.GraphicsPath
$v.AddRectangle((New-Object System.Drawing.RectangleF 0,0,1920,1080))
$v.AddEllipse((New-Object System.Drawing.RectangleF 120,60,1680,960))
$vb = New-Object System.Drawing.Drawing2D.PathGradientBrush $v
$vb.CenterColor = (C 0 0 0 0)
$vb.SurroundColors = @((C 0 0 0 140))
$g.FillPath($vb, $v)
$vb.Dispose(); $v.Dispose()

$bmp.Save((Join-Path $root "thumbnail.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

"Criado:"
Get-ChildItem $root -Filter *.png | Select-Object Name, Length | Format-Table -AutoSize | Out-String -Width 120
