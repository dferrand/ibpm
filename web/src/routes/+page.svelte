<script lang="ts">
  import { onMount } from 'svelte';
  import { Content, Header, Tile, Tag, DataTable } from 'carbon-components-svelte';
  import 'carbon-components-svelte/css/g100.css';
  type Session = {
    id: string; agent: string; controlGroup: string; startedAt: string;
    endedAt: string | null; status: string; lastFile: string | null;
    volume: string | null; device: string | null; completedEntries: number;
    durationSeconds: number | null; estimatedTotalSeconds: number | null;
    historicalSamples: number;
  };
  let sessions: Session[] = [];
  let loadError = false;
  let selectedSystem = '';
  let loading = true;
  $: visible = sessions.filter(s => !selectedSystem || s.agent === selectedSystem);
  $: running = visible.filter(s => s.status === 'RUNNING');
  $: history = visible.filter(s => s.status !== 'RUNNING');
  function localTime(value: string): string {
    const date = new Date(value);
    return Number.isNaN(date.getTime()) ? value : date.toLocaleString();
  }
  function duration(seconds: number | null): string {
    if (seconds === null || !Number.isFinite(seconds)) return 'Unknown';
    const n = Math.max(0, Math.round(seconds));
    const h = Math.floor(n / 3600), m = Math.floor(n % 3600 / 60);
    return h ? h + 'h ' + m + 'm' : m ? m + 'm ' + n % 60 + 's' : n + 's';
  }
  let events: Record<string, unknown>[] = [];
  let connected = false;
  let systems: string[] = [];
  onMount(() => {
    let active = true;
    let busy = false;
    let dirty = false;
    const load = async () => {
      if (busy) { dirty = true; return; }
      busy = true;
      try {
        const responses = await Promise.all(['/api/events', '/api/systems', '/api/sessions'].map(url => fetch(url)));
        if (responses.some(r => !r.ok)) throw new Error('Collector unavailable');
        const [nextEvents, nextSystems, nextSessions] = await Promise.all(responses.map(r => r.json()));
        if (!active) return;
        events = nextEvents;
        systems = nextSystems;
        sessions = nextSessions;
        loadError = false;
      } catch { if (active) loadError = true; }
      finally {
        busy = false;
        if (active) {
          loading = false;
          if (dirty) { dirty = false; void load(); }
        }
      }
    };
    void load();
    const stream = new EventSource('/api/stream');
    stream.onopen = () => { if (active) { connected = true; void load(); } };
    stream.onerror = () => { if (active) connected = false; };
    // Coalesce bursts of tape/item events; poll as fallback after disconnect.
    let refresh: ReturnType<typeof setTimeout> | undefined;
    stream.addEventListener('event', () => {
      if (!active || refresh !== undefined) return;
      refresh = setTimeout(() => { refresh = undefined; void load(); }, 750);
    });
    const poll = setInterval(() => void load(), 15000);
    return () => { active = false; stream.close(); clearInterval(poll); clearTimeout(refresh); };
  });
  function qualifiedJob(value: unknown): string {
    if (!value || typeof value !== 'object') return '';
    const job = value as Record<string, unknown>;
    return [job.number, job.user, job.name].every(v => typeof v === 'string' && v.length > 0)
      ? [job.number, job.user, job.name].join('/') : '';
  }
  $: rows = events.filter(e => !selectedSystem || e.agent === selectedSystem).slice(0, 100).map((e, i) => ({
    id: String(i), timestamp: localTime(String(e.timestamp ?? '')), agent: String(e.agent ?? ''),
    volume: String(e.volume ?? ''), device: String(e.device ?? ''), fileSequence: String(e.fileSequence ?? ''),
    job: qualifiedJob(e.job), event: String(e.event ?? ''), phase: String(e.fileLabel ?? e.library ?? e.phase ?? '')
  }));
  const headers = [{ key: 'timestamp', value: 'Time' }, { key: 'agent', value: 'IBM i' },
    { key: 'job', value: 'Qualified job' }, { key: 'event', value: 'Event' }, { key: 'phase', value: 'File / Library' }, { key: 'volume', value: 'Volume' },
    { key: 'device', value: 'Device' }, { key: 'fileSequence', value: 'Tape file #' }] as const;
