param(
  [Parameter(Mandatory=$true)][string]$Rpc,
  [Parameter(Mandatory=$true)][string]$Verifier,
  [Parameter(Mandatory=$true)][string]$Calldata
)

function Test-EthCallBool {
  param(
    [string]$Rpc,
    [string]$To,
    [string]$Data
  )

  if ($To   -notmatch '^0x[0-9a-fA-F]{40}$') { throw "Bad address: $To" }
  if ($Data -notmatch '^0x[0-9a-fA-F]*$')     { throw "Bad calldata (not hex)" }
  if (($Data.Length % 2) -ne 0)               { throw "Bad calldata (odd hex length)" }

  $payload = @{
    jsonrpc = "2.0"
    id      = 1
    method  = "eth_call"
    params  = @(@{ to = $To; data = $Data }, "latest")
  } | ConvertTo-Json -Compress

  $r = Invoke-RestMethod -Method Post -Uri $Rpc -ContentType "application/json" -TimeoutSec 15 -Body $payload
  $raw = $r.result
  $val = cast --abi-decode "f()(bool)" $raw

  [pscustomobject]@{
    ok  = ($val -eq "true")
    raw = $raw
  }
}

$code = cast code --rpc-url $Rpc $Verifier
if ($code -eq "0x") { throw "No contract deployed at $Verifier" }
"OK: contract code found (len=$($code.Length))"

$r = Test-EthCallBool -Rpc $Rpc -To $Verifier -Data $Calldata
if (-not $r.ok) { throw "Verifier returned false (raw=$($r.raw))" }

"OK: verifier eth_call returns true"
