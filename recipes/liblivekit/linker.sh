#!/bin/sh
# Linker for Rust that does not export the functions of the cxx crate, see docs/livekit.md.
# rustc writes the list of the exported functions in a version script.
for arg in "$@"; do
  case "${arg}" in
    -Wl,--version-script=*) sed -i '/cxxbridge/d' "${arg#*=}" ;;
  esac
done
exec "${CLANG}" "$@"
