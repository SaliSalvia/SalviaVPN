# Connection scorecard

The baseline for every later change. Measure Salvia and Arman one after the
other, on the same phone and the same network. Do not change code while a
round is running.

## Devices and networks

At least three phones and three networks.

| Phone | Android | Network | Date | Tester |
| --- | --- | --- | --- | --- |
|  |  |  |  |  |

## Round for one device and network

1. Install SalviaVPN 1.0.29 and Arman 1.0.24 side by side.
2. Clear app data or start from a fresh install for a clean state.
3. For each app, make 20 connect attempts:
   - record how many connected within 60 seconds;
   - record the time from tapping the connect button to the connected state
     for each success, and take the median.
4. Switch Wi-Fi to mobile data while connected, then back. Record whether
   the tunnel recovers, and how long it takes.
5. Keep one connection open for 60 minutes. Record battery use (percentage
   points) and memory (MB).
6. If Salvia fails and Arman connects, follow `docs/DIAGNOSTICS-ANDROID.md`
   and record the stage line from step 5.

| Measure | Salvia | Arman |
| --- | --- | --- |
| Successful connections out of 20 |  |  |
| Median connect time (seconds) |  |  |
| Recovery after Wi-Fi to data (seconds) |  |  |
| Recovery after data to Wi-Fi (seconds) |  |  |
| Battery use in 60 minutes (percentage points) |  |  |
| Memory after 60 minutes (MB) |  |  |
| Stage line on failure |  |  |

## Acceptance gates for later changes

| Gate | Condition |
| --- | --- |
| Connection success rate | Not lower than this baseline |
| Median connect time | At most 10% worse than this baseline |
| New crashes or ANRs | Zero |
| CI | All green, including `scripts/check-android-apk.sh` |
| Update over the previous version | Works, keeps the app and its data |
