import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { AlertCircle, Coins, Gauge, Heart, Loader2, Shield, ShoppingCart, Star, Store, Sword, Swords, Tag, Trophy, Zap } from 'lucide-react';
import { supabase } from '../../lib/supabase';
import { useAuthStore } from '../../store/authStore';
import { formatNumber } from '../../lib/utils';
import { FallbackImg, Laurel } from '../ui/RomanOrnaments';

// [HEROBUY1] Reclutar, vender y mostrar al Héroe Imperial. Precios, dueño y comisiones los decide el servidor.
export const HERO_IMAGE = encodeURI('/Imagenes/Heroe imerial/ui_heroe_imperial.webp');
const HERO_SRCS = ['/Imagenes/Heroe imerial/ui_heroe_imperial.webp', '/Imagenes/Heroe imerial/heroe imperial.webp'];

export interface HeroOffer { locked: true; price_usd: number | null; price_tung: number | null; balance: number; market_offers: number }
export interface HeroCardData { level: number; hp_max: number; attack: number; defense: number; shield: number; speed: number; free: number; points: number }

const STATS = [
  { key: 'attack', label: 'Ataque', icon: Sword, color: 'text-red-400' },
  { key: 'defense', label: 'Defensa', icon: Shield, color: 'text-sky-300' },
  { key: 'shield', label: 'Escudo', icon: Zap, color: 'text-amber-300' },
  { key: 'speed', label: 'Velocidad', icon: Gauge, color: 'text-emerald-300' },
] as const;

/** Nivel y atributos de un héroe en venta. */
export function HeroStatsRow({ hero }: { hero: HeroCardData }) {
  return (
    <div className="space-y-1.5">
      <div className="flex items-center justify-between gap-2 text-[11px]">
        <span className="font-cinzel font-bold text-[#f6e2a8] flex items-center gap-1"><Star className="w-3 h-3 fill-[#f6c945] text-[#f6c945]" /> Nivel {hero.level}</span>
        <span className="text-[#e2b865] flex items-center gap-1"><Trophy className="w-3 h-3" /> +{formatNumber(hero.points)} pts</span>
        <span className="text-gray-300 flex items-center gap-1"><Heart className="w-3 h-3 text-red-400" /> {hero.hp_max}</span>
      </div>
      <div className="grid grid-cols-4 gap-1">
        {STATS.map((s) => (
          <div key={s.key} title={s.label} className="rounded border border-[#8a6a32]/40 bg-black/40 py-1 flex flex-col items-center">
            <s.icon className={`w-3.5 h-3.5 ${s.color}`} />
            <span className="text-[11px] font-bold text-[#f3dfae] leading-tight">{hero[s.key]}</span>
          </div>
        ))}
      </div>
      {hero.free > 0 && <p className="text-[10px] text-emerald-300">+{hero.free} puntos de atributo por repartir</p>}
    </div>
  );
}

