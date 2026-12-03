<#
.SYNOPSIS
  Sync the vault into the repo, regenerate derived metadata, then build or serve.

.DESCRIPTION
  The site is built from content/ and static/, not from D: directly, because the
  same tree has to build on GitHub Pages where no D: drive exists. This script
  keeps the repo copy in step with the vault and refreshes everything Hugo cannot
  derive on its own:

    * content/knowledge/**            — notes mirrored from D:\wp\ctf
    * content/knowledge/**/_index.md  — section pages for nested folders
    * static/knowledge-assets, static/img — note images
    * data/imagemap.json              — note screenshot lookups
    * data/wikimap*.json              — Obsidian `![[…]]` image embeds
    * data/notedates.json             — real file mtime per note

  Usage:
      powershell -File scripts\Build-Site.ps1              # one-off build into public/
      powershell -File scripts\Build-Site.ps1 -Serve       # dev server on :1420
      powershell -File scripts\Build-Site.ps1 -SkipSync    # build repository snapshot only
#>
[CmdletBinding()]
param(
  [switch]$Serve,
  [switch]$SkipSync,
  [int]$Port = 1420
)

$ErrorActionPreference = 'Stop'
$site = Split-Path -Parent $PSScriptRoot
$hugo = Join-Path (Split-Path -Parent $site) 'tools\hugo\hugo.exe'

if (-not (Test-Path -LiteralPath $hugo)) {
  # Windows PowerShell 5.1 has no null-conditional operator, so this stays verbose.
  $cmd = Get-Command hugo -ErrorAction SilentlyContinue
  if ($cmd) { $hugo = $cmd.Source }
}
if (-not (Test-Path -LiteralPath $hugo)) {
  throw 'Hugo not found. Set $hugo in this script or put hugo on PATH.'
}

if (-not $SkipSync) {
  & (Join-Path $PSScriptRoot 'Sync-Vault.ps1')
  & (Join-Path $PSScriptRoot 'New-ImageMap.ps1')
  & (Join-Path $PSScriptRoot 'New-WikiMap.ps1')
  & (Join-Path $PSScriptRoot 'New-NoteDates.ps1')
}

$env:HUGO_CACHEDIR = Join-Path $site '.hugo-cache'

if ($Serve) {
  # hugo server renders to memory by default, which leaves public/ stale; disk
  # output is requested so the built HTML can be inspected without a second run.
  & $hugo server --source $site --destination (Join-Path $site 'public') `
    --bind 127.0.0.1 --port $Port --disableFastRender --noHTTPCache
}
else {
  & $hugo --source $site --destination (Join-Path $site 'public') --gc --minify
}
if ($LASTEXITCODE -ne 0) { throw "Hugo exited with code $LASTEXITCODE" }
