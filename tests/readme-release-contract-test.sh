#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
README="$ROOT/README.md"

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

require_literal() {
  local expected="$1"
  local description="$2"
  grep -Fq -- "$expected" "$README" || fail "README must include $description: $expected"
}

absolute_local_path_check() {
  local file="$1"
  local absolute_local_path_pattern='/(Users|home)/[^[:space:]]+'
  local grep_status=0

  grep -Eqi -- "$absolute_local_path_pattern" "$file" >/dev/null || grep_status=$?
  case "$grep_status" in
    0) return 1 ;;
    1) return 0 ;;
    *) fail "could not inspect README for absolute local filesystem paths" ;;
  esac
}

require_highlight_bullet() {
  local description="$1"
  shift

  local bullet expected matches
  while IFS= read -r bullet; do
    [[ "$bullet" =~ ^[-*+][[:space:]] ]] || continue
    matches=1
    for expected in "$@"; do
      if ! grep -Eqi -- "$expected" <<< "$bullet"; then
        matches=0
        break
      fi
    done
    [[ "$matches" == "1" ]] && return
  done <<< "$highlights"

  fail "README 2.2 Highlights must include a bullet for $description"
}

[[ -f "$README" ]] || fail "README.md is missing"

TMP="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP"
}
trap cleanup EXIT INT TERM

README_SOURCE_HASH="$(cksum "$README")"
README_PROBE="$TMP/readme-contract-probe.md"
cp "$README" "$README_PROBE"
cmp -s "$README" "$README_PROBE" || fail "README probe must start as an exact source snapshot"
printf '\n/%s/%s\n' 'home' 'readme-contract-probe' >>"$README_PROBE"
if absolute_local_path_check "$README_PROBE"; then
  fail "absolute local path detector must reject the generic README probe"
fi
[[ "$(cksum "$README")" == "$README_SOURCE_HASH" ]] || fail "README source changed during probe"

for public_file in "$README" "$ROOT/compose.yaml" "$ROOT/.env.example" "$ROOT/install.sh"; do
  if ! absolute_local_path_check "$public_file"; then
    fail "public release files must not expose absolute local filesystem paths"
  fi
  if grep -Eqi -- 'github\.com/RamboRogers/cybercord([/#[:space:]]|$)' "$public_file"; then
    fail "public release files must not link to private source"
  fi
done

highlight_count="$(awk '$0 == "## ✦ 2.2 Highlights" { count++ } END { print count + 0 }' "$README")"
[[ "$highlight_count" == "1" ]] || fail "README must contain exactly one heading: ## ✦ 2.2 Highlights"

highlights="$(awk '
  $0 == "## ✦ 2.2 Highlights" { in_highlights = 1; next }
  in_highlights {
    compact = $0
    gsub(/[[:space:]]/, "", compact)
    if ($0 ~ /^#{1,6}[[:space:]]/ || compact ~ /^---+$/ || compact ~ /^\*\*\*+$/ || compact ~ /^___+$/) {
      exit
    }
    print
  }
' "$README")"
highlight_bullet_count="$(awk '/^[-*+][[:space:]]+/ { count++ } END { print count + 0 }' <<< "$highlights")"
[[ "$highlight_bullet_count" == "7" ]] || \
  fail "README 2.2 Highlights must contain exactly seven bullet entries"

require_highlight_bullet "meetings from saved servers, separate sign-in, original invite host, and no federation" \
  'Meetings on saved servers' 'separate sign-in' 'links open on the server hosting the meeting' 'not federation'

require_highlight_bullet "mobile same-account voice handoff without ending either login" \
  'Mobile voice handoff' 'same account' 'another device' 'without signing either device out' \
  'direct connection' 'same room'

require_highlight_bullet "optional authenticator-app protection and recovery" \
  'Optional two-factor authentication' 'authenticator app' 'one-time recovery codes'

require_highlight_bullet "link-based meetings, creator End, and the encryption boundary" \
  'The Meetings Release' 'display name' 'creator' 'End' \
  'encrypted in transit' 'not end-to-end encrypted' 'Multi-camera view' 'speaking indicators'

require_highlight_bullet "member appearance themes and continuity" \
  'Eleven complete themes' 'Settings[[:space:]]+→[[:space:]]+Appearance' \
  'every member' 'voice' 'drafts'

