package service

import (
	"context"
	"net/http"
	"strings"
	"time"

	"github.com/salvia-vpn/salvia-vpn-client/core/internal/netcheck"
)

// doctorTimeout bounds the whole connection doctor: the internet check stops
// at netcheck.Timeout, DNS at dnsTestTimeout, and the relay at
// relayTestTimeout. A variable so tests can shorten it.
var doctorTimeout = 40 * time.Second

// doctorReport is what GET /api/doctor finds. The endpoint is read-only: it
// changes no setting, saves nothing, and does not touch the running
// connection.
type doctorReport struct {
	CheckedAt time.Time        `json:"checked_at"`
	Internet  doctorInternet   `json:"internet"`
	DNS       doctorDNS        `json:"dns"`
	Relay     *relayTestResult `json:"relay,omitempty"`
}

// doctorInternet is the internet reachability check, outside the tunnel.
type doctorInternet struct {
	// Result is "online", "offline", or "unknown" (netcheck).
	Result string `json:"result"`
	// InsideVPN is set when the traffic outside the tunnel leaves through
	// Fastly, where Mozilla's proxies are cut (netcheck.InsideVPN).
	InsideVPN bool `json:"inside_vpn"`
}

// doctorDNS is the DNS check with the configured servers, compared with the
// system resolver (dnsTestHost).
type doctorDNS struct {
	Servers []string      `json:"servers"`
	Results []dnsTestHost `json:"results,omitempty"`
	Error   string        `json:"error,omitempty"`
}

// doctorRelayProbe builds the relay health test; tests replace it so a local
// fixture server can stand in for the relay.
var doctorRelayProbe = newRelayHealthTest

// handleDoctor runs the read-only checks together and reports what each
// found: internet reachable outside the tunnel (netcheck), the configured
// DNS servers against the system resolver (dnstest), and the relay's local
// health (relaytest) when a personal relay is configured. A failing check is
// reported in its own section; the others still answer. The wait stops at
// the timeout, so one stuck check cannot hold the whole report.
func (s *dashboardServer) handleDoctor(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), doctorTimeout)
	defer cancel()
	cfg := s.d.config()
	servers := cleanDNSServers(cfg.DNS.Servers)
	rawRelay := strings.TrimSpace(cfg.Network.APIRelay)
	internet := doctorInternet{Result: "unknown"}
	dns := doctorDNS{Servers: servers}
	var relay *relayTestResult

	online := make(chan string, 1)
	inside := make(chan bool, 1)
	dnsDone := make(chan doctorDNS, 1)
	relayDone := make(chan relayTestResult, 1)

	go func() {
		switch netcheck.Check(ctx) {
		case netcheck.Online:
			online <- "online"
		case netcheck.Offline:
			online <- "offline"
		default:
			online <- "unknown"
		}
	}()
	go func() {
		inside <- netcheck.InsideVPN(ctx)
	}()
	go func() {
		out := doctorDNS{Servers: servers}
		results, err := s.d.testDNS(ctx, servers)
		if err != nil {
			out.Error = err.Error()
		} else {
			out.Results = results
		}
		dnsDone <- out
	}()
	pending := 3
	if rawRelay != "" {
		pending = 4
		network := cfg.Network
		go func() {
			relayDone <- doctorRelayProbe(network).run(ctx, rawRelay, nil)
		}()
	}
	for pending > 0 {
		select {
		case v := <-online:
			internet.Result = v
			pending--
		case v := <-inside:
			internet.InsideVPN = v
			pending--
		case v := <-dnsDone:
			dns = v
			pending--
		case v := <-relayDone:
			relay = &v
			pending--
		case <-ctx.Done():
			pending = 0
		}
	}
	writeJSON(w, http.StatusOK, doctorReport{
		CheckedAt: time.Now().UTC(),
		Internet:  internet,
		DNS:       dns,
		Relay:     relay,
	})
}

// cleanDNSServers drops blank entries from a configured DNS server list.
func cleanDNSServers(servers []string) []string {
	cleaned := make([]string, 0, len(servers))
	for _, spec := range servers {
		if spec = strings.TrimSpace(spec); spec != "" {
			cleaned = append(cleaned, spec)
		}
	}
	return cleaned
}
