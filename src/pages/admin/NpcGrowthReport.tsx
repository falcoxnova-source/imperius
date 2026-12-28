import { useCallback, useEffect, useState } from 'react';
import { RefreshCw, TrendingUp } from 'lucide-react';
import { supabase } from '../../lib/supabase';

/**
 * [NPCECO1] Informe de crecimiento del cerebro: cuánto crece cada cuenta, qué la frena y qué aprendió.
 * Datos: admin_npc_ai_growth() (solo administrador). El cerebro mide cada cuenta una vez al día.
 */

type Account = {
  user_id: string; username: string; kind: string; points: number; strategy: string; brake: string | null;
  days: number; day_pct: number | null; avg_pct: number | null; prod_week_pct: number | null;
};
type Strategy = { bucket: number; strategy: string; n: number; avg_pct: number | null };

const NAMES: Record<string, string> = {
  equilibrada: 'Equilibrada', minas: 'Minas primero', colonias: 'Colonias primero', ciencia: 'Ciencia primero',
};
const BUCKETS: Record<number, string> = {
  2: 'Menos de 1.000 puntos', 3: '1.000 a 10.000', 4: '10.000 a 100.000', 5: '100.000 a 1 millón', 6: 'Más de 1 millón',
};

const pct = (n: number | null) => (n == null ? '—' : `${n > 0 ? '+' : ''}${n.toLocaleString(undefined, { maximumFractionDigits: 2 })} %`);
const color = (n: number | null) => (n == null ? 'text-slate-500' : n > 0.3 ? 'text-emerald-400' : n < 0 ? 'text-red-400' : 'text-amber-400');

export function NpcGrowthReport() {
  const [accounts, setAccounts] = useState<Account[]>([]);
  const [strategies, setStrategies] = useState<Strategy[]>([]);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);

  const load = useCallback(async () => {
    setLoading(true);
    const { data, error: err } = await supabase.rpc('admin_npc_ai_growth');
    setError(err ? err.message : '');
    if (!err) {
      setAccounts(data?.accounts || []);
      setStrategies(data?.strategies || []);
    }
    setLoading(false);
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  const buckets = [...new Set(strategies.map((s) => s.bucket))].sort((a, b) => a - b);

  return (
    <div className="p-4 bg-slate-900/50 rounded-lg border border-emerald-500/30 space-y-4">
      <div className="flex items-center justify-between flex-wrap gap-3">
        <div>
          <h3 className="text-sm font-semibold text-emerald-200 flex items-center gap-2"><TrendingUp className="w-4 h-4" /> Crecimiento y aprendizaje</h3>
          <p className="text-[11px] text-slate-400 max-w-2xl">
            El cerebro mide cada cuenta una vez al día. Cada 3 días elige la estrategia que mejor funciona en cuentas de su tamaño, y lo que aprende una les sirve a las demás.
          </p>
        </div>
        <button onClick={() => void load()} className="flex items-center gap-1.5 px-3 py-1.5 bg-slate-700 hover:bg-slate-600 rounded text-xs text-white">
          <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} /> Actualizar
        </button>
      </div>

      {error && <p className="text-sm text-red-300">{error}</p>}

      <div className="overflow-x-auto max-h-[420px] overflow-y-auto">
        <table className="w-full text-xs">
          <thead className="text-slate-400 text-left">
            <tr>
              <th className="py-1 pr-3">Cuenta</th><th className="pr-3">Puntos</th><th className="pr-3">Último día</th>
              <th className="pr-3">Media diaria</th><th className="pr-3">Producción (7 días)</th><th className="pr-3">Qué la frena</th><th>Estrategia</th>
            </tr>
          </thead>
          <tbody>
            {accounts.map((a) => (
              <tr key={a.user_id} className="border-t border-slate-800">
                <td className="py-1.5 pr-3 text-white whitespace-nowrap">{a.username} <span className="text-slate-500">{a.kind === 'npc' ? 'NPC' : 'Pro+'}</span></td>
                <td className="pr-3 text-slate-300">{a.points.toLocaleString()}</td>
                <td className={`pr-3 whitespace-nowrap ${color(a.day_pct)}`}>{a.days ? pct(a.day_pct) : 'Midiendo'}</td>
                <td className={`pr-3 whitespace-nowrap ${color(a.avg_pct)}`}>{pct(a.avg_pct)}</td>
                <td className={`pr-3 whitespace-nowrap ${color(a.prod_week_pct)}`}>{pct(a.prod_week_pct)}</td>
                <td className="pr-3 text-slate-300 whitespace-nowrap">{a.brake || '—'}</td>
                <td className="text-slate-300 whitespace-nowrap">{NAMES[a.strategy] ?? a.strategy}</td>
              </tr>
            ))}
          </tbody>
        </table>
        {!loading && !error && accounts.length === 0 && <p className="text-slate-500 text-sm py-2">No hay cuentas activas.</p>}
      </div>

      <div>
        <h4 className="text-xs font-semibold text-slate-300 mb-2">Lo que ha aprendido (crecimiento medio por día)</h4>
        {buckets.length === 0 ? (
          <p className="text-xs text-slate-500">Todavía no hay datos: la primera medición llega a las 24 horas.</p>
        ) : (
          <div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
            {buckets.map((b) => (
              <div key={b} className="p-2 bg-slate-800/50 rounded text-xs">
                <div className="text-slate-400 mb-1">{BUCKETS[b] ?? b}</div>
                {strategies.filter((s) => s.bucket === b).map((s) => (
                  <div key={s.strategy} className="flex justify-between gap-2">
                    <span className="text-slate-200">{NAMES[s.strategy] ?? s.strategy}</span>
                    <span className={color(s.avg_pct)}>{pct(s.avg_pct)} <span className="text-slate-500">({Math.round(s.n)} días)</span></span>
                  </div>
                ))}
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
