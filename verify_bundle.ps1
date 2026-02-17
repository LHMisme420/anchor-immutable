param(
  [Parameter(Mandatory=$true)][string]$BundleZip,
  [Parameter(Mandatory=$true)][string]$TxHash,
  [string]$RpcUrl = "https://ethereum-sepolia-rpc.publicnode.com"
)

$ErrorActionPreference="Stop"

function Sha256Text($s) {
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($s)
    ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString("x2") }) -join ""
  } finally { $sha.Dispose() }
}

function MerkleRoot($leafHex) {
  if (-not $leafHex -or $leafHex.Count -eq 0) { return (Sha256Text "") }
  $level = @($leafHex | ForEach-Object { $_.ToLower().Trim() })
  while ($level.Count -gt 1) {
    $next = New-Object 'System.Collections.Generic.List[string]'
    for ($i=0; $i -lt $level.Count; $i+=2) {
      $a = $level[$i]
      $b = if ($i+1 -lt $level.Count) { $level[$i+1] } else { $level[$i] }
      $next.Add((Sha256Text ($a + $b))) | Out-Null
    }
    $level = $next.ToArray()
  }
  return $level[0]
}

# Unzip
$work = Join-Path $env:TEMP ("verify_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $work | Out-Null
Expand-Archive -Force -Path $BundleZip -DestinationPath $work

# Find files
$receipt = Get-ChildItem $work -Recurse -Filter receipt.json | Select-Object -First 1
$manifest = Get-ChildItem $work -Recurse -Filter manifest.json | Select-Object -First 1
$rootFile = Get-ChildItem $work -Recurse -Filter merkle_root_v2.txt | Select-Object -First 1

if (-not $receipt -or -not $manifest -or -not $rootFile) { throw "Missing receipt/manifest/root in bundle" }

$r = Get-Content $receipt.FullName -Raw | ConvertFrom-Json
$m = Get-Content $manifest.FullName -Raw | ConvertFrom-Json
$root = (Get-Content $rootFile.FullName -Raw).Trim().ToLower()

# Check receipt hash matches manifest
$receiptHash = (Get-FileHash $receipt.FullName -Algorithm SHA256).Hash.ToLower()
if ($receiptHash -ne $m.receipt_sha256) { throw "FAIL: receipt_sha256 mismatch" }

# Recompute merkle root from manifest item hashes
$leafs = @($m.items | ForEach-Object { $_.sha256 })
$root2 = MerkleRoot $leafs

if ($root2 -ne $root) { throw "FAIL: recomputed root != root file" }
if ($root2 -ne $r.merkle_root_sha256) { throw "FAIL: root != receipt root" }
if ($root2 -ne $m.merkle_root_sha256) { throw "FAIL: root != manifest root" }

"OK: local bundle checks passed"
"root = $root2"
"receipt_sha256 = $receiptHash"

# On-chain check (requires cast)
$cast = Get-Command cast -ErrorAction SilentlyContinue
if (-not $cast) {
  "NOTE: cast not found; skipping chain check"
  exit 0
}

$txText = (cast tx $TxHash --rpc-url $RpcUrl) | Out-String
if ($txText -notmatch "input\s+0x([0-9a-fA-F]+)") { throw "FAIL: couldn't parse tx input" }
$input = ("0x" + $Matches[1]).ToLower()

if ($input -ne ("0x" + $root2)) { throw "FAIL: on-chain input != root" }

"OK: on-chain check passed"
"tx = $TxHash"

