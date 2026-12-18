package service

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/netip"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/salvia-vpn/salvia-vpn-client/core/internal/config"
	"github.com/salvia-vpn/salvia-vpn-client/core/internal/netcheck"
	"github.com/salvia-vpn/salvia-vpn-client/core/internal/resolver"
)

func TestDoctorEndpointCombinesChecks(t *testing.T) {
	addr := startTestDNS(t, [4]byte{23, 235, 42, 9})
	oldSystemDNS := systemDNS
	systemDNS = func(_ context.Context, host string) (resolver.Result, error) {
		if host == "vpn.mozilla.org" {
			return resolver.Result{}, errors.New("blocked")
		}
		return resolver.Result{Addrs: []netip.Addr{netip.MustParseAddr("10.10.34.35")}, Source: "system"}, nil
	}
	t.Cleanup(func() { systemDNS = oldSystemDNS })
	oldCheck, oldInside := netcheck.Check, netcheck.InsideVPN
	netcheck.Check = func(context.Context) netcheck.Result { return netcheck.Online }
	netcheck.InsideVPN = func(context.Context) bool { return true }
	t.Cleanup(func() { netcheck.Check, netcheck.InsideVPN = oldCheck, oldInside })

	probe, address := relayHealthFixture(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Query().Get("health") != "1" || r.URL.Query().Get("secret") != "fixture-secret" {
			t.Error("unexpected relay health request")
		}
		io.WriteString(w, `{"relay":"salvia-vpn","version":1,"ready":true}`)
	})
	oldProbe := doctorRelayProbe
	doctorRelayProbe = func(config.Network) *relayHealthTest { return probe }
	t.Cleanup(func() { doctorRelayProbe = oldProbe })

	d := newTestDaemon(t)
	cfg := d.config()
	cfg.DNS.Servers = []string{"udp://" + addr}
	cfg.Network.APIRelay = address
	if _, err := d.updateSettings(cfg, nil); err != nil {
		t.Fatal(err)
	}
	before := d.config()

	client := newDashboardClient(t, d)
	rec := client.do(http.MethodGet, "/api/doctor", nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("got %d %s", rec.Code, rec.Body.String())
	}
	var report doctorReport
	if err := json.Unmarshal(rec.Body.Bytes(), &report); err != nil {
		t.Fatal(err)
	}
	if report.CheckedAt.IsZero() {
		t.Error("missing checked_at")
	}
	if report.Internet.Result != "online" || !report.Internet.InsideVPN {
		t.Errorf("internet section %+v", report.Internet)
	}
	if len(report.DNS.Servers) != 1 || report.DNS.Servers[0] != "udp://"+addr || report.DNS.Error != "" {
		t.Errorf("dns servers %+v", report.DNS)
	}
	if len(report.DNS.Results) != 4 {
		t.Fatalf("expected 4 names, got %+v", report.DNS.Results)
	}
	for _, r := range report.DNS.Results {
		if len(r.Addrs) != 1 || r.Addrs[0] != "23.235.42.9" || r.Error != "" {
			t.Errorf("%s: configured answer %+v", r.Host, r)
		}
	}
	if report.Relay == nil || !report.Relay.OK || len(report.Relay.Steps) < 5 {
		t.Fatalf("relay section %+v", report.Relay)
	}
	if strings.Contains(rec.Body.String(), "fixture-secret") {
		t.Fatal("the doctor report leaked the relay secret")
	}
	if !reflect.DeepEqual(before, d.config()) {
		t.Fatal("the doctor endpoint changed the settings")
	}
	if rec := client.do(http.MethodPost, "/api/doctor", map[string]any{}); rec.Code != http.StatusMethodNotAllowed {
		t.Fatalf("POST /api/doctor must be refused, got %d", rec.Code)
	}
}

func TestDoctorEndpointReportsFailedChecks(t *testing.T) {
	oldCheck, oldInside := netcheck.Check, netcheck.InsideVPN
	netcheck.Check = func(context.Context) netcheck.Result { return netcheck.Offline }
	netcheck.InsideVPN = func(context.Context) bool { return false }
	t.Cleanup(func() { netcheck.Check, netcheck.InsideVPN = oldCheck, oldInside })

	oldProbe := doctorRelayProbe
	doctorRelayProbe = newRelayHealthTest
	t.Cleanup(func() { doctorRelayProbe = oldProbe })

	d := newTestDaemon(t)
	// Settings that would not be saved: an invalid DNS server and a relay
	// address without HTTPS. The doctor must report both and still answer.
	d.mu.Lock()
	d.cfg.DNS.Servers = []string{"quic://1.1.1.1"}
	d.cfg.Network.APIRelay = "ftp://invalid.example/?secret=fixture-secret"
	d.mu.Unlock()

	rec := newDashboardClient(t, d).do(http.MethodGet, "/api/doctor", nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("got %d %s", rec.Code, rec.Body.String())
	}
	var report doctorReport
	if err := json.Unmarshal(rec.Body.Bytes(), &report); err != nil {
		t.Fatal(err)
	}
	if report.Internet.Result != "offline" || report.Internet.InsideVPN {
		t.Errorf("internet section %+v", report.Internet)
	}
	if report.DNS.Error == "" || len(report.DNS.Results) != 0 {
		t.Errorf("dns failure was not reported: %+v", report.DNS)
	}
	if report.Relay == nil || report.Relay.OK || len(report.Relay.Steps) == 0 || report.Relay.Steps[0].Code != "invalid_address" {
		t.Errorf("relay failure was not reported: %+v", report.Relay)
	}
	if strings.Contains(rec.Body.String(), "fixture-secret") {
		t.Fatal("the doctor report leaked the relay secret")
	}
}

