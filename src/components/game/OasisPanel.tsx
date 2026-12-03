import { useCallback, useEffect, useMemo, useState } from 'react';
import { Swords, Flag, Loader2 } from 'lucide-react';
import { supabase } from '../../lib/supabase';
import { useGameStore } from '../../store/gameStore';
import { useI18n, translateShipName } from '../../lib/i18n';
import { formatTimeRemaining } from '../../lib/utils';

export interface OasisAnimal {
  code: string;
  name: string;
  qty: number;
  attack: number;
  shield: number;
  hp: number;
}

export interface SystemOasis {
  id: string;
  slot: number;
  type: string;
  bonus_metal: number;
  bonus_crystal: number;
  bonus_deuterium: number;
  animals: OasisAnimal[];
  owner_username: string | null;
  owner_planet_name: string | null;
  is_mine: boolean;
}

interface OasisStatus {
  hero_level: number;
  hero_hp: number | null;
  hero_hp_max: number | null;
  hero_busy_reason: string | null;
  max_slots: number;
  owned: { id: string }[];
  raids: { id: string; oasis_id: string; galaxy: number; system: number; status: string; arrive_at: string; return_at: string; with_hero: boolean }[];
}

const ANIMAL_EMOJI: Record<string, string> = {
  rat: '🐀', spider: '🕷️', snake: '🐍', bat: '🦇', boar: '🐗',
  wolf: '🐺', bear: '🐻', crocodile: '🐊', tiger: '🐅', elephant: '🐘',
};

const NOT_FOR_OASIS = ['espionage_probe', 'solar_satellite', 'colony_ship', 'occupation_ship'];

export function useOasisBonusLabel() {
  const { t } = useI18n();
  return useCallback((o: Pick<SystemOasis, 'bonus_metal' | 'bonus_crystal' | 'bonus_deuterium'>) => [
    o.bonus_metal > 0 ? `+${o.bonus_metal}% ${t.resources.metal}` : null,
    o.bonus_crystal > 0 ? `+${o.bonus_crystal}% ${t.resources.crystal}` : null,
    o.bonus_deuterium > 0 ? `+${o.bonus_deuterium}% ${t.resources.deuterium}` : null,
  ].filter(Boolean).join(' · '), [t]);
}

interface OasisPanelProps {
  oasis: SystemOasis;
  galaxy: number;
  system: number;
  onChanged: () => void;
}

