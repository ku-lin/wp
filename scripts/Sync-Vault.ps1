<#
.SYNOPSIS
  Mirror the Obsidian vault into the repository so the site builds anywhere.

.DESCRIPTION
  The site originally mounted D:\wp\ctf straight into Hugo. That works locally but
  not on GitHub Pages: the CI runner is a clean Ubuntu box with no D: drive, so a
  mount there would produce a site with an empty knowledge base.

  This copies the vault into the repository layout, which is what CI needs:

      D:\wp\ctf\**\*.md              -> content\knowledge\**\*.md
      D:\wp\ctf\**\ (folders)        -> content\knowledge\**\_index.md
      D:\wp\ctf\assets\img\**        -> static\knowledge-assets\**
      D:\wp\assets\img\ctf\**        -> static\img\**

  Only notes are copied from the vault root; its `assets` folder is redirected to
  static/ so the images are published instead of being treated as content.

  Run it before building or publishing (scripts/Build-Site.ps1 does that):

      powershell -File scripts\Sync-Vault.ps1
#>
[CmdletBinding()]
param(
  [string]$Vault = 'D:\wp\ctf',
  [string]$VaultImages = 'D:\wp\assets\img\ctf',
  [string]$Site = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Vault)) {
  throw "Vault not found: $Vault"
}

$contentDir = Join-Path $Site 'content\knowledge'
$assetDir   = Join-Path $Site 'static\knowledge-assets'
$wikiImgDir = Join-Path $Site 'static\img'

# Start from a clean copy so renamed or deleted notes do not linger in the repo.
foreach ($dir in @($contentDir, $assetDir, $wikiImgDir)) {
  if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
}

# Folders that hold no notes and must not become content sections.
$skipSegments = @('assets', 'img')

function Get-DisplayName {
  param([string]$Name)
  $clean = $Name -replace '^\d+[-_]\s*', ''
  if ([string]::IsNullOrWhiteSpace($clean)) { $clean = $Name }
  return $clean
}

$notes = Get-ChildItem -LiteralPath $Vault -Recurse -File -Filter *.md |
  Where-Object {
    if ($_.FullName -match '[\\/]\.') { return $false }
    $rel = $_.FullName.Substring($Vault.Length).TrimStart('\', '/')
    -not (($rel -split '[\\/]') | Where-Object { $_ -in $skipSegments })
  }

$copied = 0
foreach ($note in $notes) {
  $rel = $note.FullName.Substring($Vault.Length).TrimStart('\', '/')
  $dest = Join-Path $contentDir $rel
  $destDir = Split-Path -Parent $dest
  if (-not (Test-Path -LiteralPath $destDir)) {
    New-Item -ItemType Directory -Path $destDir -Force | Out-Null
  }
  Copy-Item -LiteralPath $note.FullName -Destination $dest -Force
  $copied++
}

# Hugo only auto-creates a section for the top level of a content root; every
# nested folder needs its own `_index.md` before /knowledge/<folder>/ resolves.
$dirs = Get-ChildItem -LiteralPath $Vault -Recurse -Directory -Force |
  Where-Object {
    if ($_.FullName -match '[\\/]\.') { return $false }
    $rel = $_.FullName.Substring($Vault.Length).TrimStart('\', '/')
    -not (($rel -split '[\\/]') | Where-Object { $_ -in $skipSegments })
  }

$sections = 0
foreach ($dir in $dirs) {
  $rel = $dir.FullName.Substring($Vault.Length).TrimStart('\', '/')
  $target = Join-Path $contentDir $rel
  New-Item -ItemType Directory -Path $target -Force | Out-Null

  $title = Get-DisplayName $dir.Name
  $weight = 0
  if ($dir.Name -match '^(\d+)') { $weight = [int]$Matches[1] }

  $body = @(
    '---'
    ('title: "{0}"' -f $title.Replace('"', '\"'))
    ('weight: {0}' -f $weight)
    '---'
    ''
  ) -join "`n"

  [System.IO.File]::WriteAllText((Join-Path $target '_index.md'), $body, (New-Object System.Text.UTF8Encoding $false))
  $sections++
}

# The mount root itself, so the page heading is "知识库" rather than "Knowledges".
$rootBody = @('---', 'title: "知识库"', 'description: "按目录浏览 CTF 与安全笔记。"', '---', '') -join "`n"
[System.IO.File]::WriteAllText((Join-Path $contentDir '_index.md'), $rootBody, (New-Object System.Text.UTF8Encoding $false))

# Images referenced by notes as `./img/<hash>/<file>` live inside the vault.
$imgSrc = Join-Path $Vault 'assets\img'
if (Test-Path -LiteralPath $imgSrc) {
  # The *contents* are copied, not the folder itself. Copying the folder would
  # nest it as /knowledge-assets/img/... and every URL in data/imagemap.json
  # (which points at /knowledge-assets/assets/...) would 404.
  Get-ChildItem -LiteralPath $imgSrc -Force | Copy-Item -Destination $assetDir -Recurse -Force
}

# Images embedded as `![[file.png]]` live in the vault image folder. Copied
# recursively: the folder also holds per-campaign subdirectories (e.g. pinghang/)
# whose screenshots are referenced by notes through the ImageMap, and a flat copy
# would leave those URLs dead.
if (Test-Path -LiteralPath $VaultImages) {
  Get-ChildItem -LiteralPath $VaultImages -Force | Copy-Item -Destination $wikiImgDir -Recurse -Force
}

Write-Host "Synced $copied notes, $sections sections -> $contentDir"
