import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { ChevronRight, Clock, Ticket } from 'lucide-react';
import { supabase } from '../../lib/supabase';
import { GOD_IMAGES } from '../../lib/gods';

export interface RafflePrize {
  position: number;
  prize_type: string;
  quantity: number;
  label: string;
  image?: string | null;
  ref_code?: string | null;
}

export interface ActiveRaffle {
  id: string;
  title: string;
  description: string | null;
  image_url: string | null;
  ticket_price: number;
  max_tickets_per_user: number;
  max_tickets_total: number;
  closes_at: string;
  total_tickets: number;
  participants: number;
  prizes: RafflePrize[];
  my_tickets: number[];
}

export interface RaffleWinnerRow {
  position: number;
  username: string;
  ticket_number: number;
  label: string;
}

export interface ActiveRaffleResponse {
  active: boolean;
  balance: number;
  raffle: ActiveRaffle | null;
  last_raffle: { title: string; drawn_at: string; winners: RaffleWinnerRow[] } | null;
}

export async function fetchActiveRaffle(): Promise<ActiveRaffleResponse | null> {
  const { data, error } = await supabase.rpc('get_active_raffle');
  if (error) return null;
  return data as ActiveRaffleResponse;
}

/** Cuenta atras formateada (Xd Xh Xm Xs). */
export function formatCountdown(target: string): string {
  const ms = new Date(target).getTime() - Date.now();
  if (ms <= 0) return 'Cerrando...';
  const s = Math.floor(ms / 1000);
  const d = Math.floor(s / 86400);
  const h = Math.floor((s % 86400) / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = s % 60;
  if (d > 0) return `${d}d ${h}h ${m}m`;
  if (h > 0) return `${h}h ${m}m ${sec}s`;
  return `${m}m ${sec}s`;
}

// Premios que no tienen foto propia en el juego (mismos iconos que la página de rifas)
const PRIZE_EMOJI: Record<string, string> = {
  ship: '⚔️',
  supply_box: '📦',
  blueprint: '📜',
  officer: '🏛️',
  vip: '👑',
  tung: '🪙',
  dark_matter: '🌑',
};

/** Tira compacta (una sola fila) con la foto del premio. */
export function RaffleStrip({ raffle, es = true, onOpen }: { raffle: ActiveRaffle; es?: boolean; onOpen?: () => void }) {
  const main = raffle.prizes[0];
  const imageOf = (p: RafflePrize) => p.image || (p.prize_type === 'officer' && GOD_IMAGES[p.ref_code || '']) || null;
  const image = raffle.image_url || raffle.prizes.map(imageOf).find(Boolean) || null;
  const mine = raffle.my_tickets.length;

  return (
    <button
      type="button"
      onClick={onOpen}
      className="group relative block w-full min-w-0 overflow-hidden rounded-xl border border-amber-400/50 bg-gradient-to-r from-amber-500/20 via-orange-950/40 to-[#071228]/80 px-2.5 py-2 sm:px-3 text-left shadow-[0_0_18px_rgba(251,191,36,0.18)] hover:border-amber-300/80 hover:shadow-[0_0_24px_rgba(251,191,36,0.35)] transition-all"
    >
      <span className="pointer-events-none absolute inset-y-0 -left-1/3 w-1/3 skew-x-[-20deg] bg-gradient-to-r from-transparent via-white/10 to-transparent opacity-0 group-hover:opacity-100 group-hover:translate-x-[400%] transition-all duration-1000" />
      <div className="relative flex items-center gap-2.5 sm:gap-3 min-w-0">
        <div className="relative flex-shrink-0 w-12 h-12 sm:w-14 sm:h-14">
          <div className="absolute inset-0 rounded-lg bg-amber-400/30 blur-md animate-pulse" style={{ animationDuration: '2.5s' }} />
          {image ? (
            <img src={image} loading="lazy" decoding="async" alt={main?.label || raffle.title} className="relative w-full h-full rounded-lg object-cover object-top border border-amber-300/50" draggable={false} />
          ) : (
            <div className="relative w-full h-full rounded-lg border border-amber-300/50 bg-gradient-to-br from-amber-600/60 to-orange-800/60 flex items-center justify-center text-2xl">
              {PRIZE_EMOJI[main?.prize_type || ''] || '🎁'}
            </div>
          )}
        </div>

        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-2 min-w-0">
            <span className="flex-shrink-0 px-1.5 py-px rounded-full bg-red-500/25 border border-red-400/50 text-[9px] sm:text-[10px] font-bold text-red-200 uppercase tracking-wider">
              🎟️ {es ? 'Rifa abierta' : 'Raffle open'}
            </span>
            <span className="flex items-center gap-1 text-[10px] sm:text-[11px] text-amber-200/90 whitespace-nowrap font-mono">
              <Clock className="w-3 h-3" /> {formatCountdown(raffle.closes_at)}
            </span>
          </div>
          <p className="font-orbitron text-xs sm:text-sm text-white truncate mt-0.5">{raffle.title}</p>
          <p className="flex items-center gap-1 text-[10px] sm:text-[11px] text-amber-300 truncate">
            <Ticket className="w-3 h-3 flex-shrink-0" />
            <span className="truncate">
              {Number(raffle.ticket_price).toLocaleString()} TUNG / ticket
              {raffle.prizes.length > 1 && ` · ${raffle.prizes.length} ${es ? 'premios' : 'prizes'}`}
              {mine > 0 && ` · ${es ? 'tienes' : 'you have'} ${mine}`}
            </span>
          </p>
        </div>

        <span className="flex-shrink-0 inline-flex items-center gap-0.5 rounded-lg bg-gradient-to-r from-amber-400 to-orange-500 px-2 sm:px-3 py-1.5 text-[11px] sm:text-xs font-bold text-slate-900 whitespace-nowrap">
          {es ? 'Participar' : 'Join'}
          <ChevronRight className="w-3.5 h-3.5 hidden sm:block" />
        </span>
      </div>
    </button>
  );
}

/**
 * [IASUP1] Rifa activa en el Inicio. Si no hay ninguna abierta no muestra nada
 * y no ocupa espacio.
 */
export function RaffleBanner({ es = true }: { es?: boolean }) {
  const navigate = useNavigate();
  const [raffle, setRaffle] = useState<ActiveRaffle | null>(null);
  const [, setTick] = useState(0);

  useEffect(() => {
    let alive = true;
    const load = async () => {
      const res = await fetchActiveRaffle();
      if (!alive || !res) return; // fallo de red: se queda como estaba
      setRaffle(res.active && res.raffle ? res.raffle : null);
    };
    load();
    const interval = setInterval(() => { if (!document.hidden) load(); }, 60000);
    return () => {
      alive = false;
      clearInterval(interval);
    };
  }, []);

  useEffect(() => {
    if (!raffle) return;
    const t = setInterval(() => setTick((v) => v + 1), 1000);
    return () => clearInterval(t);
  }, [raffle]);

  if (!raffle || new Date(raffle.closes_at).getTime() <= Date.now()) return null;
  return <RaffleStrip raffle={raffle} es={es} onOpen={() => navigate('/game/raffle')} />;
}
