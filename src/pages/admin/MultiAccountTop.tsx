import { useCallback, useEffect, useMemo, useState } from 'react';
import { Ban, Crown, Fingerprint, Loader2, Network, RefreshCw, ShieldCheck, Undo2, UserPlus } from 'lucide-react';
import { supabase } from '../../lib/supabase';

// [MULTI1] Top de multicuentas: cada tarjeta junta las cuentas que salen por la misma IP o el mismo dispositivo.
interface Account {
  id: string; username: string; rank: number | null; points: number | null; is_banned: boolean; is_admin: boolean;
  created_at: string; last_activity: string | null; same_device: boolean; referred_by: string | null;
}
type Level = 'alta' | 'media' | 'baja';
interface Group { id: string; level: Level; ips: number; ip_list: string[] | null; devices: number; last_seen: string; accounts: Account[] }

const LEVELS: Record<Level, { label: string; hint: string; cls: string; bar: string }> = {
  alta: { label: 'Muy probable', hint: 'Usan el mismo dispositivo', cls: 'bg-red-500/15 text-red-300 border-red-500/40', bar: 'border-l-red-500' },
  media: { label: 'Probable', hint: 'Coinciden en varias IP', cls: 'bg-orange-500/15 text-orange-300 border-orange-500/40', bar: 'border-l-orange-500' },
  baja: { label: 'Dudoso', hint: 'Coinciden en una sola IP: puede ser familia o wifi publica', cls: 'bg-slate-500/15 text-slate-300 border-slate-500/40', bar: 'border-l-slate-500' },
};

const ago = (d: string | null) => {
  if (!d) return 'nunca';
  const m = Math.max(0, Math.floor((Date.now() - new Date(d).getTime()) / 60000));
  return m < 60 ? `hace ${m} min` : m < 1440 ? `hace ${Math.floor(m / 60)} h` : `hace ${Math.floor(m / 1440)} d`;
};

