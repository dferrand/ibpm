#!/usr/bin/env python3
"""Send a simulated event to the local IBPM collector."""
import json
import os
import socket
from datetime import datetime, timezone

now = datetime.now(timezone.utc)
event = {
    "version": 1, "agent": "SIM400", "runId": "simulation-001",
    "sequence": now.strftime("%Y%m%d%H%M%S%f"),
    "timestamp": now.isoformat().replace("+00:00", "Z"),
    "source": "SIMULATOR", "event": "TAPE_FILE_ACCESS",
    "job": {"name": "BACKUP", "user": "QSYSOPR", "number": "012345"},
    "phase": "SAVLIB", "library": "DEMO", "fileLabel": "DEMO",
    "volume": "SIM001", "device": "TAP01", "fileSequence": "0001", "fileSection": "0001"
}
host = os.getenv("IBPM_HOST", "127.0.0.1")
port = int(os.getenv("IBPM_UDP_PORT", "5514"))
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as client:
    client.sendto(json.dumps(event).encode("utf-8"), (host, port))
print(f"Sent simulated event to {host}:{port}")
