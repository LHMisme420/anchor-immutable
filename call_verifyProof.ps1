param(
  [Parameter(Mandatory=$true)][string]$RpcUrl,
  [Parameter(Mandatory=$true)][string]$Contract,
  [Parameter(Mandatory=$true)][string]$ProofJson,
  [Parameter(Mandatory=$true)][string]$PublicJson
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Die($msg) { throw "[verifyProof] $msg" }

function CleanNum([object]$x) {
  if ($null -eq $x) { Die "Missing value where a uint256 was expected." }
  $s = "$x".Trim()

function HasProp($obj, [string]$propName) {
  if ($null -eq $obj) { return $false }
  # Works for PSCustomObject, hashtables, etc.
  try {
    $props = $obj.PSObject.Properties
    foreach ($p in $props) {
      if ($p -and $p.Name -eq $propName) { return $true }
    }
  } catch { }
  return $false
}

  # Remove surrounding quotes if present (ConvertFrom-Json usually already does, but just in case)
  if ($s.StartsWith('"') -and $s.EndsWith('"')) { $s = $s.Trim('"') }

  # Remove accidental commas/spaces
  $s = $s.Trim()

  # Must be decimal digits only for cast uint256 args
  if ($s -notmatch '^\d+$') {
    Die "Non-numeric uint256 encountered: '$s' (expected only digits)."
  }
  return $s
}

function ReadJson($path) {
  if (-not (Test-Path $path)) { Die "File not found: $path" }
  # -Raw avoids line-array issues; ConvertFrom-Json handles UTF-8
  return (Get-Content $path -Raw | ConvertFrom-Json)
}

# --- Load JSON ---
$proof = ReadJson $ProofJson
$pub   = ReadJson $PublicJson

# --- Validate public inputs ---
# --- Normalize public signals ---
if ($pub -is [System.Array]) {
  $pubArr = $pub
}
elseif ($pub.PSObject.Properties.Name -contains "publicSignals") {
  $pubArr = $pub.publicSignals
}
elseif ($pub.PSObject.Properties.Name -contains "public") {
  $pubArr = $pub.public
}
else {
  Die "Public JSON must be a JSON array OR contain a 'publicSignals' array. File: $PublicJson"
}

if ($pubArr -isnot [System.Array]) { Die "Public signals must be an array after normalization. File: $PublicJson" }
if ($pubArr.Count -ne 1) { Die "Verifier expects uint256[1] but public has $($pubArr.Count) values. Wrong circuit/verifier pair." }

$in0 = CleanNum $pubArr[0]

$in0 = CleanNum $pub[0]

# --- Detect Groth16 proof shape ---
if ($null -eq $proof.pi_a -or $null -eq $proof.pi_b -or $null -eq $proof.pi_c) {
  Die "proof.json is not in Groth16 snarkjs format (missing pi_a/pi_b/pi_c). If you used PLONK or FFLONK, you must deploy the matching verifier and call its function, not verifyProof(a,b,c,input)."
}

# --- Extract & sanitize a,b,c ---
# a: [a0,a1]
$a0 = CleanNum $proof.pi_a[0]
$a1 = CleanNum $proof.pi_a[1]

# b: snarkjs gives [[b00,b01],[b10,b11]] but Solidity wants inner order swapped per pair
$b00 = CleanNum $proof.pi_b[0][1]
$b01 = CleanNum $proof.pi_b[0][0]
$b10 = CleanNum $proof.pi_b[1][1]
$b11 = CleanNum $proof.pi_b[1][0]

# c: [c0,c1]
$c0 = CleanNum $proof.pi_c[0]
$c1 = CleanNum $proof.pi_c[1]

# --- Build args (no placeholders, no quotes) ---
$A = "[$a0,$a1]"
$B = "[[$b00,$b01],[$b10,$b11]]"
$C = "[$c0,$c1]"
$I = "[$in0]"

Write-Host "RPC      = $RpcUrl"
Write-Host "Contract = $Contract"
Write-Host "A = $A"
Write-Host "B = $B"
Write-Host "C = $C"
Write-Host "I = $I"
Write-Host ""

# --- Execute call ---
cast call --rpc-url $RpcUrl $Contract `
  "verifyProof(uint256[2],uint256[2][2],uint256[2],uint256[1])(bool)" `
  $A $B $C $I

