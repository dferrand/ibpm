<script lang="ts">
  import { onMount } from 'svelte';
  import { Content, Header, HeaderName, Tile, Tag, DataTable } from 'carbon-components-svelte';
  import 'carbon-components-svelte/css/g100.css';
  let events: Record<string, unknown>[] = [];
  let connected = false;
  let systems: string[] = [];
  onMount(() => {
    let active = true;
    const load = async () => {
      try {
        const response = await fetch('/api/events');
        if (!response.ok) return;
        events = await response.json();
        systems = [...new Set(events.map((e) => String(e.agent ?? 'unknown')))];
      } catch { /* receiver may be offline */ }
    };
    void load();
    const stream = new EventSource('/api/stream');
    stream.onopen = () => { if (active) connected = true; };
    stream.onerror = () => { if (active) connected = false; };
    stream.addEventListener('event', (event) => {
      if (!active) return;
      try {
        const value = JSON.parse((event as MessageEvent).data);
        events = [value, ...events].slice(0, 500);
        systems = [...new Set(events.map((e) => String(e.agent ?? 'unknown')))];
      } catch { /* ignore malformed event */ }
    });
    return () => { active = false; stream.close(); };
  });
  function qualifiedJob(value: unknown): string {
    if (!value || typeof value !== 'object') return '';
    const job = value as Record<string, unknown>;
    return [job.number, job.user, job.name].every(v => typeof v === 'string' && v.length > 0)
      ? [job.number, job.user, job.name].join('/') : '';
  }
  $: rows = events.slice(0, 100).map((e, i) => ({
    id: String(i), timestamp: String(e.timestamp ?? ''), agent: String(e.agent ?? ''),
    volume: String(e.volume ?? ''), device: String(e.device ?? ''), fileSequence: String(e.fileSequence ?? ''),
    job: qualifiedJob(e.job), event: String(e.event ?? ''), phase: String(e.fileLabel ?? e.library ?? e.phase ?? '')
  }));
  const headers = [{ key: 'timestamp', value: 'Time' }, { key: 'agent', value: 'IBM i' },
    { key: 'job', value: 'Qualified job' }, { key: 'event', value: 'Event' }, { key: 'phase', value: 'File / Library' }, { key: 'volume', value: 'Volume' },
    { key: 'device', value: 'Device' }, { key: 'fileSequence', value: 'Tape file #' }];
</script>

<svelte:head><title>IBPM | Backup Progress Monitor</title></svelte:head>
<Header company="IBM i" platformName="Backup Progress Monitor">
  <HeaderName href="/" prefix="IBPM">Overview</HeaderName>
</Header>
<Content>
  <h1>IBM i backup activity</h1>
  <p>Live events from the IBM i restricted-state backup monitor.</p>
  <div class="tiles">
    <Tile><h2>{systems.length}</h2><p>Reporting systems</p></Tile>
    <Tile><h2>{events.length}</h2><p>Recent events</p></Tile>
    <Tile><Tag type={connected ? 'green' : 'gray'}>{connected ? 'Live stream connected' : 'Waiting for collector'}</Tag></Tile>
  </div>
  <h2>Event log</h2>
  {#if rows.length}
    <DataTable {headers} {rows} size="sm" />
  {:else}
    <p>No backup events received. Start the receiver and run the simulator.</p>
  {/if}
</Content>
<style>
  h1 { margin: 1.5rem 0 1rem; }
  h2 { margin: 1rem 0; }
  .tiles { display: grid; grid-template-columns: repeat(auto-fit,minmax(14rem,1fr)); gap: 1rem; margin: 2rem 0; }
</style>
