[CmdletBinding()]
param(
  [string]$OutDir,
  [string]$EvidenceDir = ".\evidence_items"
)

$ErrorActionPreference = "Stop"

function NowUtc { (Get-Date).ToUniversalTime().ToString("o") }

function EnsureDir($p) {
  New-Item -ItemType Directory -Force -Path $p | Out-Null
}

function Sha256Text($s) {
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($s)
    ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString("x2") }) -join ""
  } finally { $sha.Dispose() }
}

function Sha256File($p) {
  (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLower()
}

function MerkleRoot($leafHex) {
  if (-not $leafHex -or $leafHex.Count -eq 0) { return (Sha256Text "") }
  $level = @($leafHex | ForEach-Object { $_.ToLower().Trim() })
  while ($level.Count -gt 1) {
    $next = New-Object 'System.Collections.Generic.List[string]'
    for ($i = 0; $i -lt $level.Count; $i += 2) {
      $a = $level[$i]
      if ($i + 1 -lt $level.Count) { $b = $level[$i + 1] } else { $b = $level[$i] }
      $next.Add((Sha256Text ($a + $b))) | Out-Null
    }
    $level = $next.ToArray()
  }
  return $level[0]
}

Write-Host "Welcome, Leroy!"
Write-Host "Profile loaded - soul score test"

if (-not $OutDir -or $OutDir.Trim() -eq "") {
  $OutDir = ".\runs\run_" + (Get-Date -Format "yyyyMMdd_HHmmss")
}
EnsureDir $OutDir

$logPath = Join-Path $OutDir "run.log"
function Log($m) {
  $line = "[" + (NowUtc) + "] " + $m
  Write-Host $line
  Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
}

Log ("OutDir = " + $OutDir)
Log "PK not required (local run only)."

if (-not (Test-Path -LiteralPath $EvidenceDir)) {
  EnsureDir $EvidenceDir
  $sample = Join-Path $EvidenceDir "item_001.txt"
  ("sample evidence - " + (NowUtc)) | Set-Content -LiteralPath $sample -Encoding UTF8
  Log ("Created EvidenceDir + sample: " + $sample)
}

$items = Get-ChildItem -LiteralPath $EvidenceDir -File -Recurse | Sort-Object FullName
if (-not $items -or $items.Count -eq 0) { throw ("No evidence files found in: " + $EvidenceDir) }
Log ("Evidence files = " + $items.Count)

$evidence = @()
foreach ($f in $items) {
  $evidence += [pscustomobject]@{
    path   = $f.FullName
    sha256 = (Sha256File $f.FullName)
    bytes  = $f.Length
  }
}

$root = MerkleRoot (@($evidence | ForEach-Object { $_.sha256 }))
Log ("Merkle root (sha256) = " + $root)

$rootPath     = Join-Path $OutDir "merkle_root_v2.txt"
$receiptPath  = Join-Path $OutDir "receipt.json"
$manifestPath = Join-Path $OutDir "manifest.json"

$root | Set-Content -LiteralPath $rootPath -Encoding UTF8

$receipt = [pscustomobject]@{
  schema             = "anchor-immutable/receipt@1"
  timestamp_utc      = (NowUtc)
  evidence_dir       = (Resolve-Path -LiteralPath $EvidenceDir).Path
  evidence_count     = $evidence.Count
  merkle_root_sha256 = $root
  runner             = $env:USERNAME
}
($receipt | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $receiptPath -Encoding UTF8

$receiptHash = (Sha256File $receiptPath)
Log ("SHA256(receipt.json) = " + $receiptHash)

$manifest = [pscustomobject]@{
  schema             = "anchor-immutable/manifest@1"
  timestamp_utc      = (NowUtc)
  out_dir            = (Resolve-Path -LiteralPath $OutDir).Path
  merkle_root_sha256 = $root
  receipt_sha256     = $receiptHash
  items              = $evidence
}
($manifest | ConvertTo-Json -Depth 8) | Set-Content -LiteralPath $manifestPath -Encoding UTF8

Log ("Wrote: " + $receiptPath)
Log ("Wrote: " + $manifestPath)
Log ("Wrote: " + $rootPath)
Log "DONE"
