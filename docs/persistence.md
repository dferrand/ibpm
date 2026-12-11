# Persistence and sessions

Default: embedded persistent H2 at ./data/ibpm.mv.db, one server process per database.
On IBM i (os.name OS/400), the ibmi profile selects the installed native JDBC driver
and jdbc:db2:*local. Create schema IBPM beforehand (or choose IBPM_DB_SCHEMA);
grant the server job profile create/select/insert privileges and ensure the native
driver is on the JVM classpath. Set IBPM_JDBC_URL to override the URL.
Use SPRING_DATASOURCE_USERNAME/PASSWORD if required by your configuration.
No automatic fallback to H2 on IBM i if Db2 fails.

IBPM_EVENT is created on first startup; raw JSON is retained with a unique event
key. GET /api/events remains limited to 500 recent events; GET /api/systems
includes historical systems. GET /api/sessions reconstructs sessions from starts
in sequence order, distinguishes repeated starts in one job/date, and reports
incomplete prior sessions. Events without a start remain in raw history.
The initial implementation scans all history per sessions request; no retention
or materialized projections yet. Median of up to ten prior normal runs (minimum
three) is an estimated total duration, not measured progress. Backup activity
is not yet captured, so mixed full/incremental histories can distort estimates.
No live ETA percentage is returned. Native agent unchanged.

H2 and Db2 use common SQL; Db2 deployment and driver visibility need validation
on IBM i. No schema migration framework yet; this is schema version one.
