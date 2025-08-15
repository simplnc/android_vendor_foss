#!/usr/bin/env bash
set -euo pipefail

ROOT="/workspace"
PREBUILT="$ROOT/prebuilt"
TMP="$ROOT/.tmp_revanced"
mkdir -p "$TMP"

log(){ printf "[revanced] %s\n" "$*"; }
die(){ printf "[error] %s\n" "$*" >&2; exit 1; }

need(){ command -v "$1" >/dev/null 2>&1 || die "missing tool: $1"; }
need curl
need jq

fetch_latest_asset_url(){
	# $1: repo (owner/name)
	# $2: regex pattern for asset name
	local repo pattern
	repo="$1"
	pattern="$2"
	curl -fsSL "https://api.github.com/repos/${repo}/releases/latest" \
		| jq -r --arg re "$pattern" '.assets[] | select(.name | test($re)) | .browser_download_url' \
		| head -n1
}

update_microg(){
	log "Updating MicroG (app.revanced.android.gms)"
	mkdir -p "$PREBUILT/microg"
	local url out
	# Commonly used fork for ReVanced-compatible MicroG
	url=$(fetch_latest_asset_url "inotia00/VancedMicroG" "\\.apk$") || true
	if [ -z "${url:-}" ]; then
		# Fallback to official microG if fork not available
		url=$(fetch_latest_asset_url "microg/GmsCore" "\\.apk$") || die "Could not resolve MicroG APK URL"
	fi
	log "Downloading: $url"
	out="$PREBUILT/microg/microg.apk"
	curl -fL "$url" -o "$out"
	log "Saved: $out"
}

case "${1:-}" in
	microg)
		update_microg
		;;
	*)
		echo "Usage: $0 microg"
		;;
 esac
