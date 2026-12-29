# macOS signing and notarization from Linux

A pilot built on `rcodesign` (the `apple-codesign` project by Gregory Szorc), a static Linux
binary, version 0.29.0. The script `scripts/sign-macos-linux.sh` signs an `.app` bundle with
its nested bundles (frameworks, XPC services, extensions), with entitlements per target, then
prepares notarization and stapling. No Mac is needed for the signature itself.

## Setup

- Download version 0.29.0: `apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz` from the
  published releases of the `apple-codesign` project (archive checked with sha256
  `dbe85cedd8ee4217b64e9a0e4c2aef92ab8bcaaa41f20bde99781ff02e600002`).
  The extracted `rcodesign` binary has sha256
  `dab9a7465f96aba3c81e793775510f745b91a46b6418e89f7317b5d8fc7bcea2`.
- Put it outside the repository and pass its path through `RCODESIGN`, or copy it to
  `scripts/rcodesign` or `tools/rcodesign/rcodesign`.
- Requirements: Linux, `bash`, `unshare`, `chroot`, `python3`, `tar`. Offline signing uses
  user, PID and network namespaces, then a private `chroot`: no file of the host is visible
  there apart from the bundle to sign, the certificate and the `rcodesign` binary.

## Trial without any Apple material: disposable self-signed certificate

```
RCODESIGN=/path/to/rcodesign scripts/sign-macos-linux.sh self-test \
  dist/Auricula.app /tmp/signing-trial
```

The `self-test` mode:

- creates a disposable self-signed certificate in the private temporary folder;
- copies the bundle into an isolated space and adds a synthetic extension
  (`AuriculaPilot.appex`) and two test entitlement files;
- signs the application, the extension and their entitlements with the hardened runtime,
  without an Apple timestamp and without network;
- leaves resource bundles without an executable out of the signature (for example
  `Auricula_AuriculaApp.bundle`): they stay resources of the application and each of their
  files is sealed by the parent `CodeResources`, with no inner signature;
- verifies each binary with `rcodesign verify`, checks the sealing of the resource bundles
  and writes a public report (without any key) in the output folder.

It produces `Auricula-pilot-signed.app`, `pilot-signed.tar.gz` and `pilot-report.txt`. The
disposable certificate is never copied to the output, and the working folder is deleted on
exit.

Apple remains the authority on the check: on a macOS virtual machine,

```
tar -xzf pilot-signed.tar.gz
codesign --verify --deep --strict --verbose=2 Auricula-pilot-signed.app
codesign -d --entitlements - Auricula-pilot-signed.app
codesign -d --entitlements - Auricula-pilot-signed.app/Contents/PlugIns/AuriculaPilot.appex
```

`rcodesign verify` prints a warning itself: it does not replace `codesign` for a bundle meant
for distribution. In particular, it does not see an inner signature added to a resource
bundle: Apple then refuses the bundle (`a sealed resource is missing or invalid / file added:
.../_CodeSignature/CodeResources`). The script avoids this case, and this command checks a
bundle without changing it:

```
scripts/sign-macos-linux.sh check APP.app
```

It fails if a resource bundle without an executable has its own `_CodeSignature`, or if one of
its files is missing from the parent `CodeResources`. Apple check made on 26 December 2026 on
the trial bundle: `codesign --verify --deep --strict --verbose=2` exits 0 and prints `valid on
disk` and `satisfies its Designated Requirement` (app, synthetic extension, entitlements and
hardened runtime).

## Real signature (Developer ID Application certificate)

The certificate and its key stay outside the repository and never go into a message. The
script receives the path of the file:

- `.p12` / `.pfx` with `--password-file` (password in a separate file, never as a command
  argument);
- or a unified PEM (certificate and private key in the same `.pem`).

Generic example:

```
RCODESIGN=/path/to/rcodesign scripts/sign-macos-linux.sh sign \
  --cert /outside-repo/developer-id.p12 \
  --password-file /outside-repo/developer-id.password \
  dist/Auricula.app dist/Auricula-signed.app
```

By default, `sign` uses `--for-notarization`: the certificate must be issued by Apple, the
hardened runtime is enabled on every binary and the Apple timestamp is required (outgoing
network). The certificate and its password are copied into the private `chroot` only while
signing, then deleted with the temporary folder.

Entitlements per target: repeat `--entitlement RELATIVE_PATH=PLIST_FILE`, where
`RELATIVE_PATH` is the path of the binary or nested bundle from the root of the application.
Example for an application with an extension and an XPC service:

```
  --entitlement "Contents/MacOS/MyApp=/outside-repo/myapp.entitlements" \
  --entitlement "Contents/PlugIns/MyExtension.appex/Contents/MacOS/MyExtension=/outside-repo/extension.entitlements" \
  --entitlement "Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices/Downloader.xpc/Contents/MacOS/Downloader=/outside-repo/sparkle-downloader.entitlements"
```

A nested bundle that carries entitlements loses them if no `--entitlement` gives it any: they
must be provided for every binary that has some, without copying them from one target to
another. `--team-name NAME` is optional with an Apple certificate; it is only useful for the
trial.

`--offline` mode: same mechanics, without Apple and without a timestamp, with a test
certificate only (`--timestamp-url none`, no `--for-notarization`). It serves to check a
`.p12` or entitlements before the real certificate, never to publish.

## Notarization and stapling

First create the App Store Connect API key in the JSON format `rcodesign` expects, from the
issuer ID, the key ID and the `.p8` file downloaded from App Store Connect:

```
scripts/sign-macos-linux.sh encode-api-key \
  ISSUER_ID KEY_ID /outside-repo/AuthKey.p8 /outside-repo/notary-key.json
```

The output is created with mode 600. The API key must never enter the repository; the script
refuses a file located in the current git tree.

Submit a signed bundle (archive or package accepted by Apple's service):

```
scripts/sign-macos-linux.sh notarize \
  --api-key-file /outside-repo/notary-key.json --staple \
  dist/Auricula.zip
```

Options: `--wait` waits for the result without stapling, `--staple` waits then staples,
`--dry-run` only prints the command without contacting Apple. `staple` alone staples again a
bundle already notarized. After an interruption, `rcodesign notary-list` and
`rcodesign notary-wait` resume a submission with the same API key; `rcodesign notary-log`
gives the log of a refusal.

## Known limits today

- Developer ID certificate and App Store Connect API key not issued yet: the real signature,
  the Apple timestamp and the notarization submission have therefore not been exercised. Only
  the disposable self-signed certificate, the offline test `.p12`, the entitlements per target
  and the encoding of a dummy API key have been.
- Notarization needs a bundle signed with a real Apple certificate and a network allowed to
  reach Apple; no guarantee of acceptance by Apple is given before the first real submission.
