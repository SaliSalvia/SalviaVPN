# Returns the Go linker flag for the shared-relay HMAC key.
# The key is optional and is never written to logs.
function Get-SalviaProfileRelayLdFlags([string]$ExistingLdFlags = '') {
    $key = $env:SALVIA_PROFILE_KEY
    if ([string]::IsNullOrWhiteSpace($key)) {
        return ''
    }
    if ($key -notmatch '^[0-9a-fA-F]{64}$') {
        throw 'SALVIA_PROFILE_KEY must be exactly 64 hexadecimal characters'
    }
    $marker = 'github.com/salvia-vpn/salvia-vpn-client/core/internal/evasion.relayKey='
    if ($ExistingLdFlags.Contains($marker)) {
        $match = [regex]::Match($ExistingLdFlags, [regex]::Escape($marker) + '([0-9a-fA-F]{64})(?=\s|$)')
        if (-not $match.Success -or $match.Groups[1].Value -ne $key) {
            throw 'The private profile relay key does not match SALVIA_PROFILE_KEY'
        }
        return ''
    }
    return " -X $marker$key"
}
