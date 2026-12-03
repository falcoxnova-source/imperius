-- [OASIS] Sistema de oasis estilo Travian. Solo anade tablas/funciones nuevas.
-- Unico cambio a logica existente: calculate_planet_resources suma el bonus de oasis (parche aparte).
SET client_encoding = 'UTF8';

CREATE TABLE IF NOT EXISTS public.oasis_animal_types (
  code   text PRIMARY KEY,
  name   text NOT NULL,
  attack integer NOT NULL,
  shield integer NOT NULL,
  hp     integer NOT NULL,
  sort   integer NOT NULL
);

INSERT INTO public.oasis_animal_types (code, name, attack, shield, hp, sort) VALUES
  ('rat',       'Rata',       10,   5,   100,  1),
  ('spider',    'Araña',      20,  10,   200,  2),
  ('snake',     'Serpiente',  40,  20,   400,  3),
  ('bat',       'Murciélago', 60,  30,   600,  4),
  ('boar',      'Jabalí',    100,  50,  1000,  5),
  ('wolf',      'Lobo',      150,  80,  1600,  6),
  ('bear',      'Oso',       250, 120,  2500,  7),
  ('crocodile', 'Cocodrilo', 400, 200,  4000,  8),
  ('tiger',     'Tigre',     600, 300,  6000,  9),
  ('elephant',  'Elefante', 1000, 500, 10000, 10)
ON CONFLICT (code) DO UPDATE SET name = EXCLUDED.name;

