# Anchor-Immutable (Grok Replay Bundle)

This repo contains a replayable evidence bundle + verifier script.

## Bundle
- `bundle_run_20260217_120446.zip`
- `verify_bundle.ps1`

## On-chain anchor (Sepolia)
- Tx: `0xfa232f701d7087f829e99a6e98a804921d4db3b784bf6517b3f75a2a49daad05`
- Merkle root (tx calldata input):
  `0xe589233e6aa9639a50fce7af1cc54b4c7c36b48b36cb24c358e217c5e68192f1`

## Verify (PowerShell)
Download the ZIP + verifier, then run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify_bundle.ps1 `
  -BundleZip .\bundle_run_20260217_120446.zip `
  -TxHash 0xfa232f701d7087f829e99a6e98a804921d4db3b784bf6517b3f75a2a49daad05
