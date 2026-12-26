#!/bin/sh
# Render the Homebrew cask for a release and print it to stdout.
#
#   sh packaging/homebrew/render.sh <version> <SHA256SUMS path>
#
# <SHA256SUMS path> is the SHA256SUMS file attached to the GitHub release.
set -eu

[ "$#" -eq 2 ] || { echo "usage: $0 <version> <SHA256SUMS path>" >&2; exit 2; }

version=$1
sums=$2

case $version in
    '' | *[!0-9.]*)
        echo "error: invalid version '$version'" >&2
        exit 1
        ;;
esac

archive="Croplight-$version.zip"
sha=$(awk -v f="$archive" '$2 == f { print $1 }' "$sums")
case $sha in
    '' | *[!0-9a-f]*)
        echo "error: no valid sha256 for $archive in $sums" >&2
        exit 1
        ;;
esac
[ "${#sha}" -eq 64 ] || { echo "error: malformed sha256 for $archive" >&2; exit 1; }

sed -e "s|@VERSION@|$version|" -e "s|@SHA256@|$sha|" "$(dirname "$0")/croplight.rb.tmpl"