-- Nombre romano de cada tropa para los informes
CREATE OR REPLACE FUNCTION public._oasis_unit_name(p_code text, p_name text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_code
    WHEN 'small_cargo' THEN 'Caravana' WHEN 'large_cargo' THEN 'Caravana Grande'
    WHEN 'light_fighter' THEN 'Jinete Ligero' WHEN 'heavy_fighter' THEN 'Arquero Auxiliar'
    WHEN 'cruiser' THEN 'Eques' WHEN 'battleship' THEN 'Legionario Pesado'
    WHEN 'recycler' THEN 'Carroñero' WHEN 'bomber' THEN 'Onagro' WHEN 'destroyer' THEN 'Ariete'
    WHEN 'deathstar' THEN 'Centurión' WHEN 'battlecruiser' THEN 'Pretoriano' WHEN 'nova' THEN 'Tribuno'
    WHEN 'large_frigate' THEN 'Trirreme' WHEN 'destruccion_masiva' THEN 'Legado Imperial'
    WHEN 'mega_recycler' THEN 'Carroñero Mayor' WHEN 'dark_matter_collector' THEN 'Augur de Plutón'
    ELSE p_name END;
$$;

CREATE TABLE IF NOT EXISTS public.oases (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  galaxy           integer NOT NULL,
  solar_system     integer NOT NULL,
  slot             smallint NOT NULL CHECK (slot BETWEEN 1 AND 3),
  oasis_type       text NOT NULL,
  bonus_metal      integer NOT NULL DEFAULT 0,
  bonus_crystal    integer NOT NULL DEFAULT 0,
  bonus_deuterium  integer NOT NULL DEFAULT 0,
  animals          jsonb NOT NULL DEFAULT '{}'::jsonb,
  animals_max      jsonb NOT NULL DEFAULT '{}'::jsonb,
  owner_user_id    uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  owner_planet_id  uuid REFERENCES public.planets(id) ON DELETE SET NULL,
  captured_at      timestamptz,
  last_regen_at    timestamptz NOT NULL DEFAULT now(),
  created_at       timestamptz NOT NULL DEFAULT now(),
  UNIQUE (galaxy, solar_system, slot)
);
CREATE INDEX IF NOT EXISTS oases_owner_planet_idx ON public.oases(owner_planet_id) WHERE owner_planet_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS oases_owner_user_idx ON public.oases(owner_user_id) WHERE owner_user_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.oasis_raids (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  planet_id   uuid NOT NULL REFERENCES public.planets(id) ON DELETE CASCADE,
  oasis_id    uuid NOT NULL REFERENCES public.oases(id) ON DELETE CASCADE,
  ships       jsonb NOT NULL,
  status      text NOT NULL DEFAULT 'outbound' CHECK (status IN ('outbound','returning','done')),
  arrive_at   timestamptz NOT NULL,
  return_at   timestamptz NOT NULL,
  result      jsonb,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS oasis_raids_status_idx ON public.oasis_raids(status, arrive_at, return_at);
CREATE INDEX IF NOT EXISTS oasis_raids_user_idx ON public.oasis_raids(user_id);

-- [OASIS-HERO] como en Travian: el heroe acompana el ataque, pelea, gana XP y es obligatorio para conquistar
ALTER TABLE public.oasis_raids ADD COLUMN IF NOT EXISTS with_hero boolean NOT NULL DEFAULT false;
ALTER TABLE public.oasis_animal_types ADD COLUMN IF NOT EXISTS xp integer NOT NULL DEFAULT 1;
UPDATE public.oasis_animal_types SET xp = CASE code
  WHEN 'boar' THEN 2 WHEN 'wolf' THEN 2 WHEN 'bear' THEN 3 WHEN 'crocodile' THEN 3
  WHEN 'tiger' THEN 3 WHEN 'elephant' THEN 5 ELSE 1 END
WHERE true;

-- El heroe que va a un oasis cuenta como "con un ejercito" hasta que vuelve (o cae)
CREATE OR REPLACE FUNCTION public._hero_in_army(p_user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_hero_ships h
    JOIN public.fleets f ON f.id = h.fleet_id
    WHERE h.user_id = p_user_id AND NOT COALESCE(f.is_completed, false)
  ) OR EXISTS (
    SELECT 1 FROM public.oasis_raids r
    WHERE r.user_id = p_user_id AND r.with_hero AND r.status <> 'done'
      AND COALESCE((r.result->>'hero_alive')::boolean, true)
  );
$$;

-- Solo accesibles via RPC
ALTER TABLE public.oasis_animal_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.oases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.oasis_raids ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.oasis_animal_types, public.oases, public.oasis_raids FROM PUBLIC, anon, authenticated;

-- Huecos de oasis por nivel del heroe (como la mansion del heroe de Travian: 10/15/20)
CREATE OR REPLACE FUNCTION public._oasis_hero_slots(p_user_id uuid)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  SELECT CASE
    WHEN COALESCE(MAX(level), 0) >= 20 THEN 3
    WHEN COALESCE(MAX(level), 0) >= 15 THEN 2
    WHEN COALESCE(MAX(level), 0) >= 10 THEN 1
    ELSE 0 END
  FROM public.user_hero_ships WHERE user_id = p_user_id;
$$;

CREATE OR REPLACE FUNCTION public._oasis_spawn_near(p_galaxy integer, p_system integer, p_count integer)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE
  v_i integer; v_try integer; v_sys integer; v_slot integer; v_r numeric;
  v_type text; v_bm integer; v_bc integer; v_bd integer;
  v_base jsonb; v_animals jsonb; v_rec record; v_made integer := 0;
BEGIN
  FOR v_i IN 1..GREATEST(p_count, 0) LOOP
    v_slot := NULL;
    FOR v_try IN 1..25 LOOP
      v_sys := LEAST(499, GREATEST(1, p_system + floor(random() * 7)::int - 3));
      v_slot := 1 + floor(random() * 3)::int;
      EXIT WHEN NOT EXISTS (SELECT 1 FROM oases WHERE galaxy = p_galaxy AND solar_system = v_sys AND slot = v_slot);
      v_slot := NULL;
    END LOOP;
    CONTINUE WHEN v_slot IS NULL;

    v_r := random();
    v_bm := 0; v_bc := 0; v_bd := 0;
    IF v_r < 0.20 THEN v_type := 'metal25'; v_bm := 25;
    ELSIF v_r < 0.40 THEN v_type := 'crystal25'; v_bc := 25;
    ELSIF v_r < 0.60 THEN v_type := 'deuterium25'; v_bd := 25;
    ELSIF v_r < 0.70 THEN v_type := 'metal25_deuterium25'; v_bm := 25; v_bd := 25;
    ELSIF v_r < 0.80 THEN v_type := 'crystal25_deuterium25'; v_bc := 25; v_bd := 25;
    ELSIF v_r < 0.90 THEN v_type := 'metal25_crystal25'; v_bm := 25; v_bc := 25;
    ELSE v_type := 'deuterium50'; v_bd := 50;
    END IF;

    IF v_type = 'deuterium50' THEN
      v_base := '{"bear":30,"crocodile":20,"tiger":15,"elephant":8}';
    ELSIF v_bm + v_bc + v_bd = 50 THEN
      v_base := '{"snake":20,"boar":40,"wolf":30,"bear":20,"crocodile":10}';
    ELSE
      v_base := '{"rat":60,"spider":50,"snake":30,"bat":20}';
    END IF;

    v_animals := '{}'::jsonb;
    FOR v_rec IN SELECT key, value::int AS n FROM jsonb_each_text(v_base) LOOP
      v_animals := v_animals || jsonb_build_object(v_rec.key, GREATEST(1, ceil(v_rec.n * (0.7 + random() * 0.6))::int));
    END LOOP;

    INSERT INTO oases (galaxy, solar_system, slot, oasis_type, bonus_metal, bonus_crystal, bonus_deuterium, animals, animals_max)
    VALUES (p_galaxy, v_sys, v_slot, v_type, v_bm, v_bc, v_bd, v_animals, v_animals)
    ON CONFLICT (galaxy, solar_system, slot) DO NOTHING;
    IF FOUND THEN v_made := v_made + 1; END IF;
  END LOOP;
  RETURN v_made;
END;
$$;

-- Nuevos oasis al crearse la ciudad principal de cada cuenta. Nunca debe romper el registro.
CREATE OR REPLACE FUNCTION public._trg_oasis_spawn_on_main_planet()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
  IF NEW.is_main_planet IS TRUE AND NEW.planet_type = 'planet' THEN
    BEGIN
      PERFORM public._oasis_spawn_near(NEW.galaxy, NEW.solar_system, 2);
    EXCEPTION WHEN OTHERS THEN
      RAISE LOG '[OASIS] spawn fallo para planeta %: %', NEW.id, SQLERRM;
    END;
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_oasis_spawn ON public.planets;
CREATE TRIGGER trg_oasis_spawn AFTER INSERT ON public.planets
  FOR EACH ROW EXECUTE FUNCTION public._trg_oasis_spawn_on_main_planet();

CREATE OR REPLACE FUNCTION public.get_system_oases(p_galaxy integer, p_system integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RETURN '[]'::jsonb; END IF;
  RETURN COALESCE((
    SELECT jsonb_agg(jsonb_build_object(
      'id', o.id, 'slot', o.slot, 'type', o.oasis_type,
      'bonus_metal', o.bonus_metal, 'bonus_crystal', o.bonus_crystal, 'bonus_deuterium', o.bonus_deuterium,
      'animals', COALESCE((
        SELECT jsonb_agg(jsonb_build_object('code', a.code, 'name', a.name, 'qty', (o.animals->>a.code)::int,
                                            'attack', a.attack, 'shield', a.shield, 'hp', a.hp) ORDER BY a.sort)
        FROM oasis_animal_types a WHERE COALESCE((o.animals->>a.code)::int, 0) > 0), '[]'::jsonb),
      'owner_username', pr.username,
      'owner_planet_name', pl.name,
      'is_mine', COALESCE(o.owner_user_id = v_uid, false)
    ) ORDER BY o.slot)
    FROM oases o
    LEFT JOIN profiles pr ON pr.id = o.owner_user_id
    LEFT JOIN planets pl ON pl.id = o.owner_planet_id
    WHERE o.galaxy = p_galaxy AND o.solar_system = p_system
  ), '[]'::jsonb);
END;
$$;

-- Motivo por el que el heroe no puede salir (NULL = disponible). Mismas reglas que send_fleet_with_hero.
CREATE OR REPLACE FUNCTION public._oasis_hero_busy_reason(p_user_id uuid)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_ship record;
BEGIN
  IF NOT public._hero_has_access(p_user_id) THEN RETURN 'El Héroe aún no está disponible para tu cuenta'; END IF;
  SELECT * INTO v_ship FROM user_hero_ships WHERE user_id = p_user_id;
  IF NOT FOUND THEN RETURN 'No tienes Héroe'; END IF;
  IF public._hero_in_army(p_user_id) THEN RETURN 'Tu Héroe ya está con otro ejército'; END IF;
  IF public._hero_casino_state(p_user_id) <> 'hangar' THEN RETURN 'Tu Héroe no está en la base'; END IF;
  IF v_ship.repair_until IS NOT NULL AND now() < v_ship.repair_until THEN RETURN 'Tu Héroe se está curando'; END IF;
  IF COALESCE(v_ship.hp, 0) <= 0 THEN RETURN 'Tu Héroe está herido. Cúralo antes de llevarlo al ataque'; END IF;
  IF EXISTS (SELECT 1 FROM hero_ship_active_expedition WHERE user_id = p_user_id AND claimed = false) THEN RETURN 'Tu Héroe está en una expedición'; END IF;
  IF EXISTS (SELECT 1 FROM hero_duels WHERE (creator_id = p_user_id OR opponent_id = p_user_id) AND status IN ('waiting', 'accepted')) THEN RETURN 'Tienes un duelo activo'; END IF;
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_oasis_status()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_uid uuid := auth.uid(); v_level integer; v_hp integer; v_hp_max integer;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('success', false, 'error', 'No autenticado'); END IF;
  SELECT COALESCE(MAX(level), 0), MAX(hp), MAX(hp_max) INTO v_level, v_hp, v_hp_max FROM user_hero_ships WHERE user_id = v_uid;
  RETURN jsonb_build_object(
    'success', true,
    'hero_level', v_level,
    'hero_hp', v_hp,
    'hero_hp_max', v_hp_max,
    'hero_busy_reason', public._oasis_hero_busy_reason(v_uid),
    'max_slots', public._oasis_hero_slots(v_uid),
    'owned', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('id', o.id, 'galaxy', o.galaxy, 'system', o.solar_system, 'slot', o.slot,
        'bonus_metal', o.bonus_metal, 'bonus_crystal', o.bonus_crystal, 'bonus_deuterium', o.bonus_deuterium,
        'planet_id', o.owner_planet_id, 'planet_name', pl.name) ORDER BY o.captured_at)
      FROM oases o LEFT JOIN planets pl ON pl.id = o.owner_planet_id
      WHERE o.owner_user_id = v_uid), '[]'::jsonb),
    'raids', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('id', r.id, 'oasis_id', r.oasis_id, 'galaxy', o.galaxy, 'system', o.solar_system,
        'slot', o.slot, 'status', r.status, 'arrive_at', r.arrive_at, 'return_at', r.return_at, 'with_hero', r.with_hero) ORDER BY r.arrive_at)
      FROM oasis_raids r JOIN oases o ON o.id = r.oasis_id
      WHERE r.user_id = v_uid AND r.status <> 'done'), '[]'::jsonb)
  );
