#!/usr/bin/env python3
"""Open a URL in a specific Ardia profile, reusing an existing tab when present.

Usage: ardia_open.py <url> [profile-id]

Talks to Ardia's control socket (Settings > Plugins > Command Line / cliControl).
- If a tab with the URL already exists in the profile: activate it and focus its window.
- Otherwise: open it as a new tab in that profile and focus the window.
- If Ardia isn't reachable: fall back to `open -a Ardia <url>`.
"""
import json
import socket
import subprocess
import sys

SOCK = "/Users/sagar/Library/Application Support/com.ardia.browser/ArdiaControl.sock"


def main():
    url = sys.argv[1]
    profile = sys.argv[2] if len(sys.argv) > 2 else "default"

    # Bring Ardia to the front (no-op URL-less activate; also launches it if closed)
    subprocess.run(["open", "-a", "Ardia"])

    try:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.settimeout(10)
        s.connect(SOCK)
    except OSError:
        subprocess.run(["open", "-a", "Ardia", url])
        return

    f = s.makefile("rw")
    next_id = 0

    def call(method, params=None):
        nonlocal next_id
        next_id += 1
        f.write(json.dumps({"id": next_id, "method": method, "params": params or {}}) + "\n")
        f.flush()
        reply = json.loads(f.readline())
        if "error" in reply:
            raise RuntimeError(f"{method}: {reply['error']}")
        return reply["result"]

    base = url.split("#")[0].rstrip("/")

    target_tab = None
    target_window = None
    for w in call("windows"):
        if w.get("kind") != "normal":
            continue
        for t in w.get("tabs", []):
            tab_url = (t.get("url") or "").split("#")[0].rstrip("/")
            if tab_url == base and (t.get("profile") == profile or w.get("profile") == profile):
                target_tab, target_window = t["id"], w["id"]
                break
        if target_tab:
            break

    if target_tab:
        call("apply", {"ops": [{"op": "tab.activate", "tab": target_tab}]})
        call("windows.focus", {"window": target_window})
    else:
        r = call("apply", {"ops": [{"op": "open", "urls": [url], "profile": profile, "activate": True}]})
        wins = r.get("windows") or []
        if wins:
            call("windows.focus", {"window": wins[0]["id"]})

    s.close()


if __name__ == "__main__":
    try:
        main()
    except Exception:
        # Any socket/protocol failure: fall back to a plain open
        subprocess.run(["open", "-a", "Ardia", sys.argv[1]])
