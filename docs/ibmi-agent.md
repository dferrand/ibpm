# IBM i agent prototype (V7R3)

Build with TOBi in library IBPM. No automatic exit registration.

## Configuration
Register IBPM/IBPMEXIT at QIBM_A1A_TAPE_INF / MEDI0100 using an unused program number, on a test partition only. Example:

```cl
ADDEXITPGM EXITPNT(QIBM_A1A_TAPE_INF) FORMAT(MEDI0100) +
 PGMNBR(100) PGM(IBPM/IBPMEXIT) +
 PGMDTA(37 *CALC 'HOST=192.0.2.10;PORT=5514')
```

HOST is required (IPv4); PORT defaults to 5514; AGENT defaults to the native IBM i system name via QWCRSSTS SSTS0100. Explicit AGENT overrides the default. No environment variables. Use CCSID 37 for this prototype. One registration of IBPM/IBPMEXIT is supported; duplicate or invalid registrations suppress events. IBPMCFG reads EXTI0200 using QUSRTVEI on each invocation, with bounded continuation and offset validation.

The callback derives a provisional run identifier from qualified job identity and date; separate backups in the same job/day may share it. Real session boundaries remain future work. Tape access is not proof of save completion.

## Testing
CALL PGM(IBPM/SWTEST) PARM('192.0.2.10') tests transport directly. Replace the documentation address. The test program still takes an explicit host and fixed port; a registration-aware test command is future work.

No IBM i compilation or runtime validation has been performed. Verify CCSID handling, registration lookup, system name fallback and restricted-state operation before production. Existing BRMS MSE registrations must remain untouched.

## Job identity
BRMS notifications contain `job.name`, `job.user`, and `job.number` from the RPG PSDS (positions 244–269). The job number is a six-character string. The UI displays number/user/name. These identify the job executing the exit; confirm it is the backup job for each save method during runtime validation.
