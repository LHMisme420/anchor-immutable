param(
  [Parameter(Mandatory=$true)][string]$RpcUrl,
  [Parameter(Mandatory=$true)][string]$Contract,
  [string]$RootDir = "."
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Die($msg) { throw "[verifyProof] $msg" }

function PickOneFile([string]$pattern, [string]$hint) {
  $hits = Get-ChildItem -Path $RootDir -Recurse -File -Filter $pattern -ErrorAction SilentlyContinue | Sort-Object FullName
  if (-not $hits -or $hits.Count -eq 0) {
    Die "Could not find any '$pattern' under '$RootDir'. $hint"
  }
  if ($hits.Count -gt 1) {
    Write-Host "Found multiple matches for $pattern. Using the first one:"
    $hits | Select-Object -First 10 FullName | ForEach-Object { Write-Host "  $_" }
  }
  return $hits[0].FullName
}

function ReadJson($path) {
  if (-not (Test-Path $path)) { Die "File not found: $path" }
  return (Get-Content $path -Raw | ConvertFrom-Json)
}

function CleanNum([object]$x) {
  if ($null -eq $x) { Die "Missing value where a uint256 was expected." }
  $s = "$x".Trim()
  if ($s.StartsWith('"') -and $s.EndsWith('"')) { $s = $s.Trim('"') }
  $s = $s.Trim()
  if ($s -notmatch '^\d+$') { Die "Non-numeric uint256 encountered: '$s' (expected only digits)." }
  return $s
}

# Auto-pick files
$ProofJson  = PickOneFile "*proof*.json"  "Generate with: snarkjs groth16 prove <zkey> <wtns> proof.json public.json"
$PublicJson = PickOneFile "*public*.json" "Generate with: snarkjs groth16 prove ... OR snarkjs groth16 fullprove ..."

Write-Host "Using proof:  $ProofJson"
Write-Host "Using public: $PublicJson"
Write-Host ""

$proof = ReadJson $ProofJson
$pub   = ReadJson $PublicJson

# Validate public inputs
if ($pub -isnot [System.Array]) { Die "public.json must be a JSON array." }
if ($pub.Count -ne 1) { Die "Verifier expects uint256[1] but public.json has $($pub.Count) values. Wrong circuit/verifier pair." }

$in0 = CleanNum $pub[0]

# Require Groth16 shape
if ($null -eq $proof.pi_a -or $null -eq $proof.pi_b -or $null -eq $proof.pi_c) {
  Die "proof.json is not Groth16 snarkjs format (missing pi_a/pi_b/pi_c). If you used PLONK/FFLONK, this verifier won't match."
}

$a0 = CleanNum $proof.pi_a[0]; $a1 = CleanNum $proof.pi_a[1]
$b00 = CleanNum $proof.pi_b[0][1]; $b01 = CleanNum $proof.pi_b[0][0]
$b10 = CleanNum $proof.pi_b[1][1]; $b11 = CleanNum $_