export function OasisPanel({ oasis, galaxy, system, onChanged }: OasisPanelProps) {
  const { t } = useI18n();
  const bonusLabel = useOasisBonusLabel();
  const { currentPlanet, ships, fetchShips } = useGameStore();
  const [status, setStatus] = useState<OasisStatus | null>(null);
  const [amounts, setAmounts] = useState<Record<number, string>>({});
  const [withHero, setWithHero] = useState(false);
  const [busy, setBusy] = useState(false);
  const [feedback, setFeedback] = useState<{ ok: boolean; text: string } | null>(null);
  const [, setTick] = useState(0);

  const loadStatus = useCallback(async () => {
    const { data } = await supabase.rpc('get_my_oasis_status');
    if (data?.success) setStatus(data as OasisStatus);
  }, []);

  useEffect(() => { loadStatus(); }, [loadStatus, oasis.id]);
  useEffect(() => { setAmounts({}); setFeedback(null); setWithHero(false); }, [oasis.id, currentPlanet?.id]);
  useEffect(() => {
    if (!status?.raids.length) return;
    const id = setInterval(() => setTick((n) => n + 1), 1000);
    return () => clearInterval(id);
  }, [status?.raids.length]);

  const troops = useMemo(() => ships.filter((s) => {
    const st = s.ship_type;
    return st && s.quantity > 0 && st.weapon_power > 0 && st.base_speed > 0 && !NOT_FOR_OASIS.includes(st.code);
  }), [ships]);

  const inRange = !!currentPlanet && currentPlanet.planet_type === 'planet'
    && currentPlanet.galaxy === galaxy && Math.abs(currentPlanet.solar_system - system) <= 3;
  const owned = !!oasis.owner_username;
  const slotsUsed = status?.owned.length ?? 0;
  const maxSlots = status?.max_slots ?? 0;
  const myRaids = status?.raids.filter((r) => r.oasis_id === oasis.id) ?? [];
  const heroReady = !!status && !status.hero_busy_reason;

  const send = async () => {
    if (!currentPlanet) return;
    const payload: Record<string, number> = {};
    troops.forEach((s) => {
      const n = Math.min(Math.max(0, Math.floor(Number(amounts[s.ship_type_id]) || 0)), s.quantity);
      if (n > 0) payload[String(s.ship_type_id)] = n;
    });
    if (Object.keys(payload).length === 0 && !withHero) {
      setFeedback({ ok: false, text: 'Selecciona las tropas que vas a enviar.' });
      return;
    }
    setBusy(true);
    setFeedback(null);
    const { data, error } = await supabase.rpc('send_oasis_raid', { p_oasis_id: oasis.id, p_planet_id: currentPlanet.id, p_ships: payload, p_with_hero: withHero && heroReady });
    setBusy(false);
    if (error || !data?.success) {
      setFeedback({ ok: false, text: error?.message || data?.error || 'No se pudo enviar' });
      return;
    }
    setAmounts({});
    setWithHero(false);
    setFeedback({ ok: true, text: `Tropas en marcha. Llegan en ${formatTimeRemaining(data.arrive_at)}. Recibirás un informe.` });
    fetchShips(currentPlanet.id);
    loadStatus();
  };

  const abandon = async () => {
    if (!window.confirm('¿Abandonar este oasis? Perderás su bonus de producción.')) return;
    setBusy(true);
    const { data, error } = await supabase.rpc('abandon_oasis', { p_oasis_id: oasis.id });
    setBusy(false);
    if (error || !data?.success) {
      setFeedback({ ok: false, text: error?.message || data?.error || 'No se pudo abandonar' });
      return;
    }
    loadStatus();
    onChanged();
  };

  const btn = 'flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg text-xs font-bold text-white shadow-[0_2px_0_rgba(0,0,0,0.35)] transition-all hover:-translate-y-0.5 active:translate-y-0 disabled:opacity-40 disabled:cursor-not-allowed disabled:hover:translate-y-0';

  return (
    <div className="rounded-2xl border-2 border-[#8a6a3c] bg-gradient-to-b from-[#f6ecd0] to-[#e7d4a6] text-[#3b2510] shadow-[0_18px_40px_-12px_rgba(0,0,0,0.7)] overflow-hidden">
      <div className="flex items-center gap-3 px-4 py-3 border-b-2 border-[#8a6a3c]/50 bg-gradient-to-r from-[#7db4dc]/70 to-transparent">
        <div className="w-12 h-12 shrink-0 rounded-xl flex items-center justify-center text-2xl bg-[#fff8e1] border-2 border-[#2f6b8f] shadow-inner">🌴</div>
        <div className="min-w-0">
          <p className="font-serif font-bold text-lg leading-tight">Oasis</p>
          <p className="text-xs text-[#6b4f2a]">Territorio [{galaxy}:{system}] · {bonusLabel(oasis)}</p>
        </div>
      </div>

      <div className="p-4 space-y-3 text-sm">
        <p>
          <span className="text-[#6b4f2a]">Dueño:</span>{' '}
          <b>{owned ? `${oasis.owner_username}${oasis.owner_planet_name ? ` (${oasis.owner_planet_name})` : ''}` : 'Salvaje, sin dueño'}</b>
        </p>

        {!owned && (
          oasis.animals.length > 0 ? (
            <div className="rounded-lg border border-[#8a6a3c]/40 bg-[#fff8e1]/60 p-2">
              <p className="text-xs font-bold mb-1">Animales que lo protegen</p>
              <div className="grid grid-cols-2 gap-1 text-xs">
                {oasis.animals.map((a) => (
                  <span key={a.code} title={`Ataque ${a.attack} · Escudo ${a.shield} · Vida ${a.hp}`}>
                    {ANIMAL_EMOJI[a.code] || '🐾'} {a.name}: <b>{a.qty.toLocaleString()}</b>
                  </span>
                ))}
              </div>
            </div>
          ) : (
            <p className="text-xs font-semibold text-green-800">Sin animales: listo para conquistar.</p>
          )
        )}

        <div className="rounded-lg bg-[#3b2510]/10 px-3 py-2 text-xs space-y-0.5">
          <p>Tu héroe: nivel <b>{status?.hero_level ?? '…'}</b>{status?.hero_hp_max ? <> · vida <b>{status.hero_hp ?? 0}/{status.hero_hp_max}</b></> : null} · Oasis: <b>{slotsUsed}/{maxSlots}</b></p>
          <p className="text-[#6b4f2a]">Para conquistar, tu héroe debe ir en el ataque y sobrevivir. Nivel 10 = 1 oasis · 15 = 2 · 20 = 3. La ciudad debe estar a 3 territorios o menos.</p>
        </div>

        {oasis.is_mine && (
          <button onClick={abandon} disabled={busy} className={`${btn} w-full py-2.5 text-sm bg-stone-600 hover:bg-stone-500`}>
            <Flag className="w-4 h-4" /> Abandonar oasis
          </button>
        )}

        {!owned && (
          !inRange ? (
            <p className="text-xs text-red-800 font-semibold">Selecciona una ciudad de esta provincia a 3 territorios o menos para atacar este oasis.</p>
          ) : troops.length === 0 && !heroReady ? (
            <p className="text-xs text-red-800 font-semibold">No tienes tropas de combate en esta ciudad.</p>
          ) : (
            <div className="space-y-2">
              <p className="text-xs font-bold">Enviar tropas desde {currentPlanet?.name}</p>
              <label className={`flex items-center gap-2 text-xs rounded-lg border px-2 py-1.5 ${heroReady ? 'border-[#8a6a3c] bg-[#fff8e1] cursor-pointer' : 'border-stone-400 bg-stone-200/60 opacity-70'}`}>
                <input type="checkbox" checked={withHero && heroReady} disabled={!heroReady} onChange={(e) => setWithHero(e.target.checked)} />
                <span className="flex-1">🦅 Enviar héroe <span className="text-[#6b4f2a]">(pelea, gana experiencia y es necesario para conquistar)</span></span>
              </label>
              {status?.hero_busy_reason && <p className="text-[11px] text-red-800">{status.hero_busy_reason}</p>}
              <div className="space-y-1 max-h-48 overflow-y-auto pr-1">
                {troops.map((s) => (
                  <div key={s.ship_type_id} className="flex items-center gap-2 text-xs">
                    <span className="flex-1 truncate">{translateShipName(t, s.ship_type!.code, s.ship_type!.name)} <span className="text-[#6b4f2a]">({s.quantity.toLocaleString()})</span></span>
                    <input
                      type="number"
                      min={0}
                      max={s.quantity}
                      value={amounts[s.ship_type_id] ?? ''}
                      onChange={(e) => setAmounts((a) => ({ ...a, [s.ship_type_id]: e.target.value }))}
                      className="w-20 px-2 py-1 rounded border border-[#8a6a3c] bg-[#fff8e1] text-right"
                    />
                    <button
                      type="button"
                      onClick={() => setAmounts((a) => ({ ...a, [s.ship_type_id]: String(s.quantity) }))}
                      className="px-1.5 py-1 rounded bg-[#8a6a3c]/30 hover:bg-[#8a6a3c]/50 font-bold"
                    >
                      Todas
                    </button>
                  </div>
                ))}
              </div>
              <button onClick={send} disabled={busy} className={`${btn} w-full py-2.5 text-sm bg-red-800 hover:bg-red-700`}>
                {busy ? <Loader2 className="w-4 h-4 animate-spin" /> : <Swords className="w-4 h-4" />} Atacar oasis
              </button>
            </div>
          )
        )}

        {feedback && (
          <p className={`text-xs font-semibold ${feedback.ok ? 'text-green-800' : 'text-red-800'}`}>{feedback.text}</p>
        )}

        {myRaids.length > 0 && (
          <div className="text-xs space-y-1 border-t border-[#8a6a3c]/40 pt-2">
            {myRaids.map((r) => (
              <p key={r.id}>
                {r.status === 'outbound'
                  ? `⚔️ Tus tropas${r.with_hero ? ' y tu héroe' : ''} llegan en ${formatTimeRemaining(r.arrive_at)}`
                  : `↩️ Tus tropas${r.with_hero ? ' y tu héroe' : ''} regresan en ${formatTimeRemaining(r.return_at)}`}
              </p>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
