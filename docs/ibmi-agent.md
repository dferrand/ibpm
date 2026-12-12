# IBM i agent prototype (V7R3)

Build with TOBi in library IBPM. No automatic exit registration.

## Configuration
Register IBPM/IBPMEXIT at QIBM_A1A_TAPE_INF / MEDI0100 using an unused program number, on a test partition only. Example:

```cl
ADDEXITPGM EXITPNT(QIBM_A1A_TAPE_INF) FORMAT(MEDI0100) +
 PGMNBR(100) PGM(IBPM/IBPMEXIT) +
 PGMDTA(37 *CALC 'HOST=192.0.2.10;PORT=5514')
```

HOST is required (IPv4); PORT defaults to 5514; AGENT defaults to the native IBM i system name via QWCRSSTS SSTS0100. Explicit AGENT overrides the default. No environment variables. Registration data is converted from its declared CCSID using native QtqIconvOpen/iconv. Binary CCSID 65535 and unsupported conversions are rejected. One registration of IBPM/IBPMEXIT is supported; duplicate or invalid registrations suppress events. IBPMCFG reads EXTI0200 using QUSRTVEI on each invocation, with bounded continuation and offset validation.

The callback derives a provisional run identifier from qualified job identity and date; separate backups in the same job/day may share it. Real session boundaries remain future work. Tape access is not proof of save completion.

## Testing
CALL PGM(IBPM/SWTEST) PARM('192.0.2.10') tests transport directly. Replace the documentation address. The test program still takes an explicit host and fixed port; use CALL PGM(IBPM/CFGTEST) to inspect the registration without sending traffic.

No IBM i compilation or runtime validation has been performed. Verify CCSID handling, registration lookup, system name fallback and restricted-state operation before production. Existing BRMS MSE registrations must remain untouched.

## Job identity
BRMS notifications contain `job.name`, `job.user`, and `job.number` from the RPG PSDS (positions 244–269). The job number is a six-character string. The UI displays number/user/name. These identify the job executing the exit; confirm it is the backup job for each save method during runtime validation.

## Configuration diagnostics

Run `CALL PGM(IBPM/CFGTEST)` and inspect the displayed messages. RC 0 means success; negative codes suppress events without interrupting the backup.

| RC | Meaning |
|---|---|
| -10 | Registration API or receiver error |
| -11 | Invalid entry offset |
| -12 | Duplicate registration or invalid data bounds |
| -13 | Unsupported CCSID or conversion failure |
| -14 | Registration missing or continuation limit reached |
| -15 | Invalid configuration syntax or value |
| -16 | HOST missing |
| -17 | System name lookup or validation failed |
| -99 | Unexpected RPG exception |

Test with CCSID 37, 297 and 1147 registrations before deploying the new conversion implementation.
