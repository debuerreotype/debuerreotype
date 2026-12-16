#!/usr/bin/env bash
set -Eeuo pipefail

cd "$(dirname "$(readlink -f "$BASH_SOURCE")")"

_defaults() {
	export ARCH= TIMESTAMP='2017-01-01T00:00:00Z' SHA256=
}

combos=(
	'SUITE=stable    CODENAME=jessie  '
	'SUITE=jessie    CODENAME=""      '
	'SUITE=testing   CODENAME=stretch '
	'SUITE=stretch   CODENAME=""      '
	'SUITE=unstable  CODENAME=sid     '
	'SUITE=sid       CODENAME=""      '
	'SUITE=oldstable CODENAME=wheezy  '
	'SUITE=wheezy    CODENAME=""      '
	''
	'# EOL suites testing'
	# these (APT older than 0.7.21) cannot follow the redirects snapshot.debian.org does now, so they *require* squignix to follow them for us (which CI starts for every entry; see ".github/workflows/ci.yml" and https://github.com/tianon/squignix/pull/7)
	'SUITE=eol CODENAME=etch  '
	'SUITE=eol CODENAME=lenny '
	'SUITE=eol CODENAME=woody ARCH=i386 '
	'SUITE=eol CODENAME=jessie TIMESTAMP="2021-03-01T00:00:00Z" '
	''
	'# deb822 / usr-is-merged testing'
	# unstable shortly after merged-/usr started (2022-07-24), but before "init-system-helpers" started depending on "usrmerge | usr-is-merged" (which debootstrap only installs on its own when the codename is literally "bookworm", so unstable/testing snapshots from roughly 2022-09 until early 2025 do not bootstrap)
	'SUITE=unstable CODENAME="" TIMESTAMP="2022-08-01T00:00:00Z" '
	'SUITE=bookworm CODENAME="" TIMESTAMP="2022-09-30T00:00:00Z" '
	'SUITE=bullseye CODENAME="" TIMESTAMP="2022-09-30T00:00:00Z" '
	''
	'# "apt-get dist-clean" testing (APT 2.7.8+ keeps "Release" files)'
	'SUITE=trixie   CODENAME="" TIMESTAMP="2026-12-01T00:00:00Z" '
	''
	'# qemu-debootstrap testing'
	'ARCH=arm64   SUITE=jessie   CODENAME="" '
	# at this timestamp, these are both ports, and the ports keys in their rootfs have long since expired ("examples/debian.sh" notices that and ignores key expiration just long enough to build them)
	'ARCH=sh4     SUITE=unstable CODENAME="" TIMESTAMP="2022-02-01T00:00:00Z" '
	'ARCH=riscv64 SUITE=unstable CODENAME="" TIMESTAMP="2022-02-01T00:00:00Z" '
	''
	'# a few entries for "today" to try and catch issues like https://github.com/debuerreotype/debuerreotype/issues/41 sooner'
	'SUITE=unstable  CODENAME="" TIMESTAMP="today 00:00:00" SHA256=""'
	'SUITE=stable    CODENAME="" TIMESTAMP="today 00:00:00" SHA256=""'
	'SUITE=oldstable CODENAME="" TIMESTAMP="today 00:00:00" SHA256=""'
	''
	'# Dockerfile checksums'
	'DISTRO=dockerfile SUITE=stretch TIMESTAMP="2017-05-08T00:00:00Z" '
	'DISTRO=dockerfile SUITE=jessie  TIMESTAMP="2017-05-08T00:00:00Z" '
	'# README.md checksum'
	'DISTRO=readme     SUITE=stretch TIMESTAMP="2017-01-01T00:00:00Z" '
	''
	'# smoke test Ubuntu 24.04 and 22.04'
	'DISTRO=ubuntu SUITE=noble SHA256=""'
	'DISTRO=ubuntu SUITE=jammy SHA256=""'
)

githubEnv=
for combo in "${combos[@]}"; do
	unset ARCH SUITE CODENAME TIMESTAMP DISTRO
	_defaults
	githubEnv+=$'\n'"$combo"
	case "$combo" in
		'' | '#'* | *' SHA256='*)
			continue
			;;
	esac
	vars="$(
		grep -oE1 'ARCH=[^ ]+' <<<"$combo" || :
		grep -oE1 'SUITE=[^ ]+' <<<"$combo" || :
		grep -oE1 'CODENAME=[^ ]*' <<<"$combo" || :
		grep -oE1 'TIMESTAMP=[^ ]*' <<<"$combo" || :
		grep -oE1 'DISTRO=[^ ]+' <<<"$combo" || :
	)"
	eval "$vars"
	[ -n "$SUITE" ]
	serial="$(TZ=UTC date --date="$TIMESTAMP" '+%Y%m%d')"
	: "${DISTRO:=debian}"
	case "$DISTRO" in
		debian)
			rootfs="validate/$serial/${ARCH:-amd64}/${CODENAME:-$SUITE}/rootfs.tar.xz"
			sha256="$rootfs.sha256"
			;;
		dockerfile | readme)
			tar="validate/$DISTRO/$SUITE.tar"
			rootfs="$tar.xz"
			sha256="$tar.sha256"
			;;
		*) echo >&2 "programming error: no validate script for '$DISTRO' ($combo)"; exit 1 ;;
	esac
	if [ ! -s "$rootfs" ] || [ ! -s "$sha256" ]; then
		( set -x; eval "$combo ./.validate-$DISTRO.sh" )
	fi
	sha256="$(< "$sha256")"
	if ! grep -qF 'TIMESTAMP=' <<<"$combo"; then
		githubEnv+="TIMESTAMP=\"$TIMESTAMP\" "
	fi
	githubEnv+="SHA256=$sha256"
done

gawk '{
	# leave text comments and blank lines alone!
	if (!/^$|^#[[:space:]]+/) {
		$0 = gensub(/([[:space:]]+[A-Z])/, ",\\1", "g")
		$0 = gensub(/=/, ": ", "g")
		$0 = gensub(/^(#)?/, "\\1- { ", 1)
		$0 = gensub(/$/, " }", 1)
	}
	if (!/^$/) {
		$0 = gensub(/^/, "          ", 1)
	}
	print
}' <<<"$githubEnv"$'\n'
