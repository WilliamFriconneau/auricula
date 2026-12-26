#!/usr/bin/env bash
# Signs a macOS application bundle from Linux with rcodesign (apple-codesign).
# Nested bundles, frameworks, XPC services, app extensions and per-target
# entitlements are all handled by rcodesign's recursive sign command.
#
# Modes:
#   self-test [APP] [OUTDIR]
#       Creates a disposable self-signed certificate, signs a COPY of APP
#       offline, adds a synthetic app extension and test entitlements, then
#       verifies every binary. Nothing is sent to Apple and no key leaves the
#       temporary workspace. OUTDIR receives the signed app and a report.
#   check APP
#       Checks that nested resource bundles (no executable) are not signed on
#       their own and that every one of their files is sealed by the parent
#       bundle's CodeResources. Apple's strict verification rejects otherwise.
#   sign --cert FILE [--password-file FILE] [--entitlement REL=PATH]...
#        [--team-name NAME] [--offline] INPUT.app OUTPUT.app
#       Release signing uses --for-notarization and Apple's timestamp server,
#       so it needs a real Developer ID Application certificate and network.
#       --cert is a unified PEM (certificate + private key) or a .p12/.pfx;
#       a .p12 needs --password-file. --entitlement maps a path relative to
#       the app (a Mach-O or a nested bundle) to an entitlements plist.
#       --offline signs with --timestamp-url none and no notarization mode;
#       it is only for disposable test certificates.
#   notarize --api-key-file FILE [--wait] [--staple] [--dry-run] PATH
#       Submits PATH to Apple's notarization service. --dry-run only prints
#       the command. The API key JSON is made by encode-api-key.
#   staple [--dry-run] PATH
#       Staples an existing notarization ticket.
#   encode-api-key ISSUER_ID KEY_ID PRIVATE_KEY_P8 OUTPUT_JSON
#       Encodes an App Store Connect API key into one JSON file (mode 600).
#
# Secrets (certificate, password, API key) must stay outside repositories and
# chat. Point this script at them in place, or at a protected local file.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RCODESIGN="${RCODESIGN:-}"
if [ -z "$RCODESIGN" ]; then
  for candidate in \
    "$SCRIPT_DIR/rcodesign" \
    "$SCRIPT_DIR/../tools/rcodesign/rcodesign" \
    "$(command -v rcodesign 2>/dev/null || true)"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then RCODESIGN="$candidate"; break; fi
  done
fi

WORK=""
ROOT=""
cleanup() {
  if [ -n "$WORK" ] && [ -d "$WORK" ]; then rm -rf "$WORK"; fi
}
trap cleanup EXIT INT TERM HUP

