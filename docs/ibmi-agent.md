# IBM i agent prototype (V7R3)

Build in library IBPM using TOBi (makei build). The RPG programs currently use qualified calls to IBPM/IBPMUDP; do not change the target library without changing those calls.

## Test transport
Start the collector on a reachable management interface (IBPM_UDP_BIND). UDP port 5514. From IBM i:
```cl
CALL PGM(IBPM/SWTEST) PARM('192.0.2.10')
```
Replace the documentation IP with your collector IP. A successful local send is not confirmation of receipt. Check server events. Use an isolated network; messages are unauthenticated.

## BRMS callback
IBM i 7.3 BRMS manual SC41-5345 pp.391-392:
https://www.ibm.com/docs/ssw_ibm_i_73/rzai8/sc415345.pdf

MEDI0100: 300 bytes, length at 0, operation at 4, volume at 5, device at 22, device type at 32, VOL1 at 36, HDR1 at 116, HDR2 at 196. Output operation O only. The manual also says the exit is used at the beginning of tape access; do not infer completion. HDR1 file identifier is not necessarily a library name.

The exit is opt-in using job environment variables IBPM_HOST, IBPM_AGENT, IBPM_RUN_ID. Set these in the actual backup job before running BRMS. Values for agent/run ID and tape labels are restricted to a safe ASCII subset in this prototype; unsupported labels are dropped. Port is fixed at 5514. Timestamp is local IBM i time in RPG ISO format; the receiver currently preserves it as text. Sequence is a timestamp-derived provisional identifier, not a guaranteed monotonic counter across parallel jobs.

Inspect WRKREGINF EXITPNT(QIBM_A1A_TAPE_INF). On a disposable test partition only, after successful compilation and transport test, select an unused program number and register IBPM/IBPMEXIT for MEDI0100 using ADDEXITPGM. Remove only that exact registration with RMVEXITPGM. Never replace existing MSE or BRMS registrations. No automated registration is included.

## Known gaps
No IBM i compiler/runtime test has been performed. Verify RPG syntax, timestamp conversion, socket constants and parameter ABI on V7R3. Confirm actual exit invocation context and job environment visibility, restricted TCP/IP, no adverse save effects and rollback. No authentication, durable spool, phase instrumentation or native MSE replacement. Do not install in production.
