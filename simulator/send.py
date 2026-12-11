#!/usr/bin/env python3
"""Send a simulated event to the local IBPM collector."""
import json
import os
import socket
from datetime import datetime, timezone

event = {
    "version": 1, "agent": "SIM400", "runId": "simulation-001",
    "sequence": int(datetime.now(timezone.utc).timestamp() * 1000),
    "timestamp": datetime.now(timezone.utc).isoformat(),
    "source": "SIMULATOR", "event": "TAPE_FILE_WRITTEN",
    "job": {"name": "BACKUP", "user": "QSYSOPR", "number": "012345"},
    "phase": "SAVLIB", "library": "DEMO"
}
host = os.getenv("IBPM_HOST", "127.0.0.1")
port = int(os.getenv("IBPM_UDP_PORT", "5514"))
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as client:
    client.sendto(json.dumps(event).encode("utf-8"), (host, port))
print(f"Sent simulated event to {host}:{port}")
