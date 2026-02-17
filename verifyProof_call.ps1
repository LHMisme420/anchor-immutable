param(
  [Parameter(Mandatory=$true)][string]$RpcUrl,
  [Parameter(Mandatory=$true)][string]$Contract,
  [string]$ProofJson = "",
  [string]$PublicJson = "",
  [string]$RootDir = "C:\Users\lhmsi\evidence"
)

$ErrorActionPreference = "Stop"

function Die([string]$msg) { throw "[verifyProof] $msg" }

function ReadJson([string]$path) {
  if (-not (Test-Path $path)) { Die "File not found: $path" }
  try { return (Get-Content $path -Raw | ConvertFrom-Json) }
  catch { Die "Invalid JSON in file: $path`n$($_.Exception.Message)" }
}

function ReadPublicSignals([string]$path) {
  if (-not (Test-Path $path)) { Die "File not found: $path" }
  $raw = (Get-Content $path -Raw)
  if ($null -eq $raw) { Die "Empty public file: $path" }

  $t = $raw.TrimStart()
  if ($t.Length -eq 0) { Die "Empty/whitespace public file: $path" }

  if ($t.StartsWith("[")) {
    $arr = $raw | ConvertFrom-Json
    return @($arr)   # FORCE real array always
  }

  if ($t.StartsWith("{")) {
    $obj = $raw | ConvertFrom-Json

    if ($null -ne $obj -and $null -ne $obj.publicSignals) { return @($obj.publicSignals) }
    if ($null -ne $obj -and $null -ne $obj.public)        { return @($obj.public) }

    Die "Public JSON object does not contain 'publicSignals' or 'public'. File: $path"
  }

  Die "Public JSON must start with '[' (array) or '{' (object). File: $path"
}

function CleanNum([object]$x) {
  if ($null -eq $x) { Die "Missing value where uint256 expected." }
  $s = "$x".Trim()
  if ($s.StartsWith('"') -and $s.EndsWith('"')) { $s = $s.Trim('"') }
  $s = $s.Trim()
  if ($s -notmatch '^\d+$') { Die "Non-numeric uint256 encountered: '$s' (expected digits only)" }
  return $s
}

function PickGroth16Proof([string]$root) {
  $candidates = Get-ChildItem -Path $root -Recurse -File -Filter "*.json" -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '(?i)proof.*\.json$' } |
    Where-Object { $_.FullName -notmatch '(?i)\\out\\|\\node_modules\\' } |
    Sort-Object FullName

  foreach ($f in $candidates) {
    try {
      $p = ReadJson $f.FullName
      if ($null -ne $p.pi_a -and $null -ne $p.pi_b -and $null -ne $p.pi_c) { return $f.FullName }
    } catch { }
  }
  Die "No Groth16 proof found under: $root (needs pi_a/pi_b/pi_c). Pass -ProofJson explicitly."
}

function PickPublicFile([string]$root) {
  $candidates = Get-ChildItem -Path $root -Recurse -File -Filter "*.json" -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '(?i)public.*\.json$' } |
    Where-Object { $_.FullName -notmatch '(?i)\\out\\|\\node_modules\\' } |
    Sort-Object FullName

  foreach ($f in $candidates) {
    try { $null = ReadPublicSignals $f.FullName; return $f.FullName } catch { }
  }
  Die "No usable public signals file found under: $root. Pass -PublicJson explicitly."
}

# Resolve files
if ([string]::IsNullOrWhiteSpace($ProofJson))  { $ProofJson  = PickGroth16Proof $RootDir }
if ([string]::IsNullOrWhiteSpace($PublicJson)) { $PublicJson = PickPublicFile  $RootDir }

Write-Host "RPC      = $RpcUrl"
Write-Host "Contract = $Contract"
Write-Host "Proof    = $ProofJson"
Write-Host "Public   = $PublicJson"
Write-Host ""

$proof  = ReadJson $ProofJson
$pubArr = ReadPublicSignals $PublicJson
$pubArr = @($pubArr)   # FORCE array again (belt + suspenders)

if ($pubArr.Length -ne 1) { Die "Verifier expects uint256[1] but public has $($pubArr.Length) values. Wrong circuit/verifier pair." }

if ($null -eq $proof.pi_a -or $null -eq $proof.pi_b -or $null -eq $proof.pi_c) {
  Die "Proof JSON is not Groth16 (missing pi_a/pi_b/pi_c)."
}

$a0 = CleanNum $proof.pi_a[0]
$a1 = CleanNum $proof.pi_a[1]

$b00 = CleanNum $proof.pi_b[0][1]
$b01 = CleanNum $proof.pi_b[0][0]
$b10 = CleanNum $proof.pi_b[1][1]
$b11 = CleanNum $proof.pi_b[1][0]

$c0 = CleanNum $proof.pi_c[0]
$c1 = CleanNum $proof.pi_c[1]

$in0 = CleanNum $pubArr[0]

$A = "[$a0,$a1]"
$B = "[[$b00,$b01],[$b10,$b11]]"
$C = "[$c0,$c1]"
$I = "[$in0]"

Write-Host "A = $A"
Write-Host "B = $B"
Write-Host "C = $C"
Write-Host "I = $I"
Write-Host ""

cast call --rpc-url $RpcUrl $Contract `
  "verifyProof(uint256[2],uint256[2][2],uint256[2],uint256[1])(bool)" `
  $A $B $C $I
