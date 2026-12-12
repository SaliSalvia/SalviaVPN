package warp

import (
	"strings"
	"testing"

	"github.com/salvia-vpn/salvia-vpn-client/core/internal/evasion"
	"time"
)

// The engine's own timestamp, module and colours go; what it says stays.
func TestEngineMessage(t *testing.T) {
	line := stripANSI("\x1b[2m[2026-11-30T17:05:05.344Z \x1b[32mINFO \x1b[0m aether::socks] [+] socks5 server listening on 127.0.0.1:10830")
	if got := engineMessage(line); got != "[+] socks5 server listening on 127.0.0.1:10830" {
		t.Fatalf("got %q", got)
	}
	if got := engineMessage("plain text"); got != "plain text" {
		t.Fatalf("got %q", got)
	}
}

// The gateway and WARP's own exit are read from the log, without WARP's
// address; only the last lines are kept.
func TestNoteLine(t *testing.T) {
	var e Engine
	at := time.Date(2026, 11, 30, 21, 5, 20, 0, time.UTC)
	e.noteLine(at, "[+] using cloudflare edge 162.159.199.188:443")
	e.noteLine(at, "[+] masque exit: 104.28.214.161, IR via FRA, 384ms to cloudflare, warp on")
	info := e.Info()
	if info.Gateway != "162.159.199.188:443" {
		t.Fatalf("gateway %q", info.Gateway)
	}
	if info.Exit != "IR via FRA, 384ms to cloudflare, warp on" || strings.Contains(info.Exit, "104.28") {
		t.Fatalf("exit %q", info.Exit)
	}
	if info.Colo != "FRA" || info.Latency != "384ms" {
		t.Fatalf("colo %q latency %q", info.Colo, info.Latency)
	}
	for i := 0; i < keptLines+10; i++ {
		e.noteLine(at, "line")
	}
	if got := len(e.Info().Lines); got != keptLines {
		t.Fatalf("%d lines kept", got)
	}
}

// The default port when it is free.
func TestPickPort(t *testing.T) {
	addr, err := pickPort()
	if err != nil || !strings.HasPrefix(addr, "127.0.0.1:") {
		t.Fatalf("%q %v", addr, err)
	}
}

// A scan that found no gateway ends the run, so the next way is tried; a
// tunnel says the run was ready.
func TestFollowSignals(t *testing.T) {
	var e Engine
	ready, none := 0, 0
	lines := "[2026-12-01T09:00:00Z INFO  aether::socks] [+] socks5 server listening on 127.0.0.1:10830\n" +
		"[2026-12-01T09:01:00Z WARN  aether::modes::masque] [-] no usable MASQUE gateway found: scan found nothing; rescanning shortly\n"
	e.follow(strings.NewReader(lines), func() { ready++ }, func() { none++ }, func() { t.Fatal("cut short") })
	if ready != 1 || none != 1 {
		t.Fatalf("ready=%d noGateway=%d", ready, none)
	}
}

// A recorded log from the pinned engine, through the parser: naming a
// gateway is not readiness; the tunnel's own listening line is. The exit
// line and a lost tunnel must not mark the engine ready again. This is the
// contract with Aether (salvia-v2.4.0-1): if its lines change, this fails
// before a phone does.
func TestFollowRecordedEngineLog(t *testing.T) {
	recorded := []string{
		"[2026-12-08T10:00:01Z INFO  aether::masque] [+] selected MASQUE gateway 162.159.199.188:443",
		"[2026-12-08T10:00:02Z INFO  aether::socks] [+] socks5 server listening on 127.0.0.1:10830",
		"[2026-12-08T10:00:03Z INFO  aether::masque] [+] masque exit: 104.28.214.161, IR via FRA, 384ms to cloudflare, warp on",
		"[2026-12-08T10:01:03Z WARN  aether::masque] [-] MASQUE tunnel ended: tunnel exited: masque: h2 keepalive: broken pipe; reconnecting",
	}
	var e Engine
	ready, none := 0, 0
	e.follow(strings.NewReader(strings.Join(recorded, "\n")+"\n"), func() { ready++ }, func() { none++ }, func() {})
	if ready != 1 || none != 0 {
		t.Fatalf("ready=%d noGateway=%d, want 1 and 0", ready, none)
	}
	if info := e.Info(); info.Colo != "FRA" {
		t.Fatalf("the exit line was not read: %+v", info)
	}

	// The same log without the listening line: the scan named a gateway but
	// no tunnel came up, so nothing may report ready.
	var scanOnly Engine
	ready = 0
	scanOnly.follow(strings.NewReader(recorded[0]+"\n"), func() { ready++ }, func() {}, func() {})
	if ready != 0 {
		t.Fatalf("a gateway line alone marked the engine ready %d times", ready)
	}
}