require_highlight_bullet "combined voice controls, diagnostics, and recovery" \
  'Opus' '12[[:space:]]*kbps' 'Auto' 'CPU[[:space:]]+Light' \
  'diagnostics' '(recovery|recover)' 'mute/deafen' 'after sleep' 'false join/leave'
require_highlight_bullet "combined social features and opt-in browser/OS notifications" \
  'accessible unread' 'counts' '@username' 'opt-in' 'browser/OS notifications'

for mobile_scope_phrase in \
  'native iOS speech-buffer fix' \
  'complete microphone batches in a bounded buffer' \
  'not delivered by this server update' \
  'no iOS/iPadOS binary, App Store/TestFlight distribution, or configured APNs service'; do
  grep -Fq -- "$mobile_scope_phrase" <<< "$highlights" || \
    fail "README must prominently distinguish native-only mobile scope: $mobile_scope_phrase"
done

for implementation_led_term in \
  'previous PCM path' \
  'libopus-wasm' \
  'WebCodecs' \
  'wazero' \
  'fMP4' \
  'WEBKIT_DISABLE_DMABUF_RENDERER'; do
  if grep -Fqi -- "$implementation_led_term" <<< "$highlights"; then
    fail "README 2.2 Highlights must not expose implementation-led term: $implementation_led_term"
  fi
done

intro_line="$(awk '/^CyberCord is / { print NR; exit }' "$README")"
highlight_line="$(awk '$0 == "## ✦ 2.2 Highlights" { print NR; exit }' "$README")"
why_line="$(awk '$0 == "## ✦ Why CyberCord" { print NR; exit }' "$README")"
[[ -n "$intro_line" ]] || fail "README product introduction is missing"
[[ -n "$why_line" ]] || fail "README Why CyberCord heading is missing"
[[ "$intro_line" -lt "$highlight_line" && "$highlight_line" -lt "$why_line" ]] || \
  fail "2.2 Highlights must appear after the product introduction and before Why CyberCord"

for required_phrase in \
  '2.2.2 is a server/WebUI update.' \
  'Enhancements and fixes for screen sharing continuity' \
  'Manage CyberCord servers' \
  'separate account on each target server' \
  'saved connection list belongs to your home-server account' \
  'home server relays the selected server' \
  'Switching servers leaves current voice and stops screen/camera sharing' \
  'Removing a connection does not delete the remote account' \
  'Remembered sign-ins are optional and encrypted on the home server' \
  'both servers must be trusted' \
  'not federated rooms, chat, or shared media' \
  'Private LAN destinations require operator-approved CIDRs' \
  'internal-only backend network blocks outbound connections by default' \
  'CYBERCORD_CONNECTED_SERVER_ALLOWED_CIDRS' \
  'connected-servers.key' \
  'native-only, not a browser audio fix' \
  'optional engineering work, not an upstream mobile release' \
  'same account joins voice on another device' \
  'both devices stay signed in' \
  'Saved-server relay handoff is not yet qualified' \
  'Settings → Server overview → Server icon' \
  'icon is publicly readable' \
  'The Meetings Release' \
  'zero-friction, private, self-hosted replacement for ordinary meeting products' \
  'guests join with only a display name' \
  'not end-to-end encrypted' \
  'Settings → Audio → Voice bandwidth' \
  'Low bandwidth — selected' \
  '12 kbps up and 12 kbps down' \
  'CPU Light is independent of bandwidth' \
  'voice diagnostics panel reports the current codec' \
  'retains mute/deafen during reconnects' \
  'not a guarantee on weak networks, acoustic quality, or unqualified physical devices' \
  'accessible unread shimmer' \
  '`@username`' \
  'current-room members' \
  'directed toast' \
  'rate-limited ding' \
  'Settings → Notifications' \
  'browser/OS notifications' \
  'app, tab, PWA, or desktop shell is running' \
  'The browser/desktop interface does not provide closed-app push notifications' \
  'server binary defaults the advanced voice-resilience gates to `false`' \
  'Compose stack and `docker run` example set them to `true` explicitly' \
  'Windows/Linux desktop v2.0.0 and macOS v0.1.2 downloads remain unchanged' \
  'CYBERCORD_PUBLIC_ORIGIN' \
  'CYBERCORD_MEETINGS_ENABLED=true' \
  'do not pause screen/camera sharing or attachment uploads' \
  'not synchronized across devices' \
  'CyberCord is not end-to-end encrypted' \
  'Argon2id and per-password salts' \
  'Settings → Security' \
  'one-time recovery codes' \
  'keep `totp.key` with the database' \
  'Do not downgrade to a build that does not enforce enrolled 2FA' \
  'soft delete, not an immediate database purge' \
  '90-day retention limit' \
  'does not provide built-in encryption at rest' \
  'This does not mean zero external connections' \
  'Windows and Linux downloads are **unsigned**'; do
  require_literal "$required_phrase" "2.2.2 user-facing release detail"
