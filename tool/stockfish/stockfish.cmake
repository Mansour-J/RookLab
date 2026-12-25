# Puts the official Stockfish program next to the app. Used by the builds for Windows and Linux.
#
# It is downloaded once, and kept in build/. The checksums are those of the release on GitHub. To
# change the version, change it in bundle_macos.sh and THIRD_PARTY_NOTICES.md too.
set(STOCKFISH_VERSION "19")

if(WIN32)
  if(FLUTTER_TARGET_PLATFORM STREQUAL "windows-arm64")
    set(STOCKFISH_NAME "stockfish-windows-arm64-universal")
    set(STOCKFISH_SHA256 "8372ad3f0d7276deb2c70f801f541ec7db463219fc6d9c7592864e542aa4f401")
  else()
    set(STOCKFISH_NAME "stockfish-windows-x86-64-universal")
    set(STOCKFISH_SHA256 "3c8bf1f9ea66a09350a40df4f632288285ac206d99f33ab5842c408fc30b48a7")
  endif()
  set(STOCKFISH_ARCHIVE "${STOCKFISH_NAME}.zip")
  set(STOCKFISH_PROGRAM "${STOCKFISH_NAME}.exe")
  set(STOCKFISH_INSTALLED_NAME "stockfish.exe")
else()
  if(FLUTTER_TARGET_PLATFORM STREQUAL "linux-arm64")
    set(STOCKFISH_NAME "stockfish-linux-arm64-universal")
    set(STOCKFISH_SHA256 "fe26cfd1d9db4c8af3d21e24d9ff34cacb31c1f940085a7583da11796f2bac01")
  else()
    set(STOCKFISH_NAME "stockfish-linux-x86-64-universal")
    set(STOCKFISH_SHA256 "9defc0d4e55d49c65a6d042f3e571a39fcea499ade6dbe741b53b8c65e03611f")
  endif()
  set(STOCKFISH_ARCHIVE "${STOCKFISH_NAME}.tar.gz")
  set(STOCKFISH_PROGRAM "${STOCKFISH_NAME}")
  set(STOCKFISH_INSTALLED_NAME "stockfish")
endif()

set(STOCKFISH_DIR "${CMAKE_SOURCE_DIR}/../build/stockfish-${STOCKFISH_VERSION}")
# Does nothing if the right file is already there, and stops the build if a wrong one arrives.
file(DOWNLOAD
  "https://github.com/official-stockfish/Stockfish/releases/download/sf_${STOCKFISH_VERSION}/${STOCKFISH_ARCHIVE}"
  "${STOCKFISH_DIR}/${STOCKFISH_ARCHIVE}"
  EXPECTED_HASH "SHA256=${STOCKFISH_SHA256}"
  TLS_VERIFY ON
)
if(NOT EXISTS "${STOCKFISH_DIR}/${STOCKFISH_NAME}/stockfish/${STOCKFISH_PROGRAM}")
  file(ARCHIVE_EXTRACT
    INPUT "${STOCKFISH_DIR}/${STOCKFISH_ARCHIVE}"
    DESTINATION "${STOCKFISH_DIR}/${STOCKFISH_NAME}"
  )
endif()

install(PROGRAMS "${STOCKFISH_DIR}/${STOCKFISH_NAME}/stockfish/${STOCKFISH_PROGRAM}"
  DESTINATION "${CMAKE_INSTALL_PREFIX}"
  RENAME "${STOCKFISH_INSTALLED_NAME}"
  COMPONENT Runtime)
