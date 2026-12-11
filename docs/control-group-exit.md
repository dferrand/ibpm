# BRMS control group exit

Build with makei build. Keep the existing MEDI0100 registration and PGMDTA.
In WRKCTLGBRM option 8, set Backup item exit program IBPMCTL, library IBPM,
format BKUI0100 or *BOTH if available on the installed BRMS level.
Do not replace an existing application exit without coordinating its use.
Start with a disposable control group. Remove the new setting to roll back.

IBPMCTL returns CTLO0100 action 1 before reading configuration or user space.
It uses QUSRTVUS to read the fixed header (20 or 29 bytes), not the entry array.
BKUI0100 emits CONTROL_GROUP_ITEMS_PROCESSED; BKUI0200 emits
CONTROL_GROUP_COMPLETION with raw completion fields when available.
Neither event implies successful backup or a true start notification.
The current runId remains job/date; session correlation is not implemented.
Test compilation, continuation, callback contents and authority on IBM i
before enabling in the backup policy. No BRMS commands are called by the exit.

Reference: https://www.ibm.com/docs/en/i/7.5.0?topic=services-control-group-exit-program

Entry telemetry: each callback sends a summary and one event per decoded entry, sharing the callback sequence but distinguished by entryIndex. BKUI0100 uses a 46-byte fixed entry, BKUI0200 uses 44 bytes. Message keys preserve their raw four-byte bit pattern as signed integers; job log retrieval is deferred. BKUI0200 status N/E/F maps to NORMAL/ERRORS/FAILED; type C denotes group completion, B item completion. Entry traversal is capped at 1000 and assumes absolute next offsets; validate multi-entry callbacks on IBM i. No command text is transmitted.
