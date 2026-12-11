# Architecture and safety

Native free-format ILE RPG on IBM i 7.3 will send UDP notifications without relying on another job, a server subsystem, PASE or QShell during restricted state. TOBi is a build-time tool only.

BRMS control-group exits provide phase boundaries. BRMS QIBM_A1A_TAPE_INF (MEDI0100) may provide tape-file-completion notifications, pending verification of the V7R3 parameter format and execution behavior. Existing BRMS MSE registrations QIBM_QTA* must be left untouched.

Exit handlers must not block or cause a save to fail. UDP may lose or reorder events; use agent/runId/sequence to deduplicate. Missing notifications do not imply save failure. Progress estimates require historical data and must be labelled estimates.

Future: implement RPG socket sender and BRMS exit, restricted-state test and rollback procedures, authentication, durable PostgreSQL storage, historical ETA.
