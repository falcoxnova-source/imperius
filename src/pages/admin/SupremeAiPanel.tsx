import { useCallback, useEffect, useState } from 'react';
import { Activity, Brain, Loader2, Power, RefreshCw, Save, Swords } from 'lucide-react';
import { supabase } from '../../lib/supabase';
import { NpcGrowthReport } from './NpcGrowthReport';

/**
 * [IASUP1] Admin > IA Suprema (Sol Invictus).
 * El agente (Go + Redis) decide con un cerebro de reglas, sin IA externa, y juega con las mismas
 * funciones que un jugador. La seguridad esta en la base de datos (npc_ai_exec / admin_npc_ai_*).
 */

type Settings = {
  enabled: boolean;
  mode: 'shadow' | 'live';
  interval_min: number;
  max_actions_per_cycle: number;
  max_actions_per_hour: number;
  allow_attacks: boolean;
  pro_enabled?: boolean;
  pro_allow_raids?: boolean;
};

type ProInfo = {
  licenses: number;
  playing: number;
  actions_ok_24h: number;
  accounts: { user_id: string; username: string; points: number; expires_at: string; autopilot_on: boolean; playing: boolean; last_run_at: string | null; memory: string | null }[];
} | null;

type Runtime = {
  stats: {
    load1?: number; load5?: number; cpus?: number; agent_cpu_pct?: number; rss_mb?: number;
    throttle?: string; bots_due?: number; bots_run?: number; bots_skipped?: number;
    decisions_tick?: number; avg_ms?: number; version?: string; redis?: boolean;
  };
  updated_at: string | null;
  online: boolean;
} | null;

type Activity1h = { decisions_1h: number; actions_ok_1h: number; actions_fail_1h: number } | null;

const THROTTLE: Record<string, { label: string; cls: string }> = {
  normal: { label: 'Normal', cls: 'text-emerald-400' },
  reducido: { label: 'Reducido (servidor cargado)', cls: 'text-amber-400' },
  pausado: { label: 'Pausado salvo ataques (servidor muy cargado)', cls: 'text-red-400' },
  apagado: { label: 'Apagado', cls: 'text-slate-400' },
};

type DecisionRow = {
  id: number;
  bot: string;
  mode: string;
  reasoning: string | null;
  actions: unknown[];
  results: { action?: { type?: string; code?: string; qty?: number }; status?: string; note?: string; result?: { success?: boolean; error?: string } }[];
  error: string | null;
  at: string;
};

const fmtDate = (s: string | null) => (s ? new Date(s).toLocaleString() : '—');

const ACTION_LABEL: Record<string, string> = {
  build: 'construir', research: 'investigar', ship: 'tropa', defense: 'defensa',
  espionage: 'espiar', attack: 'atacar', colonize: 'colonizar', deploy: 'poner a salvo', transport: 'enviar recursos',
};

function RuntimeBox({ runtime, activity }: { runtime: Runtime; activity: Activity1h }) {
  const st = runtime?.stats ?? {};
  const th = THROTTLE[st.throttle ?? ''] ?? { label: st.throttle ?? '—', cls: 'text-slate-400' };
  const cpus = st.cpus ?? 0;
  const loadPct = cpus > 0 && st.load1 != null ? Math.round((st.load1 / cpus) * 100) : null;
  return (
    <div className="p-3 bg-slate-900/50 rounded-lg border border-slate-700/40 text-xs text-slate-300 grid gap-2 sm:grid-cols-2 lg:grid-cols-4">
      <div className="flex items-center gap-2">
        <Activity className={`w-4 h-4 ${runtime?.online ? 'text-emerald-400' : 'text-red-400'}`} />
        Servicio: <b className={runtime?.online ? 'text-emerald-400' : 'text-red-400'}>{runtime?.online ? 'en línea' : 'sin señal'}</b>
        <span className="text-slate-500">({fmtDate(runtime?.updated_at ?? null)})</span>
      </div>
      <div>
        Carga del servidor: <b className={loadPct != null && loadPct >= 175 ? 'text-red-400' : loadPct != null && loadPct >= 100 ? 'text-amber-400' : 'text-emerald-400'}>
          {st.load1?.toFixed(2) ?? '—'}</b> / {cpus || '—'} CPU {loadPct != null ? `(${loadPct}%)` : ''}
      </div>
      <div>Ritmo: <b className={th.cls}>{th.label}</b></div>
      <div>Agente: <b>{st.agent_cpu_pct ?? 0}%</b> CPU · <b>{st.rss_mb ?? 0}</b> MB · {st.avg_ms ?? 0} ms/decisión</div>
      <div className="sm:col-span-2 lg:col-span-4 text-slate-400">
        Última revisión: {st.bots_run ?? 0} atendidos de {st.bots_due ?? 0} pendientes{st.bots_skipped ? ` (${st.bots_skipped} esperan)` : ''}
        {' · '}Última hora: {activity?.decisions_1h ?? 0} decisiones · {activity?.actions_ok_1h ?? 0} acciones hechas · {activity?.actions_fail_1h ?? 0} fallidas
      </div>
    </div>
  );
}