/** Pantalla de reclutamiento para quien aún no tiene héroe. */
export function HeroRecruit({ offer, onBought }: { offer: HeroOffer; onBought: () => void }) {
  const refreshProfile = useAuthStore((s) => s.refreshProfile);
  const [buying, setBuying] = useState(false);
  const [confirm, setConfirm] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const cost = offer.price_tung;
  const enough = cost != null && offer.balance >= cost;

  const buy = async () => {
    if (!confirm) { setConfirm(true); return; }
    setBuying(true);
    setError(null);
    const { data, error: err } = await supabase.rpc('buy_hero');
    setBuying(false);
    setConfirm(false);
    if (err || !data?.success) { setError(err?.message || data?.error || 'No se pudo reclutar al Héroe'); return; }
    refreshProfile();
    onBought();
  };

  const perks = [
    { icon: Swords, title: 'Lucha contigo', text: 'Acompaña a tus tropas al ataque y defiende tu ciudad.' },
    { icon: Star, title: 'Sube de nivel', text: 'Gana experiencia y reparte atributos a tu manera.' },
    { icon: Trophy, title: 'Suma puntos', text: 'Su nivel y sus atributos cuentan en tu clasificación.' },
    { icon: Tag, title: 'Se puede vender', text: 'Hazlo fuerte y véndelo en el mercado al precio que quieras.' },
  ];

  return (
    <div className="max-w-6xl mx-auto">
      <div className="card-glass relative overflow-hidden !p-0">
        <div className="grid lg:grid-cols-2">
          <div className="relative min-h-[300px] sm:min-h-[400px] lg:min-h-[520px] overflow-hidden">
            <FallbackImg srcs={['/Imagenes/Nueva UI/ui_panorama.webp']} className="absolute inset-0 w-full h-full object-cover object-[35%_50%] scale-105" />
            <div className="absolute inset-0 bg-[radial-gradient(ellipse_at_50%_50%,rgba(255,190,90,0.35)_0%,rgba(0,0,0,0)_60%),linear-gradient(180deg,rgba(8,6,4,0.25)_0%,rgba(8,6,4,0)_40%,rgba(8,6,4,0.9)_100%)] pointer-events-none" />
            <div className="hidden lg:block absolute inset-y-0 right-0 w-24 bg-gradient-to-r from-transparent to-[#0e0a06] pointer-events-none" />
            <FallbackImg srcs={HERO_SRCS} alt="Héroe Imperial" className="absolute bottom-0 left-1/2 -translate-x-1/2 h-[96%] w-auto max-w-none object-contain drop-shadow-[0_12px_28px_rgba(0,0,0,0.85)] select-none" />
          </div>

          <div className="relative p-4 sm:p-6 flex flex-col justify-center gap-4 bg-[linear-gradient(180deg,rgba(20,14,9,0.96),rgba(10,7,5,0.98))]">
            <div className="hero-plaque !py-2"><h2 className="hero-plaque-text !text-lg sm:!text-2xl">Héroe Imperial</h2></div>
            <p className="text-center text-sm text-[#e9d6a6]/85">Un campeón de Roma espera tus órdenes. Reclútalo una sola vez y será tuyo.</p>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
              {perks.map((p) => (
                <div key={p.title} className="flex items-start gap-2.5 rounded-md border border-[#8a6a32]/40 bg-black/35 p-2.5">
                  <span className="rm-icon-sq w-8 h-8 flex-shrink-0"><p.icon className="w-4 h-4" /></span>
                  <div className="min-w-0">
                    <p className="font-cinzel text-xs font-bold text-[#f6e2a8]">{p.title}</p>
                    <p className="text-[11px] leading-snug text-[#e9d6a6]/70">{p.text}</p>
                  </div>
                </div>
              ))}
            </div>

            <div className="relative mx-auto w-full max-w-sm rounded-lg border border-[#d6aa55]/60 bg-gradient-to-b from-[#3a2a16]/70 to-black/50 px-4 py-3 text-center shadow-[0_0_28px_rgba(214,170,85,0.25)]">
              <Laurel className="absolute left-1/2 -translate-x-1/2 -top-2 w-28 h-28 opacity-15 pointer-events-none" />
              <p className="font-cinzel text-[10px] uppercase tracking-[0.25em] text-[#d6aa55]">Precio</p>
              <p className="font-cinzel text-2xl sm:text-3xl font-black text-[#f6e2a8] flex items-center justify-center gap-2">
                <Coins className="w-6 h-6 text-[#f6c945]" /> {cost != null ? formatNumber(cost) : '—'} <span className="text-base">TUNG</span>
              </p>
              <p className="text-xs text-emerald-300">≈ {offer.price_usd ?? '—'} USDT · al precio del momento</p>
              <p className={`mt-1 text-[11px] ${enough ? 'text-[#e9d6a6]/60' : 'text-red-400'}`}>Tu saldo: {formatNumber(Math.floor(offer.balance))} TUNG</p>
            </div>

            {error && <p className="flex items-center justify-center gap-1.5 text-sm text-red-400"><AlertCircle className="w-4 h-4 flex-shrink-0" />{error}</p>}
            <div className="flex flex-col sm:flex-row gap-2 justify-center">
              <button onClick={buy} disabled={buying || !enough}
                className="flex items-center justify-center gap-2 rounded-md px-6 py-3 font-cinzel font-bold text-[#1a1208] bg-gradient-to-b from-[#f6e2a8] via-[#d6aa55] to-[#9a7434] shadow-[0_4px_18px_rgba(214,170,85,0.45)] hover:brightness-110 transition disabled:opacity-50 disabled:cursor-not-allowed">
                {buying ? <Loader2 className="w-5 h-5 animate-spin" /> : <Swords className="w-5 h-5" />}
                {confirm && cost != null ? `Confirmar: ${formatNumber(cost)} TUNG` : enough || cost == null ? 'Reclutar Héroe' : 'TUNG insuficiente'}
              </button>
              <Link to="/game/market?type=hero" className="rm-btn flex items-center justify-center gap-2 !py-3">
                <Store className="w-4 h-4" /> Ver en el mercado{offer.market_offers > 0 ? ` (${offer.market_offers})` : ''}
              </Link>
            </div>
            <p className="text-center text-[11px] text-[#e9d6a6]/50">Solo puedes tener un Héroe a la vez.</p>
          </div>
        </div>
      </div>
    </div>
  );
}