END;
$$;

DROP FUNCTION IF EXISTS public.send_oasis_raid(uuid, uuid, jsonb);
CREATE OR REPLACE FUNCTION public.send_oasis_raid(p_oasis_id uuid, p_planet_id uuid, p_ships jsonb, p_with_hero boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_planet planets%ROWTYPE;
  v_oasis oases%ROWTYPE;
  v_st ship_types%ROWTYPE;
  v_rec record;
  v_qty integer;
  v_total integer := 0;
  v_min_speed numeric;
  v_ships jsonb := '{}'::jsonb;
  v_secs integer;
  v_id uuid;
  v_arrive timestamptz;
  v_return timestamptz;
  v_busy text;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'No autenticado');
  END IF;
  PERFORM public._occ_guard(p_planet_id);

  SELECT * INTO v_planet FROM planets
   WHERE id = p_planet_id AND user_id = v_uid AND planet_type = 'planet' AND NOT COALESCE(is_destroyed, false);
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Ciudad no encontrada');
  END IF;
  IF public._colony_listed_since(p_planet_id) IS NOT NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Esta colonia esta en venta en el mercado.');
  END IF;
  IF EXISTS (SELECT 1 FROM profiles WHERE id = v_uid AND COALESCE(vacation_mode, false)) THEN
    RETURN jsonb_build_object('success', false, 'error', 'No puedes atacar en modo vacaciones');
  END IF;

  SELECT * INTO v_oasis FROM oases WHERE id = p_oasis_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Oasis no encontrado');
  END IF;
  IF v_oasis.owner_user_id IS NOT NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Este oasis ya tiene dueño');
  END IF;
  IF v_oasis.galaxy <> v_planet.galaxy OR abs(v_oasis.solar_system - v_planet.solar_system) > 3 THEN
    RETURN jsonb_build_object('success', false, 'error', 'El oasis debe estar en tu provincia y a 3 territorios o menos de esta ciudad');
  END IF;
  IF (SELECT count(*) FROM oasis_raids WHERE user_id = v_uid AND status <> 'done') >= 5 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Maximo 5 incursiones a oasis a la vez');
  END IF;
  IF p_ships IS NULL OR jsonb_typeof(p_ships) <> 'object' THEN
    RETURN jsonb_build_object('success', false, 'error', 'Selecciona tropas');
  END IF;

  IF COALESCE(p_with_hero, false) THEN
    PERFORM public.apply_hero_regen(v_uid);
    PERFORM 1 FROM user_hero_ships WHERE user_id = v_uid FOR UPDATE;
    v_busy := public._oasis_hero_busy_reason(v_uid);
    IF v_busy IS NOT NULL THEN
      RETURN jsonb_build_object('success', false, 'error', v_busy);
    END IF;
  END IF;

  FOR v_rec IN SELECT key, value FROM jsonb_each_text(p_ships) LOOP
    IF v_rec.key !~ '^[0-9]{1,6}$' OR v_rec.value !~ '^[0-9]{1,9}$' THEN
      RAISE EXCEPTION 'Cantidad de tropas invalida' USING ERRCODE = 'P0001';
    END IF;
    v_qty := v_rec.value::int;
    CONTINUE WHEN v_qty <= 0;

    SELECT * INTO v_st FROM ship_types WHERE id = v_rec.key::int;
    IF NOT FOUND OR COALESCE(v_st.weapon_power, 0) <= 0 OR COALESCE(v_st.base_speed, 0) <= 0
       OR v_st.code IN ('espionage_probe', 'solar_satellite', 'colony_ship', 'occupation_ship') THEN
      RAISE EXCEPTION 'Tropa no valida para atacar oasis' USING ERRCODE = 'P0001';
    END IF;

    UPDATE planet_ships SET quantity = quantity - v_qty
     WHERE planet_id = p_planet_id AND ship_type_id = v_st.id AND quantity >= v_qty;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'No tienes suficientes %', public._oasis_unit_name(v_st.code, v_st.name) USING ERRCODE = 'P0001';
    END IF;

    v_ships := v_ships || jsonb_build_object(v_st.id::text, v_qty);
    v_total := v_total + v_qty;
    v_min_speed := LEAST(COALESCE(v_min_speed, v_st.base_speed), v_st.base_speed);
  END LOOP;

  IF v_total = 0 AND NOT COALESCE(p_with_hero, false) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Selecciona tropas');
  END IF;
  v_min_speed := COALESCE(v_min_speed, 10000);

  v_secs := LEAST(3600, GREATEST(60,
    ((120 + 60 * abs(v_oasis.solar_system - v_planet.solar_system)) * sqrt(10000.0 / v_min_speed))::int));
  v_arrive := now() + make_interval(secs => v_secs);
  v_return := now() + make_interval(secs => v_secs * 2);

  INSERT INTO oasis_raids (user_id, planet_id, oasis_id, ships, arrive_at, return_at, with_hero)
  VALUES (v_uid, p_planet_id, p_oasis_id, v_ships, v_arrive, v_return, COALESCE(p_with_hero, false))
  RETURNING id INTO v_id;

  RETURN jsonb_build_object('success', true, 'raid_id', v_id, 'arrive_at', v_arrive, 'return_at', v_return);
