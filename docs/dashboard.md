# Backup dashboard

The Carbon overview shows open sessions, observed tape activity, historical total
duration and completed entry counts, with a system filter and backup history.
It refreshes after SSE events and polls every 15 seconds. It does not show a
percentage or infer elapsed time from agent-local timestamps in another time zone.
Open sessions are not proof that a job is still running; missing UDP completion
events may leave them open. Historical estimates mix backup activities until the
agent reports activity. Run npm install, npm run check and npm run build in web.
