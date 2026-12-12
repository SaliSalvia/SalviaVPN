#!/usr/bin/env bash
# Emits the Go linker flag for the shared-relay HMAC key.
# The key is optional (a plain/base build may have none) and is never logged.
salvia_profile_relay_ldflags() {
  local key="${SALVIA_PROFILE_KEY:-}"
  if [[ -z "$key" ]]; then
    printf ''
    return 0
  fi
  if [[ ! "$key" =~ ^[[:xdigit:]]{64}$ ]]; then
    printf '%s\n' 'SALVIA_PROFILE_KEY must be exactly 64 hexadecimal characters' >&2
    return 1
  fi
  printf ' -X github.com/salvia-vpn/salvia-vpn-client/core/internal/evasion.relayKey=%s' "$key"
}
