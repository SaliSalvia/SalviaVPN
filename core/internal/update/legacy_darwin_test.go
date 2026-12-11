package update

import (
	"os"
	"path/filepath"
	"testing"
)

// After an update, both the original and the interim spaced bundle names
// migrate to the canonical name. Unrelated bundles and a taken target stay.
func TestTheOldBundleIsRenamedAfterAnUpdate(t *testing.T) {
	for _, oldName := range []string{"Firefox VPN.app", "Salvia VPN.app"} {
		t.Run(oldName, func(t *testing.T) {
			dir := t.TempDir()
			old := filepath.Join(dir, oldName)
			os.MkdirAll(filepath.Join(old, "Contents"), 0o755)
			target := filepath.Join(dir, "SalviaVPN.app")
			if got := renameBundle(old); got != target {
				t.Fatalf("renamed to %s, want %s", got, target)
			}
			if _, err := os.Stat(filepath.Join(target, "Contents")); err != nil {
				t.Fatal(err)
			}
		})
	}

	dir := t.TempDir()
	other := filepath.Join(dir, "Mine.app")
	os.MkdirAll(other, 0o755)
	if got := renameBundle(other); got != other {
		t.Fatalf("another bundle went to %s", got)
	}

	old := filepath.Join(dir, "Salvia VPN.app")
	os.MkdirAll(old, 0o755)
	os.MkdirAll(filepath.Join(dir, "SalviaVPN.app"), 0o755)
	if got := renameBundle(old); got != old {
		t.Fatalf("the taken name: %s", got)
	}
}
