$ErrorActionPreference = 'Stop'
$sync = Join-Path (Split-Path -Parent $PSScriptRoot) 'Sync-Vault.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ('wp-sync-test-' + [guid]::NewGuid().ToString('N'))
$site = Join-Path $root 'site'
$vault = Join-Path $root 'vault'
$images = Join-Path $root 'images'
New-Item -ItemType Directory -Path (Join-Path $site 'content\knowledge'), $vault, $images -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $site 'hugo.yaml'), 'title: test')
$sentinel = Join-Path $site 'content\knowledge\old.md'
[IO.File]::WriteAllText($sentinel, 'old')
try {
  $rejected = $false
  try { & $sync -Site $site -Vault (Join-Path $root 'absent') -VaultImages $images } catch { $rejected = $true }
  if (-not $rejected -or (Get-Content -LiteralPath $sentinel -Raw) -ne 'old') { throw 'Missing vault safety failed' }
  $rejected = $false
  try { & $sync -Site $site -Vault $vault -VaultImages $images } catch { $rejected = $true }
  if (-not $rejected -or (Get-Content -LiteralPath $sentinel -Raw) -ne 'old') { throw 'Empty vault safety failed' }
  New-Item -ItemType Directory -Path (Join-Path $vault '00-topic'), (Join-Path $vault 'assets\img') -Force | Out-Null
  [IO.File]::WriteAllText((Join-Path $vault '00-topic\note.md'), '# sample')
  [IO.File]::WriteAllText((Join-Path $vault 'assets\img\sample.png'), 'image fixture')
  & $sync -Site $site -Vault $vault -VaultImages $images
  if (-not (Test-Path -LiteralPath (Join-Path $site 'content\knowledge\00-topic\note.md')) -or (Test-Path -LiteralPath $sentinel)) { throw 'Mirror replacement failed' }
  if (-not (Test-Path -LiteralPath (Join-Path $site 'static\knowledge-assets\sample.png'))) { throw 'Image mirror failed' }
  if ((Get-Content -LiteralPath (Join-Path $site 'content\knowledge\00-topic\_index.md') -Raw) -notmatch 'weight: 1') { throw 'Section ordering failed' }
  New-Item -ItemType Directory -Path (Join-Path $vault 'private'), (Join-Path $site 'data') -Force | Out-Null
  [IO.File]::WriteAllText((Join-Path $vault 'private\hidden.md'), '# must stay private')
  [IO.File]::WriteAllText((Join-Path $site 'data\publish-roots.json'), '["00-topic"]')
  [IO.File]::WriteAllText((Join-Path $site 'data\notealiases.json'), '{"00-topic/note.md":["/knowledge/old-note/"]}')
  & $sync -Site $site -Vault $vault -VaultImages $images
  if (Test-Path -LiteralPath (Join-Path $site 'content\knowledge\private')) { throw 'Publish allowlist failed' }
  if (-not (Test-Path -LiteralPath (Join-Path $vault 'private\hidden.md'))) { throw 'Excluded source was changed' }
  if ((Get-Content -LiteralPath (Join-Path $site 'content\knowledge\00-topic\note.md') -Raw) -notmatch '/knowledge/old-note/') { throw 'Old URL aliases missing' }
  # An obstructing file makes publication fail after the content directory moved.
  Move-Item -LiteralPath (Join-Path $site 'static') -Destination (Join-Path $root 'old-static')
  [IO.File]::WriteAllText((Join-Path $site 'static'), 'obstruction')
  [IO.File]::WriteAllText((Join-Path $vault '00-topic\note.md'), '# changed')
  $rejected = $false
  try { & $sync -Site $site -Vault $vault -VaultImages $images } catch { $rejected = $true }
  if (-not $rejected -or (Get-Content -LiteralPath (Join-Path $site 'content\knowledge\00-topic\note.md') -Raw) -notmatch '# sample') { throw 'Rollback failed' }
  Write-Host 'PASS: missing/empty source, mirror, section order, images, allowlist, aliases, rollback'
} finally {
  $resolved = [IO.Path]::GetFullPath($root)
  $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
  if (-not $resolved.StartsWith($tempRoot + '\wp-sync-test-', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe fixture cleanup path' }
  Remove-Item -LiteralPath $resolved -Recurse -Force
}
