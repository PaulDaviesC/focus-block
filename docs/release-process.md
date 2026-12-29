# Release process

Focus Block publishes a signed DMG on GitHub Releases for every merge to `main` that is not docs-only.

## Secrets

These GitHub Actions secrets must exist. They are never committed.

| Secret | Purpose |
| --- | --- |
| `MACOS_SIGNING_CERT_P12_BASE64` | Base64 of the password-protected `.p12` for **Focus Block Self-Signed** |
| `MACOS_SIGNING_CERT_PASSWORD` | Password for that `.p12` |

The certificate is a self-signed 2048-bit RSA code-signing certificate (CN `Focus Block Self-Signed`, `codeSigning` EKU), exported with `openssl pkcs12 -export -legacy`. Keep a backup of the `.p12` and its password outside GitHub. GitHub secrets are write-only and are not a backup. If the certificate is replaced, Automation permission must be granted again.

## Workflows

- **Pull requests:** [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) runs on `pull_request`, ignores docs-only changes, and cancels superseded runs. It does not use signing secrets. It uploads a universal, ad-hoc signed test DMG named `FocusBlock-pr-test-dmg`.
- **Release:** [`.github/workflows/release.yml`](../.github/workflows/release.yml) runs on push to `main` (ignoring `docs/**` and `**/*.md`) and on manual `workflow_dispatch` with an optional `version_name`. It runs only on `main`, does not cancel an in-progress release, and publishes only after tests and signing checks pass.

Both workflows use the `macos-26` runner.

## Versioning

Automatic version: `1.0.<run number>`. If that version is not newer than the latest existing tag or release, the patch number is incremented until it is.

Manual `version_name` must be a numeric `MAJOR.MINOR.PATCH` without a leading `v`, and must be newer than existing versions.

`CFBundleShortVersionString` is the version name. `CFBundleVersion` is the GitHub run number.

## What a release does

1. Fail if signing secrets are missing.
2. Run `swift test`.
3. Compute the version.
4. Import the certificate into a temporary keychain with `scripts/import-signing-cert.sh`.
5. Build a universal `Focus Block.app` with `scripts/build-app.sh --sign certificate`, stamp the version, and sign inside-out.
6. Verify `codesign --verify --deep --strict` and that the designated requirement contains `identifier "com.pauldaviesc.focusblock"` and `certificate leaf`, not `cdhash`.
7. Confirm the signed app can send Apple Events.
8. Run integration and UI tests.
9. Create `FocusBlock-v<version>.dmg` and smoke-test it.
10. Write `SHA256SUMS.txt`.
11. Publish GitHub Release `v<version>` with the DMG and checksums.
12. Delete the temporary keychain, even if the job fails.

## Pull request test DMG

CI builds an ad-hoc signed universal DMG so the app can be installed before merge. Ad-hoc signatures pin the designated requirement to the binary `cdhash`, so Automation permission granted to a PR build will not carry over to the first certificate-signed release. Uninstall or replace the test build first, then grant Automation again.

CI also generates a throwaway self-signed certificate on the runner (same CN, 2048-bit RSA, `codeSigning` EKU, `openssl pkcs12 -export -legacy`) and runs the same `import-signing-cert.sh` / `sign-app.sh` / designated-requirement path that `release.yml` uses. That throwaway certificate is discarded and is not used for the uploaded DMG.

## Manual release

On GitHub: **Actions → Release Focus Block → Run workflow**. Leave `version_name` empty for the automatic version, or enter a newer version such as `1.1.0`.

## Local packaging

```bash
./scripts/build-app.sh --sign adhoc
./scripts/make-dmg.sh "dist/Focus Block.app" dist/FocusBlock.dmg
./scripts/smoke-test.sh dist/FocusBlock.dmg
```

Certificate signing locally needs `MACOS_SIGNING_CERT_P12_BASE64` and `MACOS_SIGNING_CERT_PASSWORD` in the environment, then:

```bash
./scripts/import-signing-cert.sh
./scripts/build-app.sh --sign certificate --version 1.0.0 --build 1
./scripts/cleanup-signing-cert.sh
```
