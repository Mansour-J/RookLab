#!/usr/bin/env bash
# Puts the films into the website, site/film. Netlify runs this before it publishes the site. To look at the site on your
# own computer, run it once.
#
# The films are a release of their own on GitHub. New ones need a new release, and their checksums in films.sha256.
set -euo pipefail

cd "$(dirname "$0")/../.."
release=https://github.com/Mansour-J/RookLab/releases/download/films-2027-01
sums=$PWD/tool/film/films.sha256

cd site/film
while read -r _ name; do
  curl --fail --silent --show-error --location --retry 3 --output "$name" "$release/$name" &
done < "$sums"
wait
# If one of them is missing or damaged, this fails, and the site stays as it was.
sha256sum --check "$sums"
