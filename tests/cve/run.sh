#!/bin/bash
# CVE scan: Trivy, pinned below, scans the image given as its argument, from
# the local Docker daemon, for known vulnerabilities in its packages and for
# secrets, and lists every finding. The scan fails on any secret, and on a
# vulnerability whose fix the image's own apk can install: the image upgrades
# every package when it is built, so that fix is one it should have and does
# not. A fix apk cannot install yet, because Alpine has not built it for the
# image's architecture or it comes with the next build of the package that
# ships it, is listed and does not fail the scan. qBittorrent and libtorrent
# are built from source and carry no package metadata, so no scanner sees
# them; the image builds their latest releases.
#   `tests/cve/run.sh IMAGE`
# Exits 0 when the scan passes, 1 when it fails, and 2 when Trivy or the
# image's apk could not run. Publish's daily check runs it on the published
# image and rebuilds on 1.
# TRIVY_CACHE_DIR keeps Trivy's vulnerability database between runs.
set -uo pipefail
image="${1:?usage: tests/cve/run.sh IMAGE}"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
trivy_image="aquasec/trivy:0.76.2@sha256:8f6bb947dbc528902e11f2f5be52f7b519f6a39d5d148f41166f2040499768fb"
cache="${TRIVY_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/trivy}"
mkdir -p "$cache"

trivy() {
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$cache:/root/.cache/trivy" "$trivy_image" "$@"
}

# One line for each finding that decides the scan, either
# `vuln|type|package|installed|fixed|id|severity`, with type alpine for apk's
# packages, or `secret|file|rule`.
# shellcheck disable=SC2016  # Go template variables, for Trivy
decisive='{{ range . }}{{ $type := .Type }}{{ $target := .Target }}{{ range .Vulnerabilities }}vuln|{{ $type }}|{{ .PkgName }}|{{ .InstalledVersion }}|{{ .FixedVersion }}|{{ .VulnerabilityID }}|{{ .Severity }}{{ "\n" }}{{ end }}{{ range .Secrets }}secret|{{ $target }}|{{ .RuleID }}{{ "\n" }}{{ end }}{{ end }}'

# Prints `kind|package|installed|fixed|offer|id|severity` lines as a table.
rows() {
  awk -F'|' '{ printf "  %-16s %-16s fixed in %-16s apk offers %-16s %-18s %s\n", $2, $3, $4, $5, $6, $7 }'
}

echo "== every known vulnerability and secret, fixed or not"
trivy image --quiet --scanners vuln,secret --format table "$image" || { echo "cve: the scan did not run" >&2; exit 2; }
findings=$(trivy image --quiet --scanners vuln,secret --ignore-unfixed --format template --template "$decisive" "$image") \
  || { echo "cve: the scan did not run" >&2; exit 2; }

# The image's apk says, for each of its packages with a fix, whether it can
# install that fix now.
pairs=$(awk -F'|' '$1 == "vuln" && $2 == "alpine" { split($5, f, /, */); print $3, f[1] }' <<<"$findings" | sort -u)
verdicts=""
if [ -n "$pairs" ]; then
  platform=$(docker image inspect --format '{{ .Os }}/{{ .Architecture }}' "$image") \
    || { echo "cve: the local Docker daemon has no image $image" >&2; exit 2; }
  verdicts=$(docker run --rm -i --platform "$platform" --entrypoint sh "$image" -c "$(cat "$here/installable.sh")" <<<"$pairs") \
    || { echo "cve: apk in the image could not read its repositories" >&2; exit 2; }
fi
classified=$(awk -F'|' '
  NR == FNR { split($0, w, " "); kind[w[2]] = w[1]; offer[w[2]] = w[3]; next }
  $1 == "vuln" {
    k = ($2 == "alpine" && kind[$3] == "installable") ? "installable" : "waiting"
    o = ($2 == "alpine" && offer[$3] != "") ? offer[$3] : "-"
    print k "|" $3 "|" $4 "|" $5 "|" o "|" $6 "|" $7
  }' <(printf '%s\n' "$verdicts") <(printf '%s\n' "$findings"))

status=0
echo "== secrets: any fails the scan"
secrets=$(awk -F'|' '$1 == "secret" { print "  " $2 ": " $3 }' <<<"$findings")
if [ -n "$secrets" ]; then printf '%s\n' "$secrets"; status=1; else echo "  none"; fi
echo "== fixes apk can install in the image: any fails the scan"
installable=$(grep '^installable|' <<<"$classified" | rows)
if [ -n "$installable" ]; then printf '%s\n' "$installable"; status=1; else echo "  none"; fi
echo "== fixes apk cannot install yet: listed, the scan passes"
waiting=$(grep '^waiting|' <<<"$classified" | rows)
printf '%s\n' "${waiting:-  none}"
exit "$status"
