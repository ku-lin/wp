<#
.SYNOPSIS
  Build the image lookup table used to repair note image links.

.DESCRIPTION
  Notes reference screenshots relative to their own folder, e.g.
  `![](./img/<hash>/<file>.png)`, but the files live in two shared trees:

      D:\wp\ctf\assets\img\assets\<section>\<hash>\<file>   (vault-internal)
      D:\wp\assets\img\ctf\<section>\<hash>\<file>          (Obsidian vault root)

  Neither path is what the note says, so those images 404. Rewriting the notes
  would fight the user's editor, so the fix is:

    1. mount both trees under static/ (see hugo.yaml)
    2. emit data/imagemap.json here, keyed by "<hash>/<file>"
    3. let layouts/_markup/render-image.html resolve src through the map

  Re-run after adding screenshots:

      pwsh -File scripts/New-ImageMap.ps1
#>
[CmdletBinding()]
param(
  [string]$Output = (Join-Path $PSScriptRoot '..\data\imagemap.json')
)

$ErrorActionPreference = 'Stop'

# Each root is paired with the URL it is mounted at in hugo.yaml. Order matters
# only for the duplicate-key report: the first root wins.
$roots = @(
  @{ Path = 'D:\wp\ctf\assets\img'; Url = '/wp/knowledge-assets' }
  @{ Path = 'D:\wp\assets\img\ctf';  Url = '/wp/img' }
)

$map = @{}
$duplicates = 0
$scanned = 0
$ambiguous = [System.Collections.Generic.HashSet[string]]::new()

foreach ($root in $roots) {
  if (-not (Test-Path -LiteralPath $root.Path)) {
    Write-Warning "Skipping missing image tree: $($root.Path)"
    continue
  }

  $images = Get-ChildItem -LiteralPath $root.Path -Recurse -File |
    Where-Object { $_.Extension -match '^\.(png|jpe?g|gif|webp|svg|bmp)$' }

  foreach ($img in $images) {
    $scanned++

    # The hash directory plus the filename is what the notes actually reference.
    $key = "$($img.Directory.Name)/$($img.Name)"

    $rel = $img.FullName.Substring($root.Path.Length).TrimStart('\', '/') -replace '\\', '/'
    $url = "$($root.Url)/$rel"

    if ($map.ContainsKey($key)) {
      # Two sections can hold an identically named screenshot; keep the first and
      # count it rather than silently overwriting.
      $duplicates++
      continue
    }
    $map[$key] = $url

    # Some references are bare filenames with no hash directory at all. Index
    # those too, but only while the name is unambiguous — if a second section
    # ships the same filename the bare key is removed rather than guessed.
    if ($map.ContainsKey($img.Name)) {
      if ($map[$img.Name] -ne $url) {
        $ambiguous.Add($img.Name)
      }
    }
    else {
      $map[$img.Name] = $url
    }
  }
}

foreach ($name in $ambiguous) {
  if ($map.ContainsKey($name)) { $map.Remove($name) }
}

$outDir = Split-Path -Parent $Output
if (-not (Test-Path -LiteralPath $outDir)) {
  New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

$json = $map | ConvertTo-Json -Depth 3
[System.IO.File]::WriteAllText($Output, $json, (New-Object System.Text.UTF8Encoding $false))

Write-Host "Scanned $scanned files, mapped $($map.Count) images ($duplicates duplicates skipped) -> $Output"
