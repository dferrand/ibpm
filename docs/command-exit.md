# Command analyzer start exit

IBPMCMD observes QBRM/STRBKUBRM through QIBM_QCA_RTV_COMMAND RTVC0100.
Build with makei build in ibmi. Register manually with an unused program number:

```cl
ADDEXITPGM EXITPNT(QIBM_QCA_RTV_COMMAND) FORMAT(RTVC0100) PGMNBR(*HIGH) PGM(IBPM/IBPMCMD) PGMDTA(*JOB 20 'STRBKUBRM QBRM      ')
```

The first ten bytes are STRBKUBRM followed by one blank; the next ten are QBRM followed by six blanks. Twenty bytes select before execution. Existing tape registration supplies collector configuration. Registration requires *ALLOBJ and *SECADM. Use WRKREGINF to identify the assigned program number for rollback with RMVEXITPGM.

Only explicit SBMJOB(*NO) with immediate or absent SCDTIME emits CONTROL_GROUP_START. *YES, *CTLSBS, *CONSOLE and unknown/missing values are ignored. The analyzer provides keyword-formatted command text; the parser handles nested parentheses, quoted strings and spacing. Unicode input is skipped. Replacement command text is preferred when present. No full command text is transmitted.

A start event indicates command execution is about to be attempted, not proof BRMS accepted the group. Existing runId remains job/date; server session segmentation is deferred.

Test HHTEST with *NO and *YES: expect one start in the executing job, no start in the submitting job, then existing tape and item events and completion. Test *CTLSBS only in a suitable environment. Compile and runtime validation pending.

References:
- https://www.ibm.com/docs/en/i/7.4.0?topic=ssw_ibm_i_74%2Fapis%2Fxcartv.html
- https://www.ibm.com/support/pages/cl-retrieve-exit-programs-can-run-after-command-completion
