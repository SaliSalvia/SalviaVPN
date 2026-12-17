package service

import (
	"context"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/salvia-vpn/salvia-vpn-client/core/internal/netcheck"
)

// doctorTimeout bounds the whole connection doctor: the internet check stops
// at netcheck.Timeout, DNS at dnsTestTimeout, and the relay at
// relayTestTimeout.
const doctorTimeout = 40 * time.Second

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
// health (relaytest). A failing check is reported in its own section; the
// others still answer.
func (s *dashboardServer) handleDoctor(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), doctorTimeout)
	defer cancel()
	cfg := s.d.config()
	servers := cleanDNSServers(cfg.DNS.Servers)
	var (
		internet doctorInternet
		dns      doctorDNS
		relay    relayTestResult
	)
	dns.Servers = servers
	var wg sync.WaitGroup
	wg.Add(4)
	go func() {
		defer wg.Done()
		switch netcheck.Check(ctx) {
		case netcheck.Online:
			internet.Result = "online"
		case netcheck.Offline:
			internet.Result = "offline"
		default:
			internet.Result = "unknown"
		}
	}()
	go func() {
		defer wg.Done()
		internet.InsideVPN = netcheck.InsideVPN(ctx)
	}()
	go func() {
		defer wg.Done()
		results, err := s.d.testDNS(ctx, servers)
		if err != nil {
			dns.Error = err.Error()
			return
		}
		dns.Results = results
	}()
	go func() {
		defer wg.Done()
		network := cfg.Network
		relay = doctorRelayProbe(network).run(ctx, network.APIRelay, nil)
	}()
	wg.Wait()
	writeJSON(w, http.StatusOK, doctorReport{
		CheckedAt: time.Now().UTC(),
		Internet:  internet,
		DNS:       dns,
		Relay:     &relay,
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