fail() { echo "sign-macos-linux: $*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }

need_rcodesign() {
  [ -n "$RCODESIGN" ] && [ -x "$RCODESIGN" ] || \
    fail "rcodesign introuvable: posez RCODESIGN=/chemin/vers/rcodesign (version 0.29.0 attendue)"
}

usage() {
  sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'
}

# rcodesign is a static Linux binary. Signing runs inside a private directory
# tree entered with a user+pid namespace and, for offline work, a network
# namespace with no external interfaces. Network access for a future real
# signing/notarization is only available in the online chroot.
make_workspace() {
  need_rcodesign
  local unshare chroot_cmd
  unshare="$(command -v unshare || true)"
  chroot_cmd="$(command -v chroot || true)"
  [ -n "$unshare" ] || fail "unshare est requis (util-linux)"
  [ -n "$chroot_cmd" ] || fail "chroot est requis"
  umask 077
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/sign-macos-linux.XXXXXXXX")"
  chmod 700 "$WORK"
  ROOT="$WORK/root"
  mkdir -p "$ROOT/work" "$ROOT/certs" "$ROOT/tmp" "$ROOT/dev"
  chmod 755 "$ROOT" "$ROOT/work" "$ROOT/certs" "$ROOT/tmp"
  cp "$RCODESIGN" "$ROOT/rcodesign"
  chmod 755 "$ROOT/rcodesign"
  # rcodesign does not need /dev/null for sign/verify, but providing it avoids
  # surprises in logging code.
  if [ -e /dev/null ]; then cp -a --no-preserve=ownership /dev/null "$ROOT/dev/null" 2>/dev/null || true; fi
  UN_SHARE="$unshare"
  CHROOT_CMD="$chroot_cmd"
}

in_container() {
  # $1 = offline (1) or online (0); remaining args = command inside chroot
  local offline="$1"; shift
  local flags=(-Ur -p -f)
  if [ "$offline" = 1 ]; then flags+=(-n); fi
  "$UN_SHARE" "${flags[@]}" -- "$CHROOT_CMD" "$ROOT" "$@"
}

copy_net_config_for_online() {
  # Best effort: a future online sign needs DNS and CA roots inside the chroot.
  for f in /etc/resolv.conf /etc/hosts /etc/nsswitch.conf; do
    [ -r "$f" ] || continue
    mkdir -p "$ROOT/etc"
    cp -L "$f" "$ROOT/etc/$(basename "$f")"
  done
  if [ -d /etc/ssl/certs ]; then
    mkdir -p "$ROOT/etc/ssl/certs"
    cp -aL /etc/ssl/certs/. "$ROOT/etc/ssl/certs/" 2>/dev/null || true
  fi
}

bundle_info() {
  # Reads CFBundleExecutable and CFBundleIdentifier from an Info.plist.
  python3 - "$1" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as f:
    p = plistlib.load(f)
exe = p.get('CFBundleExecutable')
bid = p.get('CFBundleIdentifier')
if not exe or not bid:
    raise SystemExit('Info.plist: CFBundleExecutable or CFBundleIdentifier missing')
print(exe)
print(bid)
PY
}

copy_entitlements() {
  # Copies one host plist into the private chroot; sets ENT_ARGS entry.
  local rel="$1" src="$2" n="$3"
  [ -f "$src" ] || fail "droits introuvables: $src"
  case "$rel" in /*|*..*) fail "chemin de droits invalide (relatif, sans ..): $rel" ;; esac
  local dest="/certs/entitlements/$n.plist"
  mkdir -p "$ROOT/certs/entitlements"
  cp "$src" "$ROOT$dest"
  chmod 600 "$ROOT$dest"
  ENT_ARGS+=("--entitlements-xml-file" "$rel:$dest")
}

list_resource_bundles() {
  # Prints, relative to APP, every nested bundle that has no executable:
  # such a resource bundle must be sealed by its parent, not signed alone.
  python3 - "$1" <<'PY'
import os, plistlib, sys
root = os.path.abspath(sys.argv[1])
for dirpath, dirnames, filenames in os.walk(root):
    if os.path.basename(dirpath) != 'Contents' or 'Info.plist' not in filenames:
        continue
    bundle = os.path.dirname(dirpath)
    if bundle == root:
        continue
    try:
        with open(os.path.join(dirpath, 'Info.plist'), 'rb') as f:
            p = plistlib.load(f)
    except Exception:
        continue
    exe = p.get('CFBundleExecutable')
    if exe and os.path.isfile(os.path.join(dirpath, 'MacOS', exe)):
        continue
    print(os.path.relpath(bundle, root))
PY
}

collect_resource_excludes() {
  RESOURCE_EXCLUDES=()
  local rel
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    RESOURCE_EXCLUDES+=(--exclude "$rel")
  done < <(list_resource_bundles "$1")
}

assert_resource_sealing() {
  # Apple's codesign --verify --deep --strict rejects a resource bundle that got
  # its own _CodeSignature (file added) or files the parent CodeResources misses.
  local app="$1"
  python3 - "$app" <<'PY'
import os, plistlib, sys
root = os.path.abspath(sys.argv[1])
bundles = []
for dirpath, dirnames, filenames in os.walk(root):
    if os.path.basename(dirpath) != 'Contents' or 'Info.plist' not in filenames:
        continue
    bundle = os.path.dirname(dirpath)
    if bundle == root:
        continue
    try:
        with open(os.path.join(dirpath, 'Info.plist'), 'rb') as f:
            p = plistlib.load(f)
    except Exception:
        continue
    exe = p.get('CFBundleExecutable')
    if exe and os.path.isfile(os.path.join(dirpath, 'MacOS', exe)):
        continue
    bundles.append(bundle)
if not bundles:
    print('rcodesign resource sealing: aucun bundle de ressources')
    raise SystemExit(0)
parent = os.path.join(root, 'Contents', '_CodeSignature', 'CodeResources')
if not os.path.isfile(parent):
    raise SystemExit('resource sealing: CodeResources du parent introuvable: ' + parent)
with open(parent, 'rb') as f:
    data = plistlib.load(f)
keys = set(data.get('files', {})) | set(data.get('files2', {}))
contents = os.path.join(root, 'Contents')
errors, sealed = [], 0
for bundle in bundles:
    relbundle = os.path.relpath(bundle, root)
    own = os.path.join(bundle, 'Contents', '_CodeSignature')
    if os.path.exists(own):
        errors.append(f'{relbundle}: signature interne interdite (Contents/_CodeSignature)')
    for dirpath, dirnames, filenames in os.walk(bundle):
        for name in filenames:
            path = os.path.join(dirpath, name)
            rel = os.path.relpath(path, contents).replace(os.sep, '/')
            sealed += 1
            if rel not in keys:
                errors.append(f'{relbundle}: fichier absent du CodeResources parent: {rel}')
if errors:
    print('rcodesign resource sealing: ECHEC', file=sys.stderr)
    for e in errors:
        print('  ' + e, file=sys.stderr)
    raise SystemExit(1)
print(f'rcodesign resource sealing: {sealed} fichier(s) dans {len(bundles)} bundle(s) de ressources scelles par le parent, aucun _CodeSignature interne')
PY
}

verify_binaries() {
  # Verifies each Mach-O main executable in the signed bundle with rcodesign.
  local app="$ROOT/work/Output.app" n=0
  # List bundle executables from every Info.plist (app, nested bundles,
  # frameworks, XPC services, app extensions).
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    in_container 1 /rcodesign verify "/work/Output.app/$rel" >/dev/null
    n=$((n + 1))
  done < <(python3 - "$app" <<'PY'
import os, plistlib, sys
root = sys.argv[1]
seen = set()
for dirpath, dirnames, filenames in os.walk(root):
    if 'Info.plist' not in filenames:
        continue
    plist = os.path.join(dirpath, 'Info.plist')
    try:
        with open(plist, 'rb') as f:
            p = plistlib.load(f)
    except Exception:
        continue
    exe = p.get('CFBundleExecutable')
    if not exe:
        continue
    cand = os.path.join(dirpath, 'MacOS', exe)
    if not os.path.isfile(cand):
        continue
    rel = os.path.relpath(cand, root)
    if rel not in seen:
        seen.add(rel)
        print(rel)
PY
)
  [ "$n" -gt 0 ] || fail "aucun exécutable trouvé dans le paquet signé"
  say "rcodesign verify: $n binaire(s) sans problème"
  assert_resource_sealing "$app"
}

write_report() {
  local report="$1" label="$2"
  local app="$ROOT/work/Output.app"
  {
    echo "Essai de signature macOS sous Linux, $label"
    echo "rcodesign: $("$RCODESIGN" --version)"
    echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo
    echo "== rcodesign verify =="
    local rel
    while IFS= read -r rel; do
      [ -n "$rel" ] || continue
      echo "-- $rel"
      in_container 1 /rcodesign verify "/work/Output.app/$rel"
    done < <(python3 - "$app" <<'PY'
import os, plistlib, sys
root = sys.argv[1]
seen = set()
for dirpath, dirnames, filenames in os.walk(root):
    if 'Info.plist' not in filenames:
        continue
    try:
        with open(os.path.join(dirpath, 'Info.plist'), 'rb') as f:
            p = plistlib.load(f)
    except Exception:
        continue
    exe = p.get('CFBundleExecutable')
    if not exe:
        continue
    cand = os.path.join(dirpath, 'MacOS', exe)
    if os.path.isfile(cand):
        rel = os.path.relpath(cand, root)
        if rel not in seen:
            seen.add(rel); print(rel)
PY
)
    echo
    echo "== scellement des bundles de ressources =="
    assert_resource_sealing "$app"
    echo
    echo "== signatures (extraits publics) =="
    # Detailed public signature fields for every executable, without any key.
    python3 - "$app" "$RCODESIGN" <<'PY'
import os, plistlib, subprocess, sys
root, rc = sys.argv[1], sys.argv[2]
seen = set()
for dirpath, dirnames, filenames in os.walk(root):
    if 'Info.plist' not in filenames:
        continue
    try:
        with open(os.path.join(dirpath, 'Info.plist'), 'rb') as f:
            p = plistlib.load(f)
    except Exception:
        continue
    exe = p.get('CFBundleExecutable')
    if not exe:
        continue
    cand = os.path.join(dirpath, 'MacOS', exe)
    if not os.path.isfile(cand):
        continue
    rel = os.path.relpath(cand, root)
    if rel in seen:
        continue
    seen.add(rel)
    out = subprocess.run([rc, 'print-signature-info', cand], capture_output=True, text=True)
    print(f"-- {rel}")
    seen = set()
    in_ent = False
    for line in out.stdout.splitlines():
        s = line.strip()
        if 'entitlements_plist:' in s:
            in_ent = True
            if s not in seen:
                seen.add(s); print(s)
            continue
        if in_ent:
            if s == '- </plist>':
                in_ent = False
                continue
            if s.startswith('- ') and s not in seen:
                seen.add(s); print(s)
            continue
        if any(k in s for k in ('identifier:', 'team_name:', 'flags:', 'runtime_version:', 'subject:')):
            if s not in seen:
                seen.add(s); print(s)
PY
    echo
    echo "== fichiers =="
    find "$app" -maxdepth 4 -type f -print | sed "s|$app/||" | sort
  } > "$report"
}

run_self_test() {
  local app="${1:-dist/Auricula.app}" out="${2:-pilot-sign-test}"
  [ -d "$app" ] || fail "paquet introuvable: $app"
  app="$(cd "$app" && pwd)"
  make_workspace
  say "Essai hors réseau dans un espace isolé (certificat auto-signé jetable)..."
  cp -a "$app" "$ROOT/work/Input.app"
  local exe bid
  exe="$(bundle_info "$ROOT/work/Input.app/Contents/Info.plist" | sed -n '1p')"
  bid="$(bundle_info "$ROOT/work/Input.app/Contents/Info.plist" | sed -n '2p')"
  [ -x "$ROOT/work/Input.app/Contents/MacOS/$exe" ] || \
    fail "exécutable principal introuvable: Contents/MacOS/$exe"
  # Synthetic extension and test entitlements: they live only in this
  # disposable copy and only prove that nested signing and rights work.
  local ext_rel="Contents/PlugIns/AuriculaPilot.appex"
  mkdir -p "$ROOT/work/Input.app/$ext_rel/Contents/MacOS"
  cp -a "$ROOT/work/Input.app/Contents/MacOS/$exe" \
    "$ROOT/work/Input.app/$ext_rel/Contents/MacOS/AuriculaPilot"
  cat > "$ROOT/work/Input.app/$ext_rel/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleExecutable</key><string>AuriculaPilot</string>
<key>CFBundleIdentifier</key><string>${bid}.pilot</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleName</key><string>AuriculaPilot</string>
<key>CFBundlePackageType</key><string>XPC!</string>
<key>CFBundleShortVersionString</key><string>0.0.1</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
  cat > "$ROOT/certs/main.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>dev.loculus.pilot.main</key><true/>
</dict></plist>
PLIST
  cat > "$ROOT/certs/extension.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>dev.loculus.pilot.extension</key><true/>
</dict></plist>
PLIST
  chmod 600 "$ROOT/certs/main.entitlements" "$ROOT/certs/extension.entitlements"
  collect_resource_excludes "$ROOT/work/Input.app"
  in_container 1 /rcodesign generate-self-signed-certificate \
    --person-name "Auricula Pilot" --profile developer-id-application \
    --team-id PILOTTEAM --validity-days 1 \
    --pem-unified-file /certs/pilot.pem >"$ROOT/generate.log" 2>&1 || \
    { cat "$ROOT/generate.log" >&2; fail "génération du certificat jetable impossible"; }
  in_container 1 /rcodesign sign \
    --pem-file /certs/pilot.pem --timestamp-url none --team-name PILOTTEAM \
    --code-signature-flags runtime \
    --code-signature-flags "Contents/MacOS/$exe:runtime" \
    --code-signature-flags "$ext_rel/Contents/MacOS/AuriculaPilot:runtime" \
    --entitlements-xml-file "Contents/MacOS/$exe:/certs/main.entitlements" \
    --entitlements-xml-file "$ext_rel/Contents/MacOS/AuriculaPilot:/certs/extension.entitlements" \
    ${RESOURCE_EXCLUDES[@]+"${RESOURCE_EXCLUDES[@]}"} \
    /work/Input.app /work/Output.app >"$ROOT/sign.log" 2>&1 || \
    { cat "$ROOT/sign.log" >&2; fail "signature impossible"; }
  verify_binaries
  [ -d "$out" ] || mkdir -p "$out"
  out="$(cd "$out" && pwd)"
  local signed="$out/Auricula-pilot-signed.app"
  [ ! -e "$signed" ] || fail "sortie déjà présente: $signed (choisissez un autre dossier)"
  cp -a "$ROOT/work/Output.app" "$signed"
  write_report "$out/pilot-report.txt" "certificat auto-signé jetable"
  tar -czf "$out/pilot-signed.tar.gz" -C "$out" "Auricula-pilot-signed.app"
  say "Signé et vérifié: $signed"
  say "Archive pour la machine virtuelle: $out/pilot-signed.tar.gz"
  say "Rapport (sans clé): $out/pilot-report.txt"
  say "Aucun octet envoyé à Apple (espace réseau isolé)."
}

check_cmd() {
  [ $# -eq 1 ] || fail "check: APP attendu"
  [ -d "$1" ] || fail "paquet introuvable: $1"
  assert_resource_sealing "$1"
}

entitlement_specs=()
sign_cmd() {
  local cert="" password_file="" team_name="" offline=0
  local input="" output=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --cert) cert="${2:-}"; shift 2 ;;
      --password-file) password_file="${2:-}"; shift 2 ;;
      --entitlement) entitlement_specs+=("${2:-}"); shift 2 ;;
      --team-name) team_name="${2:-}"; shift 2 ;;
      --offline) offline=1; shift ;;
      -h|--help) usage; exit 0 ;;
      --*) fail "option inconnue pour sign: $1" ;;
      *) if [ -z "$input" ]; then input="$1"; elif [ -z "$output" ]; then output="$1"; else fail "argument en trop: $1"; fi; shift ;;
    esac
  done
  [ -n "$cert" ] || fail "sign: --cert FILE est requis"
  [ -n "$input" ] && [ -n "$output" ] || fail "sign: INPUT.app OUTPUT.app attendus"
  [ -d "$input" ] || fail "paquet introuvable: $input"
  input="$(cd "$input" && pwd)"
  [ ! -e "$output" ] || fail "la sortie existe déjà: $output"
  output="$(python3 - "$output" <<'PY'
import os, sys
p = os.path.abspath(sys.argv[1])
d = os.path.dirname(p)
os.makedirs(d, exist_ok=True)
print(os.path.join(os.path.realpath(d), os.path.basename(p)))
PY
)"
  [ -f "$cert" ] || fail "certificat introuvable: $cert"
  local case_cert
  case "${cert,,}" in
    *.p12|*.pfx) case_cert=p12 ;;
    *.pem) case_cert=pem ;;
    *) fail "certificat: fournir un .p12/.pfx ou un PEM unifié (certificat + clé)" ;;
  esac
  if [ "$case_cert" = p12 ]; then
    [ -n "$password_file" ] && [ -f "$password_file" ] || \
      fail "un .p12 exige --password-file FILE (le mot de passe n'est jamais passé en argument)"
  elif [ -n "$password_file" ]; then
    fail "--password-file ne sert qu'avec un .p12/.pfx"
  fi
  make_workspace
  if [ "$offline" = 1 ]; then
    say "Signature hors réseau (certificat de test uniquement, aucun envoi à Apple)..."
  else
    say "Signature de version avec --for-notarization (horodatage Apple requis)..."
    copy_net_config_for_online
  fi
  cp -a "$input" "$ROOT/work/Input.app"
  mkdir -p "$ROOT/certs"
  if [ "$case_cert" = p12 ]; then
    cp "$cert" "$ROOT/certs/signing.p12"
    cp "$password_file" "$ROOT/certs/password"
    chmod 600 "$ROOT/certs/signing.p12" "$ROOT/certs/password"
  else
    cp "$cert" "$ROOT/certs/signing.pem"
    chmod 600 "$ROOT/certs/signing.pem"
  fi
  ENT_ARGS=()
  collect_resource_excludes "$ROOT/work/Input.app"
  local n=0 spec rel src
  for spec in ${entitlement_specs[@]+"${entitlement_specs[@]}"}; do
    case "$spec" in
      *=*) rel="${spec%%=*}"; src="${spec#*=}" ;;
      *) fail "--entitlement attend REL_PATH=FICHIER: $spec" ;;
    esac
    n=$((n + 1))
    copy_entitlements "$rel" "$src" "$n"
  done
  local -a args=(/rcodesign sign)
  if [ "$case_cert" = p12 ]; then
    args+=(--p12-file /certs/signing.p12 --p12-password-file /certs/password)
  else
    args+=(--pem-file /certs/signing.pem)
  fi
  if [ -n "$team_name" ]; then args+=(--team-name "$team_name"); fi
  if [ "$offline" = 1 ]; then
    args+=(--timestamp-url none)
  else
    args+=(--for-notarization)
  fi
  args+=(${ENT_ARGS[@]+"${ENT_ARGS[@]}"})
  args+=(${RESOURCE_EXCLUDES[@]+"${RESOURCE_EXCLUDES[@]}"})
  args+=(/work/Input.app /work/Output.app)
  in_container "$offline" "${args[@]}" >"$ROOT/sign.log" 2>&1 || \
    { cat "$ROOT/sign.log" >&2; fail "signature impossible"; }
  verify_binaries
  cp -a "$ROOT/work/Output.app" "$output"
  say "Paquet signé: $output"
}

notarize_cmd() {
  local key="" wait=0 staple=0 dry=0 path=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --api-key-file) key="${2:-}"; shift 2 ;;
      --wait) wait=1; shift ;;
      --staple) staple=1; shift ;;
      --dry-run) dry=1; shift ;;
      -h|--help) usage; exit 0 ;;
      --*) fail "option inconnue pour notarize: $1" ;;
      *) [ -z "$path" ] || fail "un seul chemin attendu"; path="$1"; shift ;;
    esac
  done
  [ -n "$key" ] && [ -f "$key" ] || fail "notarize: --api-key-file JSON requis"
  [ -n "$path" ] && [ -e "$path" ] || fail "notarize: chemin introuvable"
  if git -C "${PWD:-/}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    local top key_abs
    top="$(git -C "$PWD" rev-parse --show-toplevel)"
    key_abs="$(realpath "$key")"
    case "$key_abs" in "$top"/*) fail "la clé API ne doit pas être dans le dépôt" ;; esac
  fi
  need_rcodesign
  local -a args=("$RCODESIGN" notary-submit --api-key-file "$key")
  if [ "$staple" = 1 ]; then args+=(--staple); elif [ "$wait" = 1 ]; then args+=(--wait); fi
  args+=("$path")
  if [ "$dry" = 1 ]; then
    printf 'commande prévue (aucun envoi): '
    printf '%q ' "${args[@]}"; printf '\n'
    return 0
  fi
  say "Envoi à Apple pour notarisation: $path"
  "${args[@]}"
}
staple_cmd() {
  local dry=0 path=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) dry=1; shift ;;
      -h|--help) usage; exit 0 ;;
      --*) fail "option inconnue pour staple: $1" ;;
      *) [ -z "$path" ] || fail "un seul chemin attendu"; path="$1"; shift ;;
    esac
  done
  [ -n "$path" ] && [ -e "$path" ] || fail "staple: chemin introuvable"
  need_rcodesign
  if [ "$dry" = 1 ]; then printf 'commande prévue (aucun envoi): %q staple %q\n' "$RCODESIGN" "$path"; return 0; fi
  "$RCODESIGN" staple "$path"
}
encode_key_cmd() {
  local issuer="${1:-}" key_id="${2:-}" p8="${3:-}" out="${4:-}"
  [ -n "$issuer" ] && [ -n "$key_id" ] && [ -f "$p8" ] && [ -n "$out" ] || \
    fail "encode-api-key: ISSUER_ID KEY_ID PRIVATE_KEY_P8 OUTPUT_JSON"
  [ ! -e "$out" ] || fail "sortie déjà présente: $out"
  need_rcodesign
  umask 077
  "$RCODESIGN" encode-app-store-connect-api-key --output-path "$out" "$issuer" "$key_id" "$p8"
  chmod 600 "$out"
  say "Clé API encodée: $out (mode 600, à garder hors du dépôt)"
}

case "${1:-}" in
  self-test) shift; run_self_test "$@" ;;
  sign) shift; sign_cmd "$@" ;;
  check) shift; check_cmd "$@" ;;
  notarize) shift; notarize_cmd "$@" ;;
  staple) shift; staple_cmd "$@" ;;
  encode-api-key) shift; encode_key_cmd "$@" ;;
  -h|--help|help) usage ;;
  *) usage >&2; exit 2 ;;
esac
