#!/usr/bin/env bash
set -euo pipefail

ROOT="/workspace"
PREBUILT="$ROOT/prebuilt"
TMP="$ROOT/.tmp_revanced"
TOOLS="$TMP/tools"
mkdir -p "$TMP" "$TOOLS"

log(){ printf "[revanced] %s\n" "$*"; }
die(){ printf "[error] %s\n" "$*" >&2; exit 1; }

need(){ command -v "$1" >/dev/null 2>&1 || die "missing tool: $1"; }
need curl
need jq
need java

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

update_revanced_tools(){
	log "Fetching ReVanced tooling (CLI, patches, integrations)"
	mkdir -p "$TOOLS"
	local cli_url patches_url integrations_url
	cli_url=$(fetch_latest_asset_url "revanced/revanced-cli" "revanced-cli-.*all.*\\.jar$")
	patches_url=$(fetch_latest_asset_url "revanced/revanced-patches" "\\.rvp$")
	# integrations sometimes released as APK
	integrations_url=$(fetch_latest_asset_url "revanced/revanced-integrations" "\\.apk$")
	[ -n "${cli_url:-}" ] || die "Could not find revanced-cli jar"
	[ -n "${patches_url:-}" ] || die "Could not find revanced-patches rvp"
	[ -n "${integrations_url:-}" ] || die "Could not find revanced-integrations apk"
	log "CLI: $cli_url"
	log "Patches: $patches_url"
	log "Integrations: $integrations_url"
	curl -fL "$cli_url" -o "$TOOLS/revanced-cli.jar"
	curl -fL "$patches_url" -o "$TOOLS/revanced-patches.rvp"
	curl -fL "$integrations_url" -o "$TOOLS/revanced-integrations.apk"
	log "Tooling saved under $TOOLS"
}

patch_youtube(){
	# $1: base YouTube apk path
	local base out
	base="$1"
	[ -f "$base" ] || die "Base YouTube APK not found: $base"
	[ -f "$TOOLS/revanced-cli.jar" ] || die "Missing CLI: run '$0 tools' first"
	[ -f "$TOOLS/revanced-patches.jar" ] || die "Missing patches: run '$0 tools' first"
	[ -f "$TOOLS/revanced-integrations.apk" ] || die "Missing integrations: run '$0 tools' first"
	mkdir -p "$PREBUILT/tube"
	out="$PREBUILT/tube/tube.apk"
	log "Patching YouTube -> $out"
	# Use a temporary keystore if not provided
	local ks="$TMP/debug.keystore"
	if [ ! -f "$ks" ]; then
		log "Generating debug keystore"
		keytool -genkeypair -v -keystore "$ks" -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1 || die "keytool failed"
	fi
	java -jar "$TOOLS/revanced-cli.jar" \
		-a "$base" \
		-o "$out" \
		-b "$TOOLS/revanced-patches.jar" \
		-m "$TOOLS/revanced-integrations.apk" \
		--keystore "$ks" --keystore-entry-alias androiddebugkey --keystore-pass android --keystore-entry-pass android || die "ReVanced CLI patching failed"
	log "Patched APK saved: $out"
}

usage(){
	echo "Usage: $0 <command> [args]"
	echo "  microg                 Fetch latest MicroG to prebuilt/microg/microg.apk"
	echo "  tools                  Fetch latest ReVanced CLI/Patches/Integrations"
	echo "  tube <base_youtube>    Patch provided YouTube base APK and save to prebuilt/tube/tube.apk"
}

case "${1:-}" in
	microg)
		update_microg
		;;
	tools)
		update_revanced_tools
		;;
	tube)
		shift || true
		[ -n "${1:-}" ] || { usage; exit 1; }
		patch_youtube "$1"
		;;
	*)
		usage
		;;
 esac
