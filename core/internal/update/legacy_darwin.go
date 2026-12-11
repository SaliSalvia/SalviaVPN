package update

import (
	"os"
	"path/filepath"

	"github.com/salvia-vpn/salvia-vpn-client/core/internal/logx"
)

// The macOS tar.gz's bundle holds links under the old names in
// Contents/MacOS (Firefox VPN, firefox-vpn-core), which stay: the bundle is
// sealed by its signature.
func init() { relocate = renameBundle }

// renameBundle moves an old Firefox VPN.app or the interim Salvia VPN.app
// bundle to the canonical SalviaVPN.app name after an update, while the app
// is not running. It leaves unrelated bundles and a taken target untouched.
func renameBundle(appDir string) string {
	base := filepath.Base(appDir)
	if base != oldAppName+".app" && base != "Salvia VPN.app" {
		return appDir
	}
	target := filepath.Join(filepath.Dir(appDir), appName+".app")
	if _, err := os.Lstat(target); err == nil {
		return appDir
	}
	if err := os.Rename(appDir, target); err != nil {
		logx.Warn("update: renaming the app failed app=%s err=%s", appDir, logx.Err(err))
		return appDir
	}
	logx.Info("update: renamed the app from=%s to=%s", appDir, target)
	return target
}

// Migrate: the bundle gets its new name at the next update (renameBundle),
// when the app does not run.
func Migrate(string) error { return nil }