// Tunnels that come up and are cut at once, three in a row (a filter that
// kills the connection some 20 s in, or before it is validated), end the
// way; a tunnel that held for a while starts the count again.
func TestFollowTunnelsCutShort(t *testing.T) {
	up := "[2026-12-07T20:56:25Z INFO  aether::socks] [+] socks5 server listening on 127.0.0.1:10830\n"
	ended := "[2026-12-07T20:56:45Z WARN  aether::modes::masque] [-] MASQUE tunnel ended: tunnel exited: masque: h2 keepalive: broken pipe; reconnecting\n"
	beforeValidation := "[2026-12-07T20:57:23Z WARN  aether::modes::masque] [-] MASQUE tunnel ended: [masque] tunnel failed before validation: masque: h2 body: stream closed because of a broken pipe; reconnecting\n"

	var e Engine
	cut := 0
	e.follow(strings.NewReader(up+ended+up+ended+beforeValidation), func() {}, func() {}, func() { cut++ })
	if cut != 1 {
		t.Fatalf("three tunnels cut short: cutShort called %d times", cut)
	}

	cut = 0
	e.follow(strings.NewReader(up+ended+up+ended), func() {}, func() {}, func() { cut++ })
	if cut != 0 {
		t.Fatal("two tunnels cut short ended the way")
	}
}

// A way is found by its name; an unknown or empty name is the first way.
func TestWayIndex(t *testing.T) {
	ways := []evasion.Tunnel{{Name: "plain"}, {Name: "other"}}
	if wayIndex(ways, "") != 0 || wayIndex(ways, "gone") != 0 || wayIndex(ways, "other") != 1 {
		t.Fatal("wayIndex")
	}
	// Every profile has a way, the engine's own at least.
	if got := evasion.Tunnels(); len(got) == 0 || got[0].Name == "" {
		t.Fatalf("the profile's ways: %+v", got)
	}
}

// The upstream URL and its password never reach an error.
func TestLastLineHides(t *testing.T) {
	out := "[2026-12-01T09:00:00Z ERROR aether] [-] register through socks5://u:secret@127.0.0.1:10810 failed: secret refused\n"
	got := lastLine(out, "socks5://u:secret@127.0.0.1:10810", "secret")
	if strings.Contains(got, "secret") || !strings.HasPrefix(got, "[-] register through <hidden> failed") {
		t.Fatalf("%q", got)
	}
}

// A data center's code names its city and country; the engine's exit line
// gives the city too.
func TestColo(t *testing.T) {
	if c, ok := ColoOf(" fra "); !ok || c.City != "Frankfurt" || c.Country != "DE" {
		t.Fatalf("FRA: %+v %t", c, ok)
	}
	if _, ok := ColoOf("XYZ"); ok {
		t.Fatal("an unknown code")
	}
	var e Engine
	e.noteLine(time.Now(), "[+] masque exit: 104.28.214.161, IR via AMS, 368ms to cloudflare, warp on")
	if info := e.Info(); info.Colo != "AMS" || info.ColoCity != "Amsterdam" {
		t.Fatalf("%+v", info)
	}
}
