# shellcheck shell=sh
# Runs inside the scanned image, under its own sh and apk; tests/cve/run.sh
# passes it to sh -c. Reads "PACKAGE FIXED" lines on stdin, FIXED being the
# version that fixes a vulnerability in PACKAGE, and prints one line for each:
#   installable PACKAGE VERSION  apk can upgrade PACKAGE to VERSION, FIXED or later
#   waiting PACKAGE VERSION      apk offers VERSION, older than FIXED, or - for none
# Exits 3 when apk cannot read the image's repositories.
up=$(apk upgrade --simulate --no-cache --no-self-upgrade 2>&1) || {
  printf '%s\n' "$up" >&2
  exit 3
}
while read -r pkg fixed; do
  to=$(printf '%s\n' "$up" | awk -v p="$pkg" '$2 == "Upgrading" && $3 == p { v = $6; sub(/\)$/, "", v); print v; exit }')
  if [ -n "$to" ] && [ "$(apk version -t "$to" "$fixed")" != "<" ]; then
    echo "installable $pkg $to"
  else
    echo "waiting $pkg ${to:--}"
  fi
done