interface OwnHero {
  locked?: boolean; level: number; hp_max: number; free_points: number; ranking_points?: number;
  attack_points: number; defense_points: number; shield_points: number; speed_points: number;
  for_sale?: { listing_id: string; price: number } | null;
}

/** Poner en venta al héroe propio (o cancelar la venta). */
export function HeroSellCard({ feePercent, disabled, onChanged }: { feePercent?: number; disabled?: boolean; onChanged?: (msg: string) => void }) {
  const { profile } = useAuthStore();
  const [hero, setHero] = useState<OwnHero | null>(null);
  const [fee, setFee] = useState<number | null>(feePercent ?? null);
  const [price, setPrice] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [tick, setTick] = useState(0);

  useEffect(() => {
    if (!profile?.id) return;
    let alive = true;
    supabase.rpc('get_hero_ship', { p_user_id: profile.id }).then(({ data }) => { if (alive && data) setHero(data as OwnHero); });
    supabase.rpc('get_my_market_fee').then(({ data }) => { if (alive && data?.fee_percent != null) setFee(Number(data.fee_percent)); });
    return () => { alive = false; };
  }, [profile?.id, tick]);

  if (!hero) return <div className="flex justify-center py-8"><Loader2 className="w-6 h-6 animate-spin text-[#e2b865]" /></div>;
  if (hero.locked) {
    return (
      <div className="card-glass p-4 text-center space-y-2">
        <p className="text-sm text-[#f3dfae]">Todavía no tienes Héroe para vender.</p>
        <Link to="/game/hero-ship" className="rm-btn inline-flex items-center gap-2"><Swords className="w-4 h-4" /> Reclutar Héroe</Link>
      </div>
    );
  }

  const value = Number(price);
  const valid = Number.isFinite(value) && value > 0;
  const call = async (fn: string, args: Record<string, unknown>, ok: string) => {
    setBusy(true);
    setError(null);
    const { data, error: err } = await supabase.rpc(fn, args);
    setBusy(false);
    if (err || !data?.success) { setError(err?.message || data?.error || 'No se pudo completar'); return; }
    setPrice('');
    setTick((v) => v + 1);
    onChanged?.(data.message || ok);
  };
  const card: HeroCardData = {
    level: hero.level, hp_max: hero.hp_max, attack: hero.attack_points, defense: hero.defense_points, shield: hero.shield_points, speed: hero.speed_points,
    free: hero.free_points, points: hero.ranking_points ?? 0,
  };

  return (
    <div className="card-glass relative overflow-hidden p-3 sm:p-4">
      <div className="flex flex-col sm:flex-row gap-4">
        <div className="relative w-full sm:w-40 h-40 sm:h-auto sm:min-h-[180px] flex-shrink-0 rounded-lg overflow-hidden border border-[#8a6a32]/60 bg-[radial-gradient(circle_at_50%_40%,#5a4020,#0c0806)]">
          <FallbackImg srcs={HERO_SRCS} alt="Héroe Imperial" className="absolute bottom-0 left-1/2 -translate-x-1/2 h-[96%] w-auto max-w-none object-contain drop-shadow-[0_8px_18px_rgba(0,0,0,0.8)]" />
        </div>
        <div className="flex-1 min-w-0 space-y-3">
          <h3 className="font-cinzel text-base font-bold text-[#f6e2a8] flex items-center gap-2"><Tag className="w-4 h-4 text-[#d6aa55]" /> {hero.for_sale ? 'Tu Héroe está en venta' : 'Vender a tu Héroe'}</h3>
          <HeroStatsRow hero={card} />
          {hero.for_sale ? (
            <>
              <p className="text-sm text-[#e9d6a6]">Precio: <b className="text-[#f6c945]">{formatNumber(hero.for_sale.price)} TUNG</b>. No puedes usarlo hasta que se venda o canceles la venta.</p>
              <button disabled={busy} onClick={() => call('cancel_market_listing', { p_listing_id: hero.for_sale?.listing_id, p_return_planet_id: null }, 'Venta cancelada')}
                className="w-full sm:w-auto px-4 py-2 rounded-lg border border-red-500/40 bg-red-500/15 text-red-300 font-semibold hover:bg-red-500/25 disabled:opacity-50">
                {busy ? <Loader2 className="w-4 h-4 animate-spin mx-auto" /> : 'Cancelar venta'}
              </button>
            </>
          ) : (
            <>
              <div className="flex flex-col sm:flex-row gap-2">
                <div className="relative flex-1">
                  <Coins className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-[#f6c945]" />
                  <input type="number" min={1} value={price} onChange={(e) => setPrice(e.target.value)} placeholder="Tú pones el precio, en TUNG"
                    className="w-full pl-9 pr-3 py-2.5 rounded-lg bg-black/50 border border-[#8a6a32]/60 text-white placeholder-gray-500 focus:border-[#d6aa55] focus:outline-none" />
                </div>
                <button disabled={busy || disabled || !valid} onClick={() => call('create_hero_listing', { p_price: value }, 'Héroe en venta')}
                  className="flex items-center justify-center gap-2 rounded-lg px-5 py-2.5 font-cinzel font-bold text-[#1a1208] bg-gradient-to-b from-[#f6e2a8] via-[#d6aa55] to-[#9a7434] hover:brightness-110 transition disabled:opacity-50 disabled:cursor-not-allowed">
                  {busy ? <Loader2 className="w-4 h-4 animate-spin" /> : <ShoppingCart className="w-4 h-4" />} Poner en venta
                </button>
              </div>
              {valid && fee != null && <p className="text-xs text-emerald-300">Recibirás {formatNumber(Math.floor(value * (1 - fee / 100)))} TUNG (comisión del mercado: {fee}%).</p>}
              <p className="text-[11px] text-[#e9d6a6]/60">Se entrega con su nivel y sus atributos. El equipo que lleve puesto vuelve a tu inventario. Solo puede comprarlo quien no tenga Héroe.</p>
            </>
          )}
          {error && <p className="flex items-start gap-1.5 text-sm text-red-400"><AlertCircle className="w-4 h-4 flex-shrink-0 mt-0.5" />{error}</p>}
        </div>
      </div>
    </div>
  );
}
