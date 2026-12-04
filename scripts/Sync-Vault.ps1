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
  [string[]]$PublishRoots = @(),
  [string]$Site = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'

$Site = [System.IO.Path]::GetFullPath($Site).TrimEnd('\', '/')
$Vault = [System.IO.Path]::GetFullPath($Vault).TrimEnd('\', '/')
if (-not (Test-Path -LiteralPath (Join-Path $Site 'hugo.yaml'))) {
  throw "Not a Hugo site: $Site"
}
if ($Vault.StartsWith($Site + '\', [StringComparison]::OrdinalIgnoreCase) -or
    $Site.StartsWith($Vault + '\', [StringComparison]::OrdinalIgnoreCase) -or $Site -eq $Vault) {
  throw 'The vault and site must be separate directories.'
}

if (-not (Test-Path -LiteralPath $Vault)) {
  throw "Vault not found: $Vault"
}

$stage = Join-Path $Site ('.generated\sync-' + [guid]::NewGuid().ToString('N'))
$contentDir = Join-Path $stage 'content\knowledge'
$assetDir   = Join-Path $stage 'static\knowledge-assets'
$wikiImgDir = Join-Path $stage 'static\img'

# Folders that hold no notes and must not become content sections.
$skipSegments = @('assets', 'img')
$rulesFile = Join-Path $Site 'data\publish-roots.json'
if (-not $PublishRoots.Count -and (Test-Path -LiteralPath $rulesFile)) {
  # Windows PowerShell 5.1 emits a top-level JSON array as one pipeline object,
  # so assigning the pipeline result directly to @() leaves it nested. Read the
  # JSON first and expand that value explicitly so every root remains a string.
  $publishRootsData = Get-Content -LiteralPath $rulesFile -Raw -Encoding UTF8 | ConvertFrom-Json
  $PublishRoots = @($publishRootsData)
}
$aliasesFile = Join-Path $Site 'data\notealiases.json'
$noteAliases = $null
if (Test-Path -LiteralPath $aliasesFile) {
  $noteAliases = Get-Content -LiteralPath $aliasesFile -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Get-DisplayName {
  param([string]$Name)
  $clean = $Name -replace '^\d+[-_]\s*', ''
  if ([string]::IsNullOrWhiteSpace($clean)) { $clean = $Name }
  return $clean
}

function Copy-ImageTree {
  param([string]$Source, [string]$Destination)
  Get-ChildItem -LiteralPath $Source -Recurse -File | Where-Object {
    $_.Extension -match '^\.(png|jpe?g|gif|webp|svg|bmp|avif|ico)$'
  } | ForEach-Object {
    $relative = $_.FullName.Substring($Source.Length).TrimStart('\', '/')
    $target = Join-Path $Destination $relative
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Copy-Item -LiteralPath $_.FullName -Destination $target
  }
}

$notes = Get-ChildItem -LiteralPath $Vault -Recurse -File -Filter *.md |
  Where-Object {
    # Keep empty source placeholders in the vault without publishing blank pages.
    if ($_.Length -eq 0) { return $false }
    if ($_.FullName -match '[\\/]\.') { return $false }
    $rel = $_.FullName.Substring($Vault.Length).TrimStart('\', '/')
    if ($PublishRoots.Count -and ($rel -split '[\\/]')[0] -notin $PublishRoots) { return $false }
    -not (($rel -split '[\\/]') | Where-Object { $_ -in $skipSegments })
  }

if (@($notes).Count -eq 0) { throw 'No notes found; existing site content was preserved.' }

# Prepare a complete copy before touching the published content.
foreach ($dir in @($contentDir, $assetDir, $wikiImgDir)) {
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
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
  $aliasKey = $rel -replace '\\', '/'
  if ($noteAliases -and $noteAliases.PSObject.Properties[$aliasKey]) {
    $text = [IO.File]::ReadAllText($dest)
    if ($text -notmatch '^---\r?\n') {
      $aliasLines = @($noteAliases.PSObject.Properties[$aliasKey].Value | ForEach-Object { '  - ' + ($_ | ConvertTo-Json -Compress) })
      $text = "---`naliases:`n" + ($aliasLines -join "`n") + "`n---`n" + $text
      [IO.File]::WriteAllText($dest, $text, (New-Object System.Text.UTF8Encoding $false))
    }
  }
  $copied++
}

# Hugo only auto-creates a section for the top level of a content root; every
# nested folder needs its own `_index.md` before /knowledge/<folder>/ resolves.
$dirs = Get-ChildItem -LiteralPath $contentDir -Recurse -Directory

$sections = 0
foreach ($dir in $dirs) {
  $rel = $dir.FullName.Substring($contentDir.Length).TrimStart('\', '/')
  $target = Join-Path $contentDir $rel
  New-Item -ItemType Directory -Path $target -Force | Out-Null

  $title = Get-DisplayName $dir.Name
  $weight = 0
  if ($dir.Name -match '^(\d+)') { $weight = [int]$Matches[1] + 1 }
  if ($rel -notmatch '[\\/]' -and $dir.Name -in $PublishRoots) {
    $weight = [array]::IndexOf($PublishRoots, $dir.Name) + 1
  }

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
  Copy-ImageTree -Source $imgSrc -Destination $assetDir
}

# Images embedded as `![[file.png]]` live in the vault image folder. Copied
# recursively: the folder also holds per-campaign subdirectories (e.g. pinghang/)
# whose screenshots are referenced by notes through the ImageMap, and a flat copy
# would leave those URLs dead.
if (Test-Path -LiteralPath $VaultImages) {
  Copy-ImageTree -Source $VaultImages -Destination $wikiImgDir
}

# Only these three known destinations can be replaced. Keep the previous copy
# until every move succeeds, and restore it if publishing the staged copy fails.
$moved = @()
try {
  foreach ($relative in @('content\knowledge', 'static\knowledge-assets', 'static\img')) {
    $target = [IO.Path]::GetFullPath((Join-Path $Site $relative))
    $backup = [IO.Path]::GetFullPath((Join-Path $stage ('backup\' + $relative)))
    if (-not $target.StartsWith($Site + '\', [StringComparison]::OrdinalIgnoreCase) -or
        -not $backup.StartsWith($stage + '\', [StringComparison]::OrdinalIgnoreCase)) {
      throw 'Sync destination escaped the site directory.'
    }
    New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    $hadTarget = Test-Path -LiteralPath $target
    if ($hadTarget) { Move-Item -LiteralPath $target -Destination $backup }
    $moved += @{ Target = $target; Backup = $backup; HadTarget = $hadTarget }
    Move-Item -LiteralPath (Join-Path $stage $relative) -Destination $target
  }
} catch {
  for ($i = $moved.Count - 1; $i -ge 0; $i--) {
    $entry = $moved[$i]
    if (Test-Path -LiteralPath $entry.Target) {
      Move-Item -LiteralPath $entry.Target -Destination (Join-Path $stage ('failed-' + $i))
    }
    if ($entry.HadTarget) { Move-Item -LiteralPath $entry.Backup -Destination $entry.Target }
  }
  throw
}
if (-not ([IO.Path]::GetFullPath($stage)).StartsWith($Site + '\.generated\sync-', [StringComparison]::OrdinalIgnoreCase)) {
  throw 'Invalid staging cleanup path.'
}
Remove-Item -LiteralPath $stage -Recurse -Force
Write-Host "Synced $copied notes, $sections sections -> $Site\content\knowledge"