done

for obsolete_claim in \
  'Voice protection can still remain visible for 30–60 seconds' \
  'permanently deleted' \
  'old conversations stop existing' \
  'CyberCord does not provide closed-app push notifications' \
  'Built-in MFA/2FA is not currently provided' \
  '2.1.5'; do
  if grep -Fq -- "$obsolete_claim" "$README"; then
    fail "README must not retain obsolete behavior or overpromise erasure: $obsolete_claim"
  fi
done

for internal_term in \
  'libopus-wasm' \
  'WebCodecs' \
  'wazero' \
  'fMP4' \
  'WEBKIT_DISABLE_DMABUF_RENDERER'; do
  if grep -Fqi -- "$internal_term" "$README"; then
    fail "README must not expose internal term: $internal_term"
  fi
done

release_base='https://github.com/RamboRogers/cybercordnow/releases/download/v2.0.0'
for public_artifact in \
  'CyberCord-Desktop-Windows-x64-setup.exe' \
  'CyberCord-Desktop-Windows-x64.msi' \
  'CyberCord-Desktop-Debian-amd64.deb' \
  'CyberCord-Desktop-Arch-x86_64.pkg.tar.zst'; do
  require_literal "$release_base/$public_artifact" "the retained public v2.0.0 artifact URL"
done

macos_release_base='https://github.com/RamboRogers/cybercordnow/releases/download/v0.1.2'
require_literal "$macos_release_base/CyberCord-Desktop-macOS-Apple-Silicon.dmg" "the retained macOS DMG URL"
require_literal "$macos_release_base/CyberCord-Desktop-macOS-Apple-Silicon.zip" "the retained macOS ZIP URL"
require_literal 'Developer ID signed and notarized' 'the retained macOS signing status'
require_literal "$release_base/SHA256SUMS.txt" 'the original Windows/Linux checksums'
require_literal "$macos_release_base/SHA256SUMS.txt" 'the original macOS checksums'
if ! grep -Eqi -- 'macOS.*unchanged[[:space:]]+for[[:space:]]+2\.2|unchanged[[:space:]]+for[[:space:]]+2\.2.*macOS' "$README"; then
  fail "README must label the macOS client unchanged for 2.2"
fi
if grep -Eqi -- 'releases/download/v2\.2\.[012]/.*CyberCord-Desktop|CyberCord-Desktop[^[:cntrl:]]*2\.2\.[012]' "$README"; then
  fail "README must not copy or relabel desktop downloads as v2.2 server updates"
fi

server_image='ghcr.io/ramborogers/cybercord-server'
versioned_references="$(grep -Eo -- "$server_image:[0-9]+\\.[0-9]+\\.[0-9]+" "$README" || true)"
versioned_count="$(printf '%s\n' "$versioned_references" | awk 'NF { count++ } END { print count + 0 }')"
[[ "$versioned_count" == "3" ]] || fail "README must contain exactly three versioned server image references"
while IFS= read -r versioned_reference; do
  [[ -z "$versioned_reference" ]] && continue
  [[ "$versioned_reference" == "$server_image:2.2.2" ]] || \
    fail "README server image reference must use v2.2.2: $versioned_reference"
done <<< "$versioned_references"

if ! grep -Eqi -- 'latest[^[:cntrl:]]*(tracks?|means|refers[[:space:]]+to|points[[:space:]]+to|is)[^[:cntrl:]]*newest[^[:cntrl:]]*verified[^[:cntrl:]]*public[^[:cntrl:]]*server[[:space:]-]+release' "$README"; then
  fail "README must state that latest tracks the newest verified public server release"
fi

printf 'PASS: README exposes the public CyberCord v2.2.2 server-only release contract\n'
