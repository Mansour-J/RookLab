#!/bin/sh
# Puts the official Stockfish program into the Mac app. Called by the Xcode build.
#
# The version and the checksum are also in lib/downloads/download.dart, or on the release on GitHub.
set -eu

version=19
name=stockfish-macos-universal
sha256=a1f0e3bcc5a6927a11fe6fc8e54a779754645f3c2bae2cf13420fd1957adaa77

directory="$PROJECT_DIR/../build/stockfish-$version"
archive="$directory/$name.tar.gz"
is_right() { echo "$sha256  $archive" | shasum --algorithm 256 --check --status 2>/dev/null; }

mkdir -p "$directory/$name"
is_right || curl --fail --silent --show-error --location --retry 3 --output "$archive" \
  "https://github.com/official-stockfish/Stockfish/releases/download/sf_$version/$name.tar.gz"
is_right || { echo "error: $archive is not the file that was expected" >&2; exit 1; }
tar -xzf "$archive" -C "$directory/$name"

program="$TARGET_BUILD_DIR/$EXECUTABLE_FOLDER_PATH/stockfish"
cp "$directory/$name/stockfish/$name" "$program"
chmod +x "$program"
# A program inside a sandboxed app needs a signature that puts it into the same sandbox.
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" --options runtime \
  --entitlements "$PROJECT_DIR/Runner/Stockfish.entitlements" "$program"
