# Desktop idle efficiency

The 1.0.1 source update makes Mac background work follow actual activity:

- A hidden, disconnected host has no permission/quality or clipboard polling timer. Nearby discovery and configured relay waiting remain available through their event-driven transports.
- Visible interfaces and authenticated sessions refresh permissions. Quality adaptation requires streaming; clipboard polling additionally requires explicit sync opt-in. Sleep stops polling and transports; wake restores configured access.
- Display enumeration and capture resources are loaded for authenticated sessions. Disconnect, pause and capture failure release session work. Encoder generations reject stale frames and errors after replacement.
- Closed settings/panel windows release hosting views. Unchanged scroll-style, height and permission values avoid redundant layout/publication work. Scroll indicators still overlay the content edge.

Run `scripts/test-host-activity.sh` for actual run-loop lifecycle checks and `scripts/test-codec.sh` for hardware H.264 plus repeated encoder teardown. Both run in `scripts/verify.sh`.

`scripts/benchmark-host-idle.sh [git-revision]` compares the real host UI using isolated process defaults and no configured relay, capture, input or login registration. It opens/closes its own native windows, reports process CPU and physical footprint, and removes temporary sources/executable on exit. Compile/run both revisions on the same machine with comparable load. A short benchmark does not establish sustained RAM reduction, battery savings, or end-to-end latency.

The public App Store and downloadable Mac package remain at 1.0 until a separately verified release. See [status](Status.md) for broader acceptance limits.
