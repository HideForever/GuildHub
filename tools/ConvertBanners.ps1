# GuildHub - conversor de banners para eventos de banda
# Uso: poner imagenes (.jpg/.png/.bmp) en la carpeta "Banners" del proyecto y ejecutar este script.
# Cada imagen se guarda entera (512x512) como .tga
# (formato que el juego puede cargar) en GuildHub\Media\Banners. Tambien regenera GuildHub\Media\Banners.lua.
# Nombre del archivo = clave del banner. Si se llama como una banda (ej.: ony.jpg, mc.png, naxx.jpg,
# kara.jpg, icc.jpg) se usa automaticamente en los eventos de esa banda.
param(
	[string]$Source = (Join-Path $PSScriptRoot "..\Banners"),
	[string]$Dest = (Join-Path $PSScriptRoot "..\GuildHub\Media\Banners"),
	[int]$Width = 512,
	[int]$Height = 512
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$Source = (Resolve-Path $Source).Path
New-Item -ItemType Directory -Force $Dest | Out-Null
$Dest = (Resolve-Path $Dest).Path

function Get-Slug([string]$s) {
	$n = $s.Normalize([Text.NormalizationForm]::FormD)
	$sb = New-Object Text.StringBuilder
	foreach ($c in $n.ToCharArray()) {
		if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($c) -ne [Globalization.UnicodeCategory]::NonSpacingMark) { [void]$sb.Append($c) }
	}
	$r = ($sb.ToString().ToLowerInvariant() -replace '[^a-z0-9]+', '_').Trim('_')
	if ($r -eq "") { $r = "banner" }
	return $r
}

function Write-Tga([Drawing.Bitmap]$bmp, [string]$path) {
	$w = $bmp.Width; $h = $bmp.Height
	$rect = New-Object Drawing.Rectangle(0, 0, $w, $h)
	$data = $bmp.LockBits($rect, [Drawing.Imaging.ImageLockMode]::ReadOnly, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
	$stride = $data.Stride
	$raw = New-Object byte[] ($stride * $h)
	[Runtime.InteropServices.Marshal]::Copy($data.Scan0, $raw, 0, $raw.Length)
	$bmp.UnlockBits($data)
	$out = New-Object byte[] (18 + $w * $h * 4)
	$out[2] = 2                                   # sin comprimir, color verdadero
	$out[12] = $w -band 0xFF; $out[13] = $w -shr 8
	$out[14] = $h -band 0xFF; $out[15] = $h -shr 8
	$out[16] = 32                                 # BGRA
	$out[17] = 8                                  # 8 bits de alfa, origen abajo a la izquierda
	$o = 18
	for ($y = $h - 1; $y -ge 0; $y--) {             # filas de abajo hacia arriba
		[Array]::Copy($raw, $y * $stride, $out, $o, $w * 4)
		$o += $w * 4
	}
	[IO.File]::WriteAllBytes($path, $out)
}

$entries = @()
$files = Get-ChildItem $Source -File | Where-Object { $_.Extension -match '^\.(jpe?g|png|bmp)$' }
if (-not $files) { Write-Host "No hay imagenes en $Source"; }
foreach ($f in $files) {
	$key = Get-Slug $f.BaseName
	$img = [Drawing.Image]::FromFile($f.FullName)
	try {
		$sw = $img.Width; $sh = $img.Height
		# imagen entera (sin recorte); se guarda estirada al tamaño de la textura y el addon
		# la muestra con su proporción original (w/h) recortando sólo lo justo para cada marco
		$cx = 0; $cy = 0; $cw = $sw; $ch = $sh
		$bmp = New-Object Drawing.Bitmap($Width, $Height, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
		$g = [Drawing.Graphics]::FromImage($bmp)
		$g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
		$g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::HighQuality
		$g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
		$attr = New-Object Drawing.Imaging.ImageAttributes
		$attr.SetWrapMode([Drawing.Drawing2D.WrapMode]::TileFlipXY)   # bordes sin transparencia
		$g.DrawImage($img, (New-Object Drawing.Rectangle(0, 0, $Width, $Height)), $cx, $cy, $cw, $ch, [Drawing.GraphicsUnit]::Pixel, $attr)
		$g.Dispose()
		Write-Tga $bmp (Join-Path $Dest "$key.tga")
		$bmp.Dispose()
	} finally { $img.Dispose() }
	$name = ($f.BaseName -replace '[_]+', ' ') -replace '["\\|]', ''
	$entries += "`t[`"$key`"] = { name = `"$name`", file = `"$key`", w = $sw, h = $sh },"
	Write-Host "OK  $($f.Name)  ->  Media\Banners\$key.tga"
}

$lua = "-- GuildHub :: lista de banners propios (archivo generado por tools\ConvertBanners.ps1; no editar a mano)`nlocal _, H = ...`nH.BANNERS = {`n" + ($entries -join "`n") + $(if ($entries) { "`n" } else { "" }) + "}`n"
$luaPath = Join-Path (Split-Path $Dest -Parent) "Banners.lua"
[IO.File]::WriteAllText($luaPath, $lua, (New-Object Text.UTF8Encoding($false)))
Write-Host ("{0} banner(s). Copia la carpeta GuildHub a AddOns y reinicia el juego por completo (los archivos nuevos no se cargan con /reload)." -f $entries.Count)