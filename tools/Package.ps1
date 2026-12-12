# GuildHub - arma el .zip para publicar (CurseForge / GitHub)
# Uso: & ".\tools\Package.ps1"   ->  crea GuildHub-<version>.zip en la carpeta del proyecto.
#
# La carpeta Datos (registro de combate personal) nunca se incluye. El registro externo
# esta desactivado y el .toc ya no lo carga, asi que no hace falta un archivo vacio.
param([string]$Out = "")

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$src = Join-Path $root "GuildHub"
$toc = Get-Content (Join-Path $src "GuildHub.toc") -Encoding UTF8
$ver = ($toc | Where-Object { $_ -match '^## Version:\s*(.+)$' } | Select-Object -First 1) -replace '^## Version:\s*', ''
if (-not $Out) { $Out = Join-Path $root ("GuildHub-" + $ver.Trim() + ".zip") }

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
if (Test-Path $Out) { Remove-Item $Out -Force }
$zip = [IO.Compression.ZipFile]::Open($Out, [IO.Compression.ZipArchiveMode]::Create)
try {
	$n = 0
	Get-ChildItem $src -Recurse -File | ForEach-Object {
		$rel = $_.FullName.Substring($src.Length + 1).Replace('\', '/')
		if ($rel -like "Datos/*") { return }   # datos personales: nunca se publican
		[void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, "GuildHub/" + $rel, [IO.Compression.CompressionLevel]::Optimal)
		$n++
	}
} finally { $zip.Dispose() }
"OK  {0}  ({1} archivos, version {2})" -f $Out, $n, $ver.Trim()