// With no configured personal relay, no relay check runs and the report has
// no relay section; the app shows that as not configured.
func TestDoctorEndpointAnswersWithoutAConfiguredRelay(t *testing.T) {
	addr := startTestDNS(t, [4]byte{23, 235, 42, 9})
	oldSystemDNS := systemDNS
	systemDNS = func(context.Context, string) (resolver.Result, error) {
		return resolver.Result{Addrs: []netip.Addr{netip.MustParseAddr("23.235.42.9")}, Source: "system"}, nil
	}
	t.Cleanup(func() { systemDNS = oldSystemDNS })
	oldProbe := doctorRelayProbe
	probes := 0
	doctorRelayProbe = func(network config.Network) *relayHealthTest {
		probes++
		return oldProbe(network)
	}
	t.Cleanup(func() { doctorRelayProbe = oldProbe })
	d := newTestDaemon(t)
	d.mu.Lock()
	d.cfg.DNS.Servers = []string{"udp://" + addr}
	d.mu.Unlock()
	rec := newDashboardClient(t, d).do(http.MethodGet, "/api/doctor", nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("got %d %s", rec.Code, rec.Body.String())
	}
	var raw map[string]json.RawMessage
	if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{"checked_at", "internet", "dns"} {
		if _, ok := raw[key]; !ok {
			t.Errorf("missing %q in %s", key, rec.Body.String())
		}
	}
	if _, ok := raw["relay"]; ok {
		t.Errorf("relay section present without a configured relay: %s", rec.Body.String())
	}
	if probes != 0 {
		t.Errorf("the relay probe ran %d times without a configured relay", probes)
	}
}

// One check that ignores the timeout must not hold the whole report.
func TestDoctorEndpointBoundsAStuckCheck(t *testing.T) {
	oldTimeout := doctorTimeout
	doctorTimeout = 60 * time.Millisecond
	t.Cleanup(func() { doctorTimeout = oldTimeout })
	oldCheck, oldInside := netcheck.Check, netcheck.InsideVPN
	netcheck.Check = func(ctx context.Context) netcheck.Result {
		<-ctx.Done()
		return netcheck.Result(0)
	}
	netcheck.InsideVPN = func(context.Context) bool { return false }
	t.Cleanup(func() { netcheck.Check, netcheck.InsideVPN = oldCheck, oldInside })

	addr := startTestDNS(t, [4]byte{23, 235, 42, 9})
	oldSystemDNS := systemDNS
	systemDNS = func(context.Context, string) (resolver.Result, error) {
		return resolver.Result{Addrs: []netip.Addr{netip.MustParseAddr("23.235.42.9")}, Source: "system"}, nil
	}
	t.Cleanup(func() { systemDNS = oldSystemDNS })
	oldProbe := doctorRelayProbe
	probes := 0
	doctorRelayProbe = func(network config.Network) *relayHealthTest {
		probes++
		return oldProbe(network)
	}
	t.Cleanup(func() { doctorRelayProbe = oldProbe })

	d := newTestDaemon(t)
	d.mu.Lock()
	d.cfg.DNS.Servers = []string{"udp://" + addr}
	d.mu.Unlock()
	started := time.Now()
	rec := newDashboardClient(t, d).do(http.MethodGet, "/api/doctor", nil)
	if elapsed := time.Since(started); elapsed > 2*time.Second {
		t.Fatalf("the doctor waited %s for a stuck check", elapsed)
	}
	if rec.Code != http.StatusOK {
		t.Fatalf("got %d %s", rec.Code, rec.Body.String())
	}
	var report doctorReport
	if err := json.Unmarshal(rec.Body.Bytes(), &report); err != nil {
		t.Fatal(err)
	}
	if report.Internet.Result != "unknown" {
		t.Errorf("stuck check result %+v", report.Internet)
	}
	if probes != 0 || report.Relay != nil {
		t.Errorf("relay check ran without a configured relay: %d calls, %+v", probes, report.Relay)
	}
}