END;
$$;

CREATE OR REPLACE FUNCTION public._oasis_resolve_raid(p_raid_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE
  r oasis_raids%ROWTYPE;
  o oases%ROWTYPE;
  v_rec record;
  v_w integer := 0; v_s integer := 0; v_a integer := 0;
  a_id integer[] := '{}'; a_name text[] := '{}'; a_start integer[] := '{}'; a_qty integer[] := '{}';
  a_att numeric[] := '{}'; a_shd numeric[] := '{}'; a_hp numeric[] := '{}'; a_wnd numeric[] := '{}'; a_kill integer[];
  d_code text[] := '{}'; d_name text[] := '{}'; d_start integer[] := '{}'; d_qty integer[] := '{}';
  d_att numeric[] := '{}'; d_shd numeric[] := '{}'; d_hp numeric[] := '{}'; d_wnd numeric[] := '{}'; d_kill integer[];
  v_round integer; v_rounds integer := 0; i integer; v_k integer;
  v_att_dmg numeric; v_def_dmg numeric; v_att_hp numeric; v_def_hp numeric; v_share numeric; v_dmg numeric;
  v_won boolean; v_captured boolean := false; v_note text := '';
  v_survivors jsonb := '{}'::jsonb; v_alive integer := 0; v_animals jsonb := '{}'::jsonb;
  v_slots integer; v_owned integer; v_bonus text; v_body text;
  v_hero jsonb; h_idx integer := 0; v_hero_alive boolean := false; v_hero_dmg numeric := 0;
  v_xp numeric := 0; v_hero_res jsonb; d_xp integer[] := '{}';
BEGIN
  SELECT * INTO r FROM oasis_raids WHERE id = p_raid_id AND status = 'outbound' FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN; END IF;
  SELECT * INTO o FROM oases WHERE id = r.oasis_id FOR UPDATE;

  v_bonus := concat_ws(' + ',
    CASE WHEN o.bonus_metal > 0 THEN o.bonus_metal || '% Hierro' END,
    CASE WHEN o.bonus_crystal > 0 THEN o.bonus_crystal || '% Piedra' END,
    CASE WHEN o.bonus_deuterium > 0 THEN o.bonus_deuterium || '% Comida' END);

  SELECT COALESCE(MAX(CASE WHEN tt.code = 'weapons_tech' THEN ut.level END), 0),
         COALESCE(MAX(CASE WHEN tt.code = 'shielding_tech' THEN ut.level END), 0),
         COALESCE(MAX(CASE WHEN tt.code = 'armour_tech' THEN ut.level END), 0)
    INTO v_w, v_s, v_a
  FROM user_technologies ut JOIN technology_types tt ON tt.id = ut.technology_type_id
  WHERE ut.user_id = r.user_id;

  FOR v_rec IN
    SELECT st.id, public._oasis_unit_name(st.code, st.name) AS name, st.weapon_power, st.shield_power, st.structural_integrity, (r.ships->>st.id::text)::int AS qty
    FROM ship_types st WHERE r.ships ? st.id::text ORDER BY st.id
  LOOP
    a_id := a_id || v_rec.id; a_name := a_name || v_rec.name;
    a_start := a_start || v_rec.qty; a_qty := a_qty || v_rec.qty;
    a_att := a_att || (v_rec.weapon_power * (1 + 0.1 * v_w))::numeric;
    a_shd := a_shd || (v_rec.shield_power * (1 + 0.1 * v_s))::numeric;
    a_hp := a_hp || GREATEST(1, v_rec.structural_integrity / 10.0 * (1 + 0.1 * v_a));
    a_wnd := a_wnd || 0::numeric;
  END LOOP;

  IF r.with_hero THEN
    v_hero := public._hero_combat_unit(r.user_id);
    IF v_hero IS NOT NULL AND COALESCE((v_hero->>'hero_hp_before')::int, 0) > 0 THEN
      a_id := a_id || 0; a_name := a_name || 'Héroe'::text; a_start := a_start || 1; a_qty := a_qty || 1;
      a_att := a_att || (v_hero->>'weapon')::numeric; a_shd := a_shd || (v_hero->>'shield')::numeric;
      a_hp := a_hp || GREATEST(1, (v_hero->>'hull')::numeric); a_wnd := a_wnd || 0::numeric;
      h_idx := array_length(a_qty, 1);
    END IF;
  END IF;

  IF o.owner_user_id IS NULL THEN
    FOR v_rec IN
      SELECT a.code, a.name, a.attack, a.shield, a.hp, a.xp, COALESCE((o.animals->>a.code)::int, 0) AS qty
      FROM oasis_animal_types a WHERE COALESCE((o.animals->>a.code)::int, 0) > 0 ORDER BY a.sort
    LOOP
      d_code := d_code || v_rec.code; d_name := d_name || v_rec.name; d_xp := d_xp || v_rec.xp;
      d_start := d_start || v_rec.qty; d_qty := d_qty || v_rec.qty;
      d_att := d_att || v_rec.attack::numeric; d_shd := d_shd || v_rec.shield::numeric;
      d_hp := d_hp || v_rec.hp::numeric; d_wnd := d_wnd || 0::numeric;
    END LOOP;

    FOR v_round IN 1..6 LOOP
      v_att_dmg := 0; v_def_dmg := 0; v_att_hp := 0; v_def_hp := 0;
      FOR i IN 1..COALESCE(array_length(a_qty, 1), 0) LOOP
        v_att_dmg := v_att_dmg + a_qty[i] * a_att[i]; v_att_hp := v_att_hp + a_qty[i] * a_hp[i];
      END LOOP;
      FOR i IN 1..COALESCE(array_length(d_qty, 1), 0) LOOP
        v_def_dmg := v_def_dmg + d_qty[i] * d_att[i]; v_def_hp := v_def_hp + d_qty[i] * d_hp[i];
      END LOOP;
      EXIT WHEN v_att_hp <= 0 OR v_def_hp <= 0;
      v_rounds := v_round;

      -- Ambos bandos disparan a la vez; el escudo absorbe como mucho la mitad del dano
      d_kill := array_fill(0, ARRAY[GREATEST(COALESCE(array_length(d_qty, 1), 0), 1)]);
      FOR i IN 1..COALESCE(array_length(d_qty, 1), 0) LOOP
        IF d_qty[i] > 0 THEN
          v_share := v_att_dmg * (d_qty[i] * d_hp[i]) / v_def_hp;
          v_dmg := v_share - LEAST(v_share * 0.5, d_qty[i] * d_shd[i]);
          v_k := LEAST(d_qty[i], floor((d_wnd[i] + v_dmg) / d_hp[i])::int);
          d_kill[i] := v_k;
          d_wnd[i] := CASE WHEN v_k >= d_qty[i] THEN 0 ELSE (d_wnd[i] + v_dmg) - v_k * d_hp[i] END;
        END IF;
      END LOOP;
      a_kill := array_fill(0, ARRAY[GREATEST(COALESCE(array_length(a_qty, 1), 0), 1)]);
      FOR i IN 1..COALESCE(array_length(a_qty, 1), 0) LOOP
        IF a_qty[i] > 0 THEN
          v_share := v_def_dmg * (a_qty[i] * a_hp[i]) / v_att_hp;
          v_dmg := v_share - LEAST(v_share * 0.5, a_qty[i] * a_shd[i]);
          v_k := LEAST(a_qty[i], floor((a_wnd[i] + v_dmg) / a_hp[i])::int);
          a_kill[i] := v_k;
          IF i = h_idx THEN v_hero_dmg := v_hero_dmg + v_dmg; END IF;
          a_wnd[i] := CASE WHEN v_k >= a_qty[i] THEN 0 ELSE (a_wnd[i] + v_dmg) - v_k * a_hp[i] END;
        END IF;
      END LOOP;
      FOR i IN 1..COALESCE(array_length(d_qty, 1), 0) LOOP d_qty[i] := d_qty[i] - d_kill[i]; END LOOP;
      FOR i IN 1..COALESCE(array_length(a_qty, 1), 0) LOOP a_qty[i] := a_qty[i] - a_kill[i]; END LOOP;
    END LOOP;
  ELSE
    v_note := 'El oasis ya fue conquistado por otro jugador antes de que llegaran tus tropas.';
  END IF;

  FOR i IN 1..COALESCE(array_length(a_qty, 1), 0) LOOP
    IF i <> h_idx AND a_qty[i] > 0 THEN
      v_survivors := v_survivors || jsonb_build_object(a_id[i]::text, a_qty[i]);
      v_alive := v_alive + a_qty[i];
    END IF;
  END LOOP;
  v_hero_alive := h_idx > 0 AND a_qty[h_idx] > 0;
  FOR i IN 1..COALESCE(array_length(d_qty, 1), 0) LOOP
    IF d_qty[i] > 0 THEN v_animals := v_animals || jsonb_build_object(d_code[i], d_qty[i]); END IF;
    v_xp := v_xp + (d_start[i] - d_qty[i]) * d_xp[i];
  END LOOP;

  -- El heroe gana XP por los animales abatidos y recibe el dano del combate
  IF h_idx > 0 THEN
    v_hero_res := public._hero_apply_battle(r.user_id,
      v_hero || jsonb_build_object('quantity', a_qty[h_idx], 'hull_damage_pool', v_hero_dmg),
      v_xp, 'attacker');
  END IF;

  v_won := o.owner_user_id IS NULL AND v_animals = '{}'::jsonb AND (v_alive > 0 OR v_hero_alive);

  IF o.owner_user_id IS NULL THEN
    UPDATE oases SET animals = v_animals, last_regen_at = now() WHERE id = o.id;
  END IF;

  IF v_won THEN
    v_slots := public._oasis_hero_slots(r.user_id);
    SELECT count(*) INTO v_owned FROM oases WHERE owner_user_id = r.user_id;
    IF NOT EXISTS (SELECT 1 FROM planets WHERE id = r.planet_id AND user_id = r.user_id AND NOT COALESCE(is_destroyed, false)) THEN
      v_note := 'Animales eliminados, pero tu ciudad de origen ya no te pertenece.';
    ELSIF NOT v_hero_alive THEN
      v_note := CASE WHEN r.with_hero
        THEN 'Animales eliminados, pero tu héroe cayó en combate. Para conquistar, el héroe debe sobrevivir.'
        ELSE 'Animales eliminados. Para conquistar un oasis tu héroe debe ir en el ataque.' END;
    ELSIF v_owned >= v_slots THEN
      v_note := CASE WHEN v_slots = 0
        THEN 'Animales eliminados. Necesitas un héroe de nivel 10 para conquistar oasis.'
        ELSE 'Animales eliminados. Tu héroe ya controla el máximo de oasis (' || v_slots || '). Nivel 15 = 2 oasis, nivel 20 = 3 oasis.' END;
    ELSIF (SELECT count(*) FROM oases WHERE owner_planet_id = r.planet_id) >= 3 THEN
      v_note := 'Animales eliminados. Esta ciudad ya tiene 3 oasis.';
    ELSE
      PERFORM public.calculate_and_sync_resources_internal(r.planet_id, r.user_id);
      UPDATE oases SET owner_user_id = r.user_id, owner_planet_id = r.planet_id, captured_at = now(), animals = '{}'::jsonb
       WHERE id = o.id AND owner_user_id IS NULL;
      v_captured := FOUND;
      IF v_captured THEN v_note := 'Oasis conquistado. Tu ciudad recibe +' || v_bonus || ' de producción.'; END IF;
    END IF;
  ELSIF v_note = '' THEN
    v_note := CASE WHEN v_alive = 0 AND NOT v_hero_alive THEN 'Tus tropas cayeron ante los animales del oasis.'
                   ELSE 'Los animales resistieron. Tus tropas supervivientes regresan.' END;
  END IF;

  UPDATE oasis_raids
     SET status = CASE WHEN v_alive > 0 OR v_hero_alive THEN 'returning' ELSE 'done' END,
         result = jsonb_build_object('won', v_won, 'captured', v_captured, 'rounds', v_rounds,
                                     'survivors', v_survivors, 'animals_left', v_animals, 'note', v_note,
                                     'hero', h_idx > 0, 'hero_alive', v_hero_alive)
   WHERE id = r.id;

  v_body := 'Incursión al oasis [' || o.galaxy || ':' || o.solar_system || '] (' || v_bonus || ')' || E'\n'
         || 'Rondas de combate: ' || v_rounds || E'\n\n' || 'Tus tropas:' || E'\n';
  FOR i IN 1..COALESCE(array_length(a_qty, 1), 0) LOOP
    CONTINUE WHEN i = h_idx;
    v_body := v_body || '  ' || a_name[i] || ': ' || a_start[i] || ' -> ' || a_qty[i] || ' (perdidas ' || (a_start[i] - a_qty[i]) || ')' || E'\n';
  END LOOP;
  IF v_hero_res IS NOT NULL THEN
    v_body := v_body || '  Héroe (nivel ' || COALESCE(v_hero_res->>'level', '?') || '): vida '
           || COALESCE(v_hero_res->>'hp_before', '0') || ' -> ' || COALESCE(v_hero_res->>'hp_after', '0')
           || ' / ' || COALESCE(v_hero_res->>'hp_max', '0')
           || CASE WHEN v_hero_alive THEN '' ELSE ' (caído)' END
           || ' · +' || COALESCE(v_hero_res->>'xp_gained', '0') || ' XP' || E'\n';
  END IF;
  IF COALESCE(array_length(d_qty, 1), 0) > 0 THEN
    v_body := v_body || E'\nAnimales:\n';
    FOR i IN 1..array_length(d_qty, 1) LOOP
      v_body := v_body || '  ' || d_name[i] || ': ' || d_start[i] || ' -> ' || d_qty[i] || E'\n';
    END LOOP;
  END IF;
  v_body := v_body || E'\n' || v_note;

  INSERT INTO messages (sender_id, recipient_id, subject, body, message_type, is_read)
  VALUES (NULL, r.user_id,
          CASE WHEN v_captured THEN 'Oasis conquistado' WHEN v_won THEN 'Oasis despejado' ELSE 'Informe de oasis' END,
          v_body, 'system', false);
END;
$$;

CREATE OR REPLACE FUNCTION public.abandon_oasis(p_oasis_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_uid uuid := auth.uid(); v_planet uuid;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('success', false, 'error', 'No autenticado'); END IF;
  SELECT owner_planet_id INTO v_planet FROM oases WHERE id = p_oasis_id AND owner_user_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('success', false, 'error', 'Este oasis no es tuyo'); END IF;
  IF v_planet IS NOT NULL THEN
    PERFORM public.calculate_and_sync_resources_internal(v_planet, v_uid);
  END IF;
  UPDATE oases SET owner_user_id = NULL, owner_planet_id = NULL, captured_at = NULL, animals = '{}'::jsonb, last_regen_at = now()
   WHERE id = p_oasis_id;
  RETURN jsonb_build_object('success', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.oasis_tick()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE r record; v_rec record; v_ok boolean;
BEGIN
  FOR r IN SELECT id FROM oasis_raids WHERE status = 'outbound' AND arrive_at <= now() ORDER BY arrive_at LIMIT 200 LOOP
    BEGIN
      PERFORM public._oasis_resolve_raid(r.id);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '[OASIS] fallo resolviendo incursion %: %', r.id, SQLERRM;
    END;
  END LOOP;

  FOR r IN SELECT * FROM oasis_raids WHERE status = 'returning' AND return_at <= now() ORDER BY return_at LIMIT 200 FOR UPDATE SKIP LOCKED LOOP
    v_ok := EXISTS (SELECT 1 FROM planets WHERE id = r.planet_id AND user_id = r.user_id AND NOT COALESCE(is_destroyed, false));
    IF v_ok THEN
      FOR v_rec IN SELECT key::int AS ship_type_id, value::int AS qty FROM jsonb_each_text(COALESCE(r.result->'survivors', '{}'::jsonb)) LOOP
        INSERT INTO planet_ships (planet_id, ship_type_id, quantity)
        VALUES (r.planet_id, v_rec.ship_type_id, v_rec.qty)
        ON CONFLICT (planet_id, ship_type_id) DO UPDATE SET quantity = planet_ships.quantity + EXCLUDED.quantity;
      END LOOP;
    END IF;
    UPDATE oasis_raids SET status = 'done' WHERE id = r.id;
  END LOOP;

  -- Oasis cuya ciudad duena ya no existe o cambio de dueno quedan libres
  UPDATE oases o SET owner_user_id = NULL, owner_planet_id = NULL, captured_at = NULL, last_regen_at = now()
   WHERE o.owner_user_id IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM planets p WHERE p.id = o.owner_planet_id AND p.user_id = o.owner_user_id AND NOT COALESCE(p.is_destroyed, false));

  -- Los animales de oasis libres se recuperan un 10% por hora
  UPDATE oases o
     SET animals = (SELECT jsonb_object_agg(k.key, LEAST(k.value::int, COALESCE((o.animals->>k.key)::int, 0) + GREATEST(1, ceil(k.value::int * 0.10)::int)))
                    FROM jsonb_each_text(o.animals_max) k),
         last_regen_at = now()
   WHERE o.owner_user_id IS NULL AND o.last_regen_at < now() - interval '1 hour' AND o.animals IS DISTINCT FROM o.animals_max;

  DELETE FROM oasis_raids WHERE status = 'done' AND created_at < now() - interval '7 days';
END;
$$;

-- Permisos: internas cerradas, RPCs solo para usuarios autenticados
REVOKE ALL ON FUNCTION public._oasis_hero_busy_reason(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._oasis_hero_slots(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._oasis_unit_name(text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._oasis_spawn_near(integer, integer, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._trg_oasis_spawn_on_main_planet() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._oasis_resolve_raid(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.oasis_tick() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_system_oases(integer, integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_my_oasis_status() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.send_oasis_raid(uuid, uuid, jsonb, boolean) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.abandon_oasis(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_system_oases(integer, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_oasis_status() TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_oasis_raid(uuid, uuid, jsonb, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.abandon_oasis(uuid) TO authenticated;

-- Oasis iniciales: 2 por cada cuenta existente, junto a su ciudad principal
DO $$
DECLARE p record;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.oases) THEN
    FOR p IN SELECT galaxy, solar_system FROM public.planets
             WHERE is_main_planet IS TRUE AND planet_type = 'planet' AND NOT COALESCE(is_destroyed, false) LOOP
      PERFORM public._oasis_spawn_near(p.galaxy, p.solar_system, 2);
    END LOOP;
  END IF;
END $$;

SELECT cron.unschedule('oasis-tick') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'oasis-tick');
SELECT cron.schedule('oasis-tick', '* * * * *', 'SELECT public.oasis_tick()');
