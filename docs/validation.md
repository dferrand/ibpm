# Pre-production validation checklist

1. Verify IBM i V7R3 PTF level, BRMS installation and 5770-SS1 option 18.
2. Inspect WRKREGINF EXITPNT(QIBM_A1A_TAPE_INF) and BRMS-owned MSE registrations.
3. Verify the complete MEDI0100 parameter ABI from IBM documentation.
4. Test sender and save operations on a nonproduction partition.
5. Test restricted-state TCP/IP manually; validate no extra subsystem required.
6. Test receiver unavailable; exit must never fail the backup.
7. Confirm rollback, duplicate/lost event handling and save success.
8. Do not install an exit in production before completing this checklist.
