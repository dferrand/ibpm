# Deploy IBPM

GitHub Actions (Build IBPM) builds the static frontend and packages it with the
Spring Boot backend. Download the ibpm artifact from a successful workflow run,
unzip it, and transfer ibpm.jar to the server.

Run with Java 21:

    java -jar ibpm.jar --server.port=8081 --ibpm.udp-bind=0.0.0.0

Open http://server:8081/. The frontend and API share the same HTTP port.
No Node.js or Gradle is required on the deployment host. On IBM i, the native
JDBC driver must be available to Java and the IBPM schema must exist; see
persistence.md. On other platforms the default database is embedded H2.
The artifact is not a GitHub Release and is subject to Actions retention.