</script>

<svelte:head><title>IBPM | Backup Progress Monitor</title></svelte:head>
<Header company="IBM i" platformName="Backup Progress Monitor" />
<Content>
  <h1>IBM i backup activity</h1>
  <p>Observed backup activity and historical duration estimates.</p>
  {#if loadError}<p role="alert">Collector unavailable. Displayed data may be stale.</p>{/if}
  <label for="system">System</label>
  <select id="system" bind:value={selectedSystem}><option value="">All systems</option>{#each systems as system}<option value={system}>{system}</option>{/each}</select>
  <div class="tiles">
    <Tile><h2>{systems.length}</h2><p>Reporting systems</p></Tile>
    <Tile><h2>{events.length}</h2><p>Recent events</p></Tile>
    <Tile><Tag type={connected ? 'green' : 'gray'}>{connected ? 'Live stream connected' : 'Waiting for collector'}</Tag></Tile>
  </div>
  <h2>Active backups ({running.length})</h2>
  {#if loading}<p>Loading backup sessions…</p>
  {:else if !running.length}<p>No open backup sessions.</p>{/if}
  <div class="tiles">
    {#each running as session (session.id)}
      <Tile>
        <Tag type="blue">Start observed</Tag>
        <h2>{session.agent} / {session.controlGroup}</h2>
        <dl>
          <dt>Started (local time)</dt><dd>{localTime(session.startedAt)}</dd>
          <dt>Last observed tape file</dt><dd>{session.lastFile || 'Not yet observed'}</dd>
          <dt>Volume / device</dt><dd>{session.volume || '—'} / {session.device || '—'}</dd>
          <dt>Entries processed</dt><dd>{session.completedEntries}</dd>
          <dt>Historical total duration</dt><dd>{duration(session.estimatedTotalSeconds)}</dd>
          <dt>Historical samples</dt><dd>{session.historicalSamples}</dd>
        </dl>
        <p class="note">No measured percentage available. A missing completion event may leave this session open.</p>
      </Tile>
    {/each}
  </div>
  <h2>Backup history</h2>
  {#if history.length}
    <div class="scroll"><table><thead><tr><th>System</th><th>Control group</th><th>Started (local time)</th><th>Status</th><th>Duration</th><th>Entries</th></tr></thead>
      <tbody>{#each history.slice(0,100) as session (session.id)}
        <tr><td>{session.agent}</td><td>{session.controlGroup}</td><td>{localTime(session.startedAt)}</td>
          <td><Tag type={session.status === 'NORMAL' ? 'green' : 'gray'}>{session.status}</Tag></td>
          <td>{duration(session.durationSeconds)}</td><td>{session.completedEntries}</td></tr>
      {/each}</tbody></table></div>
  {:else}<p>No completed or superseded sessions recorded.</p>{/if}
  <h2>Event log</h2>
  {#if rows.length}
    <DataTable {headers} {rows} size="compact" />
  {:else}
    <p>No backup events received. Start the receiver and run the simulator.</p>
  {/if}
</Content>
<style>
  select { background: #393939; color: #f4f4f4; padding: .6rem; margin-left: .8rem; }
  dl { display: grid; gap: .35rem; margin: 1rem 0; }
  dt, .note { color: #c6c6c6; font-size: .875rem; }
  dd { margin: 0 0 .6rem; overflow-wrap: anywhere; }
  .scroll { overflow-x: auto; }
  table { width: 100%; border-collapse: collapse; font-size: .875rem; }
  th, td { text-align: left; padding: .8rem; border-bottom: 1px solid #525252; }
  th { background: #393939; }
  h1 { margin: 1.5rem 0 1rem; }
  h2 { margin: 1rem 0; }
  .tiles { display: grid; grid-template-columns: repeat(auto-fit,minmax(14rem,1fr)); gap: 1rem; margin: 2rem 0; }
</style>
