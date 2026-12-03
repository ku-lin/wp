<#
.SYNOPSIS
  Emit real modification dates for the vault notes into data/notedates.json.

.DESCRIPTION
  Notes mounted from D:\wp\ctf have no front matter, and Hugo cannot stat files
  outside the project, so every page's `.Date` is the zero time. That left
  articles with no date at all and pushed "0001-01-01" into the schema output.

  This writes a lookup of page path -> file mtime. layouts/_partials/page-dates.html
  reads it, so the site shows the note's actual last edit instead of inventing one
  and without writing front matter into the vault.

  Re-run after editing notes (scripts/Build-Site.ps1 does it for you):

      powershell -File scripts\New-NoteDates.ps1
#>
[CmdletBinding()]
param(
  [string]$Source = 'D:\wp\ctf',
  [string]$Output = (Join-Path $PSScriptRoot '..\data\notedates.json'),
  # The mount places the vault at content/knowledge, so page paths start here.
  [string]$MountPrefix = 'knowledge'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Source)) {
  throw "Vault not found: $Source"
}

$notes = Get-ChildItem -LiteralPath $Source -Recurse -File -Filter *.md |
  Where-Object { $_.Length -gt 0 -and $_.FullName -notmatch '[\\/]\.' }
$rootsFile = Join-Path $PSScriptRoot '..\data\publish-roots.json'
if (Test-Path -LiteralPath $rootsFile) {
  $roots = @(Get-Content -LiteralPath $rootsFile -Raw -Encoding UTF8 | ConvertFrom-Json)
  $notes = @($notes | Where-Object {
    ($_.FullName.Substring($Source.Length).TrimStart('\', '/') -split '[\\/]')[0] -in $roots
  })
}

$map = @{}

foreach ($note in $notes) {
  $rel = $note.FullName.Substring($Source.Length).TrimStart('\', '/') -replace '\\', '/'

  # Key matches the page's `.File.Path` exactly (mount prefix + path, forward
  # slashes), which is what the template looks up.
  $key = "$MountPrefix/$rel"

  $map[$key] = @{
    date   = $note.LastWriteTime.ToString('yyyy-MM-ddTHH:mm:sszzz')
    mtime  = $note.LastWriteTime.ToString('yyyy-MM-dd HH:mm')
  }
}

$outDir = Split-Path -Parent $Output
if (-not (Test-Path -LiteralPath $outDir)) {
  New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

[System.IO.File]::WriteAllText($Output, ($map | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding $false))

Write-Host "Mapped $($map.Count) note dates -> $Output"
