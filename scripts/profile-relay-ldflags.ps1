# Returns the Go linker flag for the shared-relay HMAC key.
# The key is optional and is never written to logs.
function Get-SalviaProfileRelayLdFlags {
    $key = $env:SALVIA_PROFILE_KEY
    if ([string]::IsNullOrWhiteSpace($key)) {
        return ''
    }
    if ($key -notmatch '^[0-9a-fA-F]{64}$') {
        throw 'SALVIA_PROFILE_KEY must be exactly 64 hexadecimal characters'
    }
    return " -X github.com/salvia-vpn/salvia-vpn-client/core/internal/evasion.relayKey=$key"
}
