<#
.SYNOPSIS
  Index Obsidian wiki image embeds (`![[file.png]]`) into data/wikimap.json.

.DESCRIPTION
  Obsidian writes image embeds as `![[Pasted image 2026….png]]`. That is not
  Markdown, so Hugo renders it as literal text and the screenshot never appears.

  Rewriting the notes would fight the user's editor, so the site resolves them at
  render time instead: this script records which embedded filenames actually
  exist in the vault's image folder and what URL serves them, and
  layouts/_default/single.html substitutes the matches before the Markdown is
  rendered.

  Only files that exist are indexed. An embed whose image was never saved stays
  as readable text rather than becoming a broken image icon.

  Re-run after adding screenshots (scripts/Build-Site.ps1 does it for you).
#>
[CmdletBinding()]
param(
  [string]$Vault = 'D:\wp\ctf',
  [string]$ImageRoot = 'D:\wp\assets\img\ctf',
  [string]$Output = (Join-Path $PSScriptRoot '..\data\wikimap.json'),
  [string]$UrlPrefix = '/wp/img'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Vault)) {
  throw "Vault not found: $Vault"
}

# Collect every embedded filename referenced by the notes.
$names = New-Object System.Collections.Generic.HashSet[string]

Get-ChildItem -LiteralPath $Vault -Recurse -File -Filter *.md | ForEach-Object {
  $text = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8)
  foreach ($m in [regex]::Matches($text, '!\[\[([^\]\|#]+)')) {
    [void]$names.Add($m.Groups[1].Value.Trim())
  }
}

$map = @{}
$missing = New-Object System.Collections.Generic.List[string]

foreach ($name in $names) {
  # Embedded images are stored flat in the vault image folder.
  $candidate = Join-Path $ImageRoot $name
  if (Test-Path -LiteralPath $candidate) {
    $map[$name] = "$UrlPrefix/$name"
  }
  else {
    $missing.Add($name)
  }
}

$outDir = Split-Path -Parent $Output
if (-not (Test-Path -LiteralPath $outDir)) {
  New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

[System.IO.File]::WriteAllText($Output, ($map | ConvertTo-Json -Depth 3), (New-Object System.Text.UTF8Encoding $false))

# The absent ones are recorded too, so the page can show a named placeholder
# instead of leaving raw `![[…]]` syntax in the rendered article.
$missingOutput = Join-Path (Split-Path -Parent $Output) 'wikimap-missing.json'
$missingArray = @($missing | Sort-Object)
[System.IO.File]::WriteAllText($missingOutput, ($missingArray | ConvertTo-Json -Depth 3), (New-Object System.Text.UTF8Encoding $false))

Write-Host "Indexed $($map.Count) wiki images ($($missing.Count) referenced but absent) -> $Output"
if ($missing.Count -gt 0) {
  $missing | Select-Object -First 5 | ForEach-Object { Write-Host "  missing: $_" }
}
