# Direct-connect app lists

The app can keep chosen phone apps outside the VPN ("split tunneling" by
app). For Iran and Russia it also offers a list of local apps that work
better directly; that list is downloaded, not shipped, because the lists are
GPL-3.0 data (`core/internal/routing/apps.go`).

Expected files, one per region code:

```
direct-apps/dist/ir.json
direct-apps/dist/ru.json
```

Schema:

```json
{"country": "ir", "apps": ["cab.snapp.passenger", "com.example.app"]}
```

- `apps` holds package names only; an entry that is not a package name is
  dropped by the client.
- The file is read over HTTPS from this repository's `main` branch, then
  from the jsDelivr mirror. Keep this folder free of anything else.
- The build checks the update manifest, not these lists. A missing or empty
  file means "no list for this region": the feature stays off, and nothing
  breaks.

No list is published here yet. A maintainer adds one by committing the file
above; installed apps pick it up on their next routing refresh.