export function SupremeAiPanel() {
  const [settings, setSettings] = useState<Settings | null>(null);
  const [runtime, setRuntime] = useState<Runtime>(null);
  const [activity, setActivity] = useState<Activity1h>(null);
  const [pro, setPro] = useState<ProInfo>(null);
  const [decisions, setDecisions] = useState<DecisionRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [msg, setMsg] = useState<{ ok: boolean; text: string } | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    const [ov, dec] = await Promise.all([
      supabase.rpc('admin_npc_ai_overview'),
      supabase.rpc('admin_npc_ai_decisions', { p_bot: null, p_limit: 60 }),
    ]);
    if (ov.error) setMsg({ ok: false, text: ov.error.message });
    else {
      setSettings(ov.data.settings);
      setRuntime(ov.data.runtime || null);
      setActivity(ov.data.activity || null);
      setPro(ov.data.pro || null);
    }
    if (!dec.error) setDecisions((dec.data as DecisionRow[]) || []);
    setLoading(false);
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  const saveSettings = async (patch: Partial<Settings>) => {
    if (!settings) return;
    setSaving(true);
    setMsg(null);
    const { error } = await supabase.rpc('admin_npc_ai_update_settings', { p_settings: patch });
    setSaving(false);
    if (error) setMsg({ ok: false, text: error.message });
    else {
      setMsg({ ok: true, text: 'Guardado' });
      await load();
    }
  };

  if (loading && !settings) {
    return <div className="flex items-center gap-2 text-slate-400 p-6"><Loader2 className="w-4 h-4 animate-spin" /> Cargando…</div>;
  }
  if (!settings) return <div className="text-red-400 p-6">{msg?.text || 'No se pudo cargar'}</div>;

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between flex-wrap gap-3">
        <div>
          <h2 className="text-xl font-semibold text-white flex items-center gap-2"><Brain className="w-5 h-5 text-yellow-400" /> IA Suprema: Sol Invictus</h2>
          <p className="text-xs text-slate-400 mt-1 max-w-3xl">
            Gobierna las cuentas que tienen al dios supremo, con las mismas reglas que un jugador (costos, requisitos, tiempos y protección de novatos).
            Es gratis, sin API externa, y reacciona en tiempo real. Con el Escudo de Paz activo no ataca ni espía.
            Nunca toca TUNG, USDT, mercado, P2P, casino ni retiros.
          </p>
        </div>
        <button onClick={() => void load()} className="flex items-center gap-1.5 px-3 py-1.5 bg-slate-700 hover:bg-slate-600 rounded text-sm text-white">
          <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} /> Actualizar
        </button>
      </div>

      {msg && <div className={`text-sm px-3 py-2 rounded ${msg.ok ? 'bg-emerald-900/30 text-emerald-300' : 'bg-red-900/30 text-red-300'}`}>{msg.text}</div>}

      <RuntimeBox runtime={runtime} activity={activity} />

      {/* Cuentas con el dios supremo */}
      <div className="p-4 bg-slate-900/50 rounded-lg border border-yellow-500/30 space-y-3">
        <div className="flex items-center justify-between flex-wrap gap-3">
          <div>
            <h3 className="text-sm font-semibold text-yellow-200">☀️ Cuentas con Sol Invictus</h3>
            <p className="text-[11px] text-slate-400 max-w-2xl">
              Las cuentas con <b>Sol Invictus</b> y el piloto encendido las lleva esta IA (Júpiter deja de tocarlas).
              El precio se cambia en <b>Oficiales</b>. Para darlo por días usa el botón <b>☀️ Sol Invictus</b> en <b>Usuarios</b>.
            </p>
          </div>
          <div className="flex gap-2 flex-wrap">
            <button disabled={saving} onClick={() => void saveSettings({ pro_enabled: !(settings.pro_enabled ?? true) })}
              className={`px-3 py-1.5 rounded text-xs font-semibold ${(settings.pro_enabled ?? true) ? 'bg-emerald-600 text-white' : 'bg-slate-700 text-slate-200'}`}>
              <Power className="w-3.5 h-3.5 inline mr-1" />{(settings.pro_enabled ?? true) ? 'IA encendida' : 'IA en pausa'}
            </button>
            <button disabled={saving} onClick={() => void saveSettings({ pro_allow_raids: !(settings.pro_allow_raids ?? true) })}
              className={`px-3 py-1.5 rounded text-xs font-semibold ${(settings.pro_allow_raids ?? true) ? 'bg-red-700 text-white' : 'bg-slate-700 text-slate-200'}`}>
              <Swords className="w-3.5 h-3.5 inline mr-1" />Saqueos {(settings.pro_allow_raids ?? true) ? 'permitidos' : 'desactivados'}
            </button>
          </div>
        </div>
        <div className="text-xs text-slate-300">
          {pro?.licenses ?? 0} licencias vigentes · {pro?.playing ?? 0} jugando ahora · {pro?.actions_ok_24h ?? 0} acciones hechas en 24 h
        </div>
        {pro && pro.accounts.length > 0 && (
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead className="text-slate-400 text-left">
                <tr><th className="py-1 pr-2">Jugador</th><th className="pr-2">Puntos</th><th className="pr-2">Vence</th><th className="pr-2">Piloto</th><th className="pr-2">Última decisión</th><th>Memoria</th></tr>
              </thead>
              <tbody>
                {pro.accounts.map((a) => (
                  <tr key={a.user_id} className="border-t border-slate-800 align-top">
                    <td className="py-1.5 pr-2 text-white">{a.username}</td>
                    <td className="pr-2 text-slate-300">{a.points.toLocaleString()}</td>
                    <td className="pr-2 text-slate-300 whitespace-nowrap">{fmtDate(a.expires_at)}</td>
                    <td className="pr-2">{a.playing ? <span className="text-emerald-400">Jugando</span> : a.autopilot_on ? <span className="text-amber-400">En pausa</span> : <span className="text-slate-500">Apagado por el jugador</span>}</td>
                    <td className="pr-2 text-slate-400 whitespace-nowrap">{fmtDate(a.last_run_at)}</td>
                    <td className="text-slate-500 max-w-xs">{a.memory || ''}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      <div className="p-4 bg-slate-900/50 rounded-lg border border-slate-700/40 max-w-md">
        <SettingsNumbers settings={settings} saving={saving} onSave={saveSettings} />
      </div>

      {/* [NPCECO1] */}
      <NpcGrowthReport />

      {/* Decisiones */}
      <div className="p-4 bg-slate-900/50 rounded-lg border border-slate-700/40">
        <h3 className="text-sm font-medium text-slate-300 mb-3">Últimas decisiones</h3>
        <div className="space-y-2 max-h-[600px] overflow-y-auto pr-1">
          {decisions.length === 0 && <p className="text-slate-500 text-sm">Sin decisiones todavía.</p>}
          {decisions.map((d) => (
            <div key={d.id} className="p-2 bg-slate-800/50 rounded text-xs">
              <div className="flex items-center gap-2 flex-wrap">
                <span className="text-white font-semibold">{d.bot}</span>
                <span className={`px-1.5 rounded ${d.mode === 'live' ? 'bg-amber-900/50 text-amber-300' : 'bg-cyan-900/50 text-cyan-300'}`}>{d.mode === 'live' ? 'Real' : 'Sombra'}</span>
                <span className="text-slate-500">{fmtDate(d.at)}</span>
              </div>
              {d.reasoning && <p className="text-slate-300 mt-1">{d.reasoning}</p>}
              {d.error && <p className="text-red-400 mt-1">Error: {d.error}</p>}
              {d.results?.length > 0 && (
                <ul className="mt-1 space-y-0.5">
                  {d.results.map((r, i) => {
                    const ok = r.status === 'executed' && r.result?.success;
                    const color = r.status === 'shadow' ? 'text-cyan-300' : ok ? 'text-emerald-400' : 'text-red-400';
                    const label = r.status === 'shadow' ? 'propuesta' : r.status === 'rejected' ? 'rechazada' : ok ? 'hecha' : 'falló';
                    return (
                      <li key={i} className={color}>
                        • {ACTION_LABEL[r.action?.type ?? ''] ?? r.action?.type} {r.action?.code ?? ''}{r.action?.qty ? ` ×${r.action.qty}` : ''} — {label}
                        {r.note && r.status !== 'shadow' ? ` (${r.note})` : ''}{r.result?.error ? ` (${r.result.error})` : ''}
                      </li>
                    );
                  })}
                </ul>
              )}
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

function SettingsNumbers({ settings, saving, onSave }: { settings: Settings; saving: boolean; onSave: (p: Partial<Settings>) => Promise<void> }) {
  const [interval, setIntervalMin] = useState(settings.interval_min);
  const [perCycle, setPerCycle] = useState(settings.max_actions_per_cycle);
  const [perHour, setPerHour] = useState(settings.max_actions_per_hour);
  useEffect(() => {
    setIntervalMin(settings.interval_min);
    setPerCycle(settings.max_actions_per_cycle);
    setPerHour(settings.max_actions_per_hour);
  }, [settings]);
  const field = (label: string, value: number, set: (n: number) => void, min: number, max: number) => (
    <label className="flex items-center justify-between gap-2 text-xs text-slate-400">
      {label}
      <input type="number" min={min} max={max} value={value} onChange={(e) => set(Number(e.target.value))}
        className="w-20 bg-slate-800 text-white rounded px-2 py-1 text-right" />
    </label>
  );
  return (
    <div className="space-y-2">
      {field('Decidir cada (min)', interval, setIntervalMin, 5, 240)}
      {field('Acciones por turno', perCycle, setPerCycle, 1, 10)}
      {field('Acciones por hora (máx.)', perHour, setPerHour, 1, 120)}
      <button disabled={saving}
        onClick={() => void onSave({ interval_min: interval, max_actions_per_cycle: perCycle, max_actions_per_hour: perHour })}
        className="flex items-center gap-1.5 px-3 py-1.5 bg-cyan-700 hover:bg-cyan-600 rounded text-xs text-white font-semibold">
        <Save className="w-3.5 h-3.5" /> Guardar
      </button>
    </div>
  );
}
