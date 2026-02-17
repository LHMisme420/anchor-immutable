param(
  [Parameter(Mandatory=$true)][string]$Zkey,
  [Parameter(Mandatory=$true)][string]$Wasm,
  [Parameter(Mandatory=$true)][string]$InputJson,
  [string]$OutDir = "C:\Users\lhmsi\evidence\_fresh_merkle"
)

function Die([string]$m){ throw "[fullprove] $m" }

if (-not (Test-Path $Zkey))     { Die "Missing zkey: $Zkey" }
if (-not (Test-Path $Wasm))     { Die "Missing wasm: $Wasm" }
if (-not (Test-Path $InputJson)){ Die "Missing input.json: $InputJson" }

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$Proof = Join-Path $OutDir "proof.json"
$Pub   = Join-Path $OutDir "public.json"
$Vk    = Join-Path $OutDir "vkey.json"

Remove-Item $Proof,$Pub,$Vk -ErrorAction SilentlyContinue

Write-Host "ZKEY  = $Zkey"
Write-Host "WASM  = $Wasm"
Write-Host "INPUT = $InputJson"
Write-Host "OUT   = $OutDir"

Write-Host "`n1) fullprove (generates proof + public)..."
snarkjs g16f $InputJson $Wasm $Zkey $Proof $Pub
if (-not (Test-Path $Proof)) { Die "Proof not created: $Proof" }
if (-not (Test-Path $Pub))   { Die "Public not created: $Pub" }

Write-Host "`n2) export vkey..."
snarkjs zkev $Zkey $Vk
if (-not (Test-Path $Vk)) { Die "VKey not created: $Vk" }

Write-Host "`n3) local verify..."
$verOut = (snarkjs g16v $Vk $Pub $Proof 2>&1 | Out-String).Trim()
$verOut
if ($verOut -notmatch "OK") { Die "Local verify FAILED. This wasm/input do not match this zkey." }

Write-Host "`n✅ OK. Files:"
Write-Host "PROOF  = $Proof"
Write-Host "PUBLIC = $Pub"
Write-Host "VKEY   = $Vk"
