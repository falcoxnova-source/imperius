import { useEffect, useState } from 'react';
import { Megaphone, X } from 'lucide-react';
import { supabase } from '../../lib/supabase';

type Staff = { user_id: string; username: string; is_banned: boolean; has_2fa: boolean };

/** [COMERCIAL1] Admin: elegir quién es comercial (crea rifas y envía comunicados, nada más). */
export function CommercialStaffPanel() {
  const [items, setItems] = useState<Staff[]>([]);
  const [name, setName] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState<{ ok: boolean; text: string } | null>(null);

  const load = async () => {
    const { data, error } = await supabase.rpc('admin_list_commercial_staff');
    if (error || !data?.success) setMsg({ ok: false, text: error?.message || data?.error || 'Error' });
    else setItems(data.items || []);
  };
  useEffect(() => { void load(); }, []);

  const change = async (username: string, enabled: boolean) => {
    const u = username.trim();
    if (!u || busy) return;
    if (!window.confirm(enabled ? `¿Hacer comercial a ${u}?\n\nPodrá crear rifas y enviar comunicados a todos los jugadores.` : `¿Quitar el rol de comercial a ${u}?`)) return;
    setBusy(true);
    const { data, error } = await supabase.rpc('admin_set_commercial', { p_username: u, p_enabled: enabled });
    if (error || !data?.success) setMsg({ ok: false, text: error?.message || data?.error || 'Error' });
    else {
      setMsg({ ok: true, text: enabled ? `${data.username} ya es comercial. Al recargar el juego verá "Comercial" en su menú.` : `${data.username} ya no es comercial.` });
      setName('');
    }
    setBusy(false);
    void load();
  };

  return (
    <div className="bg-slate-800/50 border border-slate-700/50 rounded-lg p-6 max-w-2xl">
      <div className="flex items-center gap-3">
        <Megaphone className="w-6 h-6 text-orange-400 shrink-0" />
        <h2 className="text-xl font-semibold text-white">Comerciales</h2>
      </div>
      <p className="mt-2 text-sm text-slate-400">
        Solo pueden <b className="text-slate-200">enviar comunicados</b> y <b className="text-slate-200">crear rifas</b> (sin premios en TUNG). No ven nada más del panel.
      </p>
      <form onSubmit={(e) => { e.preventDefault(); void change(name, true); }} className="flex gap-2 mt-4">
        <input value={name} onChange={(e) => setName(e.target.value)} placeholder="Nombre exacto del usuario"
          className="flex-1 min-w-0 h-11 px-3 rounded-lg bg-slate-900 border border-slate-600 text-white text-sm" />
        <button type="submit" disabled={busy || !name.trim()} className="h-11 px-4 rounded-lg bg-orange-600 hover:bg-orange-500 text-white font-semibold text-sm disabled:opacity-50">Hacer comercial</button>
      </form>
      {msg && <p className={`mt-2 text-sm ${msg.ok ? 'text-emerald-300' : 'text-red-300'}`}>{msg.text}</p>}
      <div className="space-y-2 mt-4">
        {items.length === 0 && <p className="text-sm text-slate-400">Todavía no hay comerciales.</p>}
        {items.map((a) => (
          <div key={a.user_id} className="flex items-center justify-between gap-3 rounded-lg border border-slate-600/60 bg-slate-900/40 px-3 py-2">
            <div className="min-w-0">
              <div className="text-white text-sm truncate">{a.username}{a.is_banned && <span className="text-red-300"> · baneado (sin permiso)</span>}</div>
              {!a.has_2fa && <div className="text-xs text-yellow-300">Sin verificación en 2 pasos: pídele que la active en Ajustes.</div>}
            </div>
            <button type="button" disabled={busy} onClick={() => void change(a.username, false)} className="h-9 px-3 shrink-0 rounded-lg border border-red-500/40 text-red-200 text-xs flex items-center gap-1 disabled:opacity-50">
              <X className="w-3.5 h-3.5" /> Quitar
            </button>
          </div>
        ))}
      </div>
    </div>
  );
}