export function MultiAccountTop({ search }: { search: string }) {
  const [groups, setGroups] = useState<Group[]>([]);
  const [tracked, setTracked] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [level, setLevel] = useState<'all' | Level>('all');
  const [hideDone, setHideDone] = useState(true);
  const [shown, setShown] = useState(20);
  const [confirm, setConfirm] = useState<string | null>(null);
  const [busy, setBusy] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    const { data, error: e } = await supabase.rpc('admin_get_multi_accounts', { p_days: 30 });
    if (e || !data?.success) setError('No se pudo cargar la lista. Pulsa Actualizar.');
    else { setGroups(data.groups || []); setTracked(data.tracked || 0); setError(''); }
    setLoading(false);
  }, []);
  useEffect(() => { load(); }, [load]);

  const setBan = async (a: Account, ban: boolean) => {
    setBusy(a.id);
    setError('');
    const { data, error: e } = await supabase.rpc('admin_set_user_banned', { p_user_id: a.id, p_banned: ban });
    if (e || !data?.success) setError(data?.error || `No se pudo ${ban ? 'banear' : 'desbanear'} a ${a.username}.`);
    else setGroups(gs => gs.map(g => ({ ...g, accounts: g.accounts.map(x => (x.id === a.id ? { ...x, is_banned: ban } : x)) })));
    setBusy(null);
    setConfirm(null);
  };

  const list = useMemo(() => {
    const q = search.trim().toLowerCase();
    return groups.filter(g => (level === 'all' || g.level === level)
      && (!hideDone || q || g.accounts.filter(a => !a.is_banned).length > 1)
      && (!q || g.accounts.some(a => a.username.toLowerCase().includes(q)) || (g.ip_list || []).some(i => i.includes(q))));
  }, [groups, level, hideDone, search]);

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-2">
        {(['all', 'alta', 'media', 'baja'] as const).map(l => (
          <button key={l} onClick={() => { setLevel(l); setShown(20); }}
            className={`px-3 py-1.5 rounded-lg text-sm border transition-colors ${level === l ? 'bg-red-600/90 border-red-500 text-white' : 'bg-slate-900/50 border-slate-700/50 text-slate-300 hover:bg-slate-700/50'}`}>
            {l === 'all' ? 'Todas' : LEVELS[l].label} ({l === 'all' ? groups.length : groups.filter(g => g.level === l).length})
          </button>
        ))}
        <label className="flex items-center gap-2 text-sm text-slate-300 cursor-pointer sm:ml-2">
          <input type="checkbox" checked={hideDone} onChange={e => setHideDone(e.target.checked)} className="accent-red-600" />
          Ocultar resueltas
        </label>
        <button onClick={load} disabled={loading} aria-label="Actualizar lista"
          className="ml-auto p-2 rounded-lg bg-slate-700/50 hover:bg-slate-600/50 text-slate-300 disabled:opacity-50">
          {loading ? <Loader2 className="w-4 h-4 animate-spin" /> : <RefreshCw className="w-4 h-4" />}
        </button>
      </div>
      <p className="text-xs text-slate-400">
        Ultimos 30 dias · {tracked} cuentas con datos. La IP sola no prueba nada: una familia o un cafe comparten IP. Lo mas fiable es «mismo dispositivo».
      </p>
      {error && <p className="text-sm text-red-300 bg-red-500/10 border border-red-500/30 rounded-lg px-3 py-2">{error}</p>}
      {!loading && !error && list.length === 0 && (
        <div className="text-center py-10 text-slate-400"><ShieldCheck className="w-10 h-10 mx-auto mb-2 text-emerald-400" />No hay multicuentas con este filtro.</div>
      )}

      {list.slice(0, shown).map((g, i) => {
        const L = LEVELS[g.level];
        const main = g.accounts.find(a => !a.is_banned)?.id;
        return (
          <div key={g.id} className={`rounded-xl border border-slate-700/60 border-l-4 ${L.bar} bg-slate-900/40 overflow-hidden`}>
            <div className="flex flex-wrap items-center gap-2 px-4 py-3 bg-slate-800/60">
              <span className="text-slate-500 font-bold">#{i + 1}</span>
              <span className="text-white font-semibold">{g.accounts.length} cuentas</span>
              <span title={L.hint} className={`px-2 py-0.5 rounded-full text-xs border ${L.cls}`}>{L.label}</span>
              {g.devices > 0 && <span className="flex items-center gap-1 text-xs text-red-300"><Fingerprint className="w-3.5 h-3.5" /> Mismo dispositivo</span>}
              {g.ips > 0 && <span className="flex items-center gap-1 text-xs text-amber-300"><Network className="w-3.5 h-3.5" /> {g.ips} IP en comun</span>}
              <span className="text-xs text-slate-500 sm:ml-auto">Visto {ago(g.last_seen)}</span>
            </div>
            <div className="divide-y divide-slate-700/40">
              {g.accounts.map(a => (
                <div key={a.id} className={`flex flex-wrap items-center gap-x-4 gap-y-2 px-4 py-3 ${a.is_banned ? 'opacity-60' : ''}`}>
                  <span className={`w-20 shrink-0 text-center rounded-lg py-1 text-sm font-bold ${a.rank && a.rank <= 50 ? 'bg-amber-500/20 text-amber-300' : 'bg-slate-700/50 text-slate-300'}`}>
                    {a.rank ? `Top ${a.rank}` : 'Sin top'}
                  </span>
                  <div className="min-w-0 flex-1 basis-40">
                    <div className="flex flex-wrap items-center gap-1.5">
                      <span className="text-white font-medium break-all">{a.username.trim() || '(nombre en blanco)'}</span>
                      {a.id === main && <span title="La de mas puntos" className="flex items-center gap-1 text-[11px] text-amber-300"><Crown className="w-3.5 h-3.5" /> Principal</span>}
                      {a.is_admin && <span className="text-[11px] px-1.5 rounded bg-cyan-500/20 text-cyan-300">Admin</span>}
                      {a.is_banned && <span className="text-[11px] px-1.5 rounded bg-red-500/20 text-red-300">Baneada</span>}
                      {a.same_device && <Fingerprint className="w-3.5 h-3.5 text-red-300" aria-label="Mismo dispositivo" />}
                    </div>
                    <p className="text-xs text-slate-400">
                      {Number(a.points || 0).toLocaleString('es')} pts · creada {new Date(a.created_at).toLocaleDateString('es')} · activa {ago(a.last_activity)}
                    </p>
                    {a.referred_by && <p className="flex items-center gap-1 text-xs text-fuchsia-300"><UserPlus className="w-3.5 h-3.5" /> Referida por {a.referred_by}</p>}
                  </div>
                  {a.is_admin ? null : a.is_banned ? (
                    <button onClick={() => setBan(a, false)} disabled={busy === a.id} className="flex items-center gap-1.5 px-3 py-2 rounded-lg text-sm bg-slate-700/60 hover:bg-slate-600/60 text-slate-200 disabled:opacity-50">
                      {busy === a.id ? <Loader2 className="w-4 h-4 animate-spin" /> : <Undo2 className="w-4 h-4" />} Desbanear
                    </button>
                  ) : confirm === a.id ? (
                    <div className="flex gap-2">
                      <button onClick={() => setBan(a, true)} disabled={busy === a.id} className="flex items-center gap-1.5 px-3 py-2 rounded-lg text-sm font-semibold bg-red-600 hover:bg-red-500 text-white disabled:opacity-50">
                        {busy === a.id && <Loader2 className="w-4 h-4 animate-spin" />} Si, banear
                      </button>
                      <button onClick={() => setConfirm(null)} className="px-3 py-2 rounded-lg text-sm bg-slate-700/60 hover:bg-slate-600/60 text-slate-200">Cancelar</button>
                    </div>
                  ) : (
                    <button onClick={() => setConfirm(a.id)} className="flex items-center gap-1.5 px-3 py-2 rounded-lg text-sm border border-red-500/40 bg-red-500/10 hover:bg-red-500/20 text-red-300">
                      <Ban className="w-4 h-4" /> Banear
                    </button>
                  )}
                </div>
              ))}
            </div>
            {!!g.ip_list?.length && <p className="px-4 py-2 text-xs text-slate-500 break-all border-t border-slate-700/40">IP: {g.ip_list.join(' · ')}{g.ips > g.ip_list.length ? ` · y ${g.ips - g.ip_list.length} mas` : ''}</p>}
          </div>
        );
      })}
      {list.length > shown && <button onClick={() => setShown(s => s + 20)} className="w-full py-2.5 rounded-lg bg-slate-700/50 hover:bg-slate-600/50 text-sm text-slate-200">Ver mas ({list.length - shown})</button>}
    </div>
  );
}
