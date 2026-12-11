package update

import (
	"os"
	"path/filepath"
	"testing"
)

// After an update, legacy and interim bundle names become canonical; an
// unrelated bundle or one whose target is taken stays.
func TestOldBundlesAreRenamedAfterAnUpdate(t *testing.T) {
	dir := t.TempDir()
	for _, name := range []string{"Firefox VPN.app", "Salvia VPN.app"} {
		old := filepath.Join(dir, name)
		os.MkdirAll(filepath.Join(old, "Contents"), 0o755)
		got := renameBundle(old)
		target := filepath.Join(dir, "SalviaVPN.app")
		if got != target {
			t.Fatalf("%s renamed to %s", name, got)
		}
		if _, err := os.Stat(filepath.Join(target, "Contents")); err != nil {
			t.Fatal(err)
		}
		os.RemoveAll(target)
	}
	other := filepath.Join(dir, "Mine.app")
	os.MkdirAll(other, 0o755)
	if got := renameBundle(other); got != other {
		t.Fatalf("another bundle went to %s", got)
	}
	for _, name := range []string{"Firefox VPN.app", "Salvia VPN.app"} {
		old := filepath.Join(dir, name)
		os.MkdirAll(old, 0o755)
		os.MkdirAll(filepath.Join(dir, "SalviaVPN.app"), 0o755)
		if got := renameBundle(old); got != old {
			t.Fatalf("the taken name for %s: %s", name, got)
		}
		os.RemoveAll(old)
		os.RemoveAll(filepath.Join(dir, "SalviaVPN.app"))
	}
}
