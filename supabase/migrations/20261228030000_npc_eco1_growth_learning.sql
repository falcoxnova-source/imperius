
-- [NPCECO1] El cerebro aprende de su economia: mide cada dia cuanto crecio cada cuenta, guarda que
-- estrategia funciona mejor segun el tamano de la cuenta (experiencia compartida) y elige con eso.
-- Tablas internas: RLS activo, sin politicas y sin permisos. Nadie las lee ni escribe por la API.
ALTER TABLE public.npc_ai_learn
  ADD COLUMN IF NOT EXISTS strategy text NOT NULL DEFAULT 'equilibrada',
  ADD COLUMN IF NOT EXISTS strategy_since timestamptz,
  ADD COLUMN IF NOT EXISTS eco_at timestamptz,
  ADD COLUMN IF NOT EXISTS eco_points numeric,
  ADD COLUMN IF NOT EXISTS eco_prod numeric;

CREATE TABLE IF NOT EXISTS public.npc_ai_growth (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  bot_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  strategy text NOT NULL,
  bucket integer NOT NULL,
  prod_from numeric NOT NULL,
  prod_to numeric NOT NULL,
  points_from numeric NOT NULL,
  points_to numeric NOT NULL,
  growth_pct numeric NOT NULL,
  brake text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS npc_ai_growth_bot_idx ON public.npc_ai_growth(bot_id, created_at DESC);

CREATE TABLE IF NOT EXISTS public.npc_ai_strategies (
  bucket integer NOT NULL,
  strategy text NOT NULL,
  n numeric NOT NULL DEFAULT 0,
  reward_sum numeric NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (bucket, strategy)
);
ALTER TABLE public.npc_ai_growth ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.npc_ai_strategies ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.npc_ai_growth, public.npc_ai_strategies FROM PUBLIC, anon, authenticated, service_role, imperium_ai_agent;

-- Fuerza economica: produccion de las minas (valor 1/1,5/3) con la energia que tienen de verdad.
-- No cuenta VIP ni oficiales: comprar un bono no es "jugar mejor".
CREATE OR REPLACE FUNCTION public._npc_ai_economy(p_bot uuid)
 RETURNS TABLE(prod numeric, brake text)
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $f$
  WITH pl AS (
    SELECT p.id, r.metal, r.crystal, r.deuterium, r.metal_per_hour mh, r.crystal_per_hour ch, r.deuterium_per_hour dh,
           CASE WHEN COALESCE(r.energy_used, 0) > 0 THEN LEAST(1, GREATEST(0, COALESCE(r.energy_max, 0)) / r.energy_used) ELSE 1 END AS ef,
           (SELECT COALESCE(sum(30 * pb.level * power(1.1, pb.level)), 0) FROM planet_buildings pb JOIN building_types bt ON bt.id = pb.building_type_id
             WHERE pb.planet_id = p.id AND bt.code IN ('metal_mine', 'crystal_mine', 'deuterium_synthesizer')) AS mines
    FROM planets p JOIN planet_resources r ON r.planet_id = p.id
    WHERE p.user_id = p_bot AND p.planet_type = 'planet' AND NOT p.is_destroyed),
  t AS (SELECT sum(mines * ef) AS prod, min(ef) AS ef,
               sum(metal) / (sum(mh) + 1) AS hm, sum(crystal) / (sum(ch) + 1) AS hc, sum(deuterium) / (sum(dh) + 1) AS hd FROM pl)
  SELECT COALESCE(round(t.prod::numeric, 2), 0),
         CASE WHEN LEAST(hm, hc, hd) > 72 THEN 'tiempo de obra'
              WHEN hm <= hc AND hm <= hd THEN 'metal' WHEN hc <= hd THEN 'cristal' ELSE 'deuterio' END
  FROM t;
$f$;

CREATE OR REPLACE FUNCTION public._npc_ai_learn_eco(p_bot uuid)
 RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $f$
DECLARE
  v_all constant text[] := ARRAY['equilibrada', 'minas', 'colonias', 'ciencia'];
  v_l npc_ai_learn%ROWTYPE;
  v_prod numeric; v_brake text; v_points numeric;
  v_days numeric; v_growth numeric; v_bucket integer; v_new text;
BEGIN
  SELECT * INTO v_l FROM npc_ai_learn WHERE bot_id = p_bot FOR UPDATE;
  IF v_l.bot_id IS NULL OR (v_l.eco_at IS NOT NULL AND v_l.eco_at > now() - interval '24 hours') THEN
    RETURN;  -- una medicion al dia
  END IF;
  SELECT e.prod, e.brake INTO v_prod, v_brake FROM _npc_ai_economy(p_bot) e;
  SELECT GREATEST(COALESCE(points_total, 0), 1) INTO v_points FROM profiles WHERE id = p_bot;
  IF COALESCE(v_prod, 0) <= 0 THEN RETURN; END IF;
  v_bucket := LEAST(6, GREATEST(2, floor(log(v_points))::int));
  v_days := EXTRACT(epoch FROM (now() - v_l.eco_at)) / 86400.0;

  -- Lo que crecio desde la ultima medicion, por dia. Si estuvo apagada mas de 3 dias, no cuenta como experiencia.
  IF v_l.eco_at IS NOT NULL AND v_days <= 3 AND v_l.eco_prod > 0 AND v_l.eco_points > 0 THEN
    v_growth := round(LEAST(25, GREATEST(-5,
      100 * (0.7 * ln(v_prod / v_l.eco_prod) + 0.3 * ln(v_points / v_l.eco_points)) / v_days)), 3);
    INSERT INTO npc_ai_growth(bot_id, strategy, bucket, prod_from, prod_to, points_from, points_to, growth_pct, brake)
    VALUES (p_bot, v_l.strategy, v_bucket, v_l.eco_prod, v_prod, v_l.eco_points, v_points, v_growth, v_brake);
    -- Experiencia compartida, con olvido gradual (3 % al dia) para adaptarse a los cambios del juego.
    INSERT INTO npc_ai_strategies AS s (bucket, strategy, n, reward_sum) VALUES (v_bucket, v_l.strategy, 1, v_growth)
    ON CONFLICT (bucket, strategy) DO UPDATE SET
      n = round(s.n * power(0.97, EXTRACT(epoch FROM (now() - s.updated_at)) / 86400.0) + 1, 4),
      reward_sum = round(s.reward_sum * power(0.97, EXTRACT(epoch FROM (now() - s.updated_at)) / 86400.0) + EXCLUDED.reward_sum, 4),
      updated_at = now();
    DELETE FROM npc_ai_growth WHERE bot_id = p_bot AND created_at < now() - interval '60 days';
  END IF;

  -- Cambia de estrategia como mucho cada 3 dias: la que mejor va (cuentas parecidas + la propia),
  -- probando de vez en cuando las menos usadas.
  IF v_l.strategy_since IS NULL OR v_l.strategy_since <= now() - interval '3 days' THEN
    SELECT q.strategy INTO v_new FROM (
      SELECT a.strategy, COALESCE(s.n, 0) AS n,
             (COALESCE(s.reward_sum / NULLIF(s.n, 0), 0) * 3 + COALESCE(o.total, 0)) / (3 + COALESCE(o.k, 0)) AS avg_reward,
             sum(COALESCE(s.n, 0)) OVER () AS total_n
      FROM unnest(v_all) AS a(strategy)
      LEFT JOIN npc_ai_strategies s ON s.bucket = v_bucket AND s.strategy = a.strategy
      LEFT JOIN LATERAL (SELECT count(*) AS k, sum(g.growth_pct) AS total FROM npc_ai_growth g
                         WHERE g.bot_id = p_bot AND g.strategy = a.strategy AND g.created_at > now() - interval '30 days') o ON true) q
    ORDER BY CASE WHEN q.n < 1 THEN 1000 ELSE q.avg_reward + 2 * sqrt(ln(1 + q.total_n) / q.n) END DESC, random()
    LIMIT 1;
  END IF;

  UPDATE npc_ai_learn SET
    eco_at = now(), eco_prod = v_prod, eco_points = v_points,
    strategy = COALESCE(v_new, strategy),
    strategy_since = CASE WHEN v_new IS NULL THEN strategy_since ELSE now() END
  WHERE bot_id = p_bot;
END;
$f$;

-- Informe para el panel del administrador.
CREATE OR REPLACE FUNCTION public.admin_npc_ai_growth()
 RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $f$
BEGIN
  PERFORM _npc_ai_require_admin();
  RETURN jsonb_build_object(
    'accounts', (SELECT COALESCE(jsonb_agg(x ORDER BY (x->>'points')::numeric DESC), '[]'::jsonb) FROM (
      SELECT jsonb_build_object(
        'user_id', p.id, 'username', p.username, 'kind', b.kind, 'points', COALESCE(p.points_total, 0),
        'strategy', COALESCE(l.strategy, 'equilibrada'), 'brake', e.brake,
        'days', g.k, 'day_pct', g.last_pct, 'avg_pct', g.avg_pct,
        'prod_week_pct', CASE WHEN g.first_prod > 0 THEN round(100 * (e.prod / g.first_prod - 1), 1) END) AS x
      FROM npc_ai_bots b JOIN profiles p ON p.id = b.bot_id
      LEFT JOIN npc_ai_learn l ON l.bot_id = b.bot_id
      CROSS JOIN LATERAL _npc_ai_economy(b.bot_id) e
      LEFT JOIN LATERAL (
        SELECT count(*) AS k, round(avg(growth_pct), 2) AS avg_pct,
               (array_agg(round(growth_pct, 2) ORDER BY created_at DESC))[1] AS last_pct,
               (array_agg(prod_from ORDER BY created_at))[1] AS first_prod
        FROM npc_ai_growth WHERE bot_id = b.bot_id AND created_at > now() - interval '7 days') g ON true
      WHERE b.enabled) s),
    'strategies', (SELECT COALESCE(jsonb_agg(jsonb_build_object('bucket', bucket, 'strategy', strategy,
                     'n', round(n, 1), 'avg_pct', round(reward_sum / NULLIF(n, 0), 2)) ORDER BY bucket, reward_sum / NULLIF(n, 0) DESC), '[]'::jsonb)
                   FROM npc_ai_strategies));
END;
$f$;
REVOKE ALL ON FUNCTION public._npc_ai_economy(uuid), public._npc_ai_learn_eco(uuid), public.admin_npc_ai_growth() FROM PUBLIC, anon, authenticated, service_role, imperium_ai_agent;
GRANT EXECUTE ON FUNCTION public.admin_npc_ai_growth() TO authenticated;

CREATE OR REPLACE FUNCTION public.npc_ai_snapshot(p_bot uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_profile profiles%ROWTYPE;
  v_planets jsonb := '[]'::jsonb;
  v_pl record;
  v_res planet_resources%ROWTYPE;
  v_items jsonb;
  v_research jsonb;
  v_research_busy jsonb;
  v_rslots integer;
  v_fleets jsonb;
  v_threats jsonb;
  v_intel jsonb;
  v_targets jsonb;
  v_battles jsonb;
  v_goals jsonb;
  v_colony jsonb;
  v_main record;
  v_astro integer;
  v_count integer;
  v_max integer;
  v_max_systems integer;
  v_kind text;
  v_spy integer;
  v_learned jsonb;
  v_failures jsonb;
  v_moons jsonb := '[]'::jsonb;
  v_moon_threats jsonb;
  v_parent uuid;
BEGIN
  SELECT * INTO v_profile FROM profiles WHERE id = p_bot;
  v_kind := _npc_ai_kind(p_bot);
  IF v_profile.id IS NULL OR v_kind IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'cuenta no gestionada');
  END IF;
  PERFORM _npc_ai_learn(p_bot);

  FOR v_pl IN
    SELECT * FROM planets WHERE user_id = p_bot AND planet_type = 'planet' AND NOT is_destroyed
      AND (v_kind = 'npc' OR COALESCE(autopilot_enabled, true)) ORDER BY is_main_planet DESC, created_at
  LOOP
    -- Igual que cuando el jugador entra al juego: cierra colas terminadas y sincroniza producción.
    PERFORM _npc_ai_as_bot(p_bot, 'full_reconnect_sync');
    PERFORM full_reconnect_sync(v_pl.id);
    PERFORM _npc_ai_clear_session();
    SELECT * INTO v_pl FROM planets WHERE id = v_pl.id;
    SELECT * INTO v_res FROM planet_resources WHERE planet_id = v_pl.id;

    SELECT COALESCE(jsonb_agg(x ORDER BY x->>'code'), '[]'::jsonb) INTO v_items FROM (
      SELECT jsonb_build_object(
        'code', bt.code, 'level', COALESCE(pb.level, 0),
        'next_cost', jsonb_build_array(
          floor(bt.base_metal * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n)),
          floor(bt.base_crystal * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n)),
          floor(bt.base_deuterium * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n))),
        'can_build', (v.val->>'valid')::boolean
                     AND (bt.max_level IS NULL OR COALESCE(pb.level, 0) + q.n < bt.max_level),
        'missing', _npc_ai_missing(v.val),
        'affordable', floor(bt.base_metal * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n)) <= v_res.metal
                      AND floor(bt.base_crystal * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n)) <= v_res.crystal
                      AND floor(bt.base_deuterium * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n)) <= v_res.deuterium,
        'queued', q.n) AS x
      FROM building_types bt
      LEFT JOIN planet_buildings pb ON pb.planet_id = v_pl.id AND pb.building_type_id = bt.id
      CROSS JOIN LATERAL (SELECT count(*)::int AS n FROM building_queue bq
                          WHERE bq.planet_id = v_pl.id AND bq.building_type_id = bt.id
                            AND COALESCE(bq.status, 'pending') NOT IN ('completed', 'cancelled')) q
      CROSS JOIN LATERAL (SELECT validate_building_requirements(v_pl.id, bt.id) AS val) v
      WHERE bt.code = ANY (_npc_ai_allowed('building'))
    ) s;

    v_planets := v_planets || jsonb_build_array(jsonb_build_object(
      'planet_id', v_pl.id, 'name', v_pl.name, 'is_main', v_pl.is_main_planet,
      'coords', format('%s:%s:%s', v_pl.galaxy, v_pl.solar_system, v_pl.position),
      'fields', format('%s/%s', v_pl.fields_used, v_pl.fields_max),
      'temp_max', v_pl.temp_max,
      -- [NPCECO1] yacimiento que queda (solo colonias): una mina agotada no se amplia.
      'deposits', CASE WHEN v_pl.is_main_planet THEN '{}'::jsonb ELSE jsonb_strip_nulls(jsonb_build_object(
                    'metal', v_pl.metal_deposit, 'crystal', v_pl.crystal_deposit, 'deuterium', v_pl.deuterium_deposit)) END,
      'resources', jsonb_build_object('metal', floor(v_res.metal), 'crystal', floor(v_res.crystal), 'deuterium', floor(v_res.deuterium)),
      'per_hour', jsonb_build_object('metal', floor(v_res.metal_per_hour), 'crystal', floor(v_res.crystal_per_hour), 'deuterium', floor(v_res.deuterium_per_hour)),
      'storage', jsonb_build_object('metal', floor(v_res.metal_storage), 'crystal', floor(v_res.crystal_storage), 'deuterium', floor(v_res.deuterium_storage)),
      'energy', jsonb_build_object('used', v_res.energy_used, 'max', v_res.energy_max),
      'buildings', v_items,
      'building_queue', (SELECT COALESCE(jsonb_agg(jsonb_build_object('code', bt.code, 'to_level', bq.target_level, 'ends', bq.end_time) ORDER BY bq.queue_position), '[]'::jsonb)
                         FROM building_queue bq JOIN building_types bt ON bt.id = bq.building_type_id
                         WHERE bq.planet_id = v_pl.id AND COALESCE(bq.status, 'pending') NOT IN ('completed', 'cancelled')),
      'shipyard_queue', (SELECT COALESCE(jsonb_agg(jsonb_build_object('type', sq.item_type, 'code', COALESCE(st.code, dt.code),
                                  'qty_left', sq.quantity - COALESCE(sq.quantity_completed, 0)) ORDER BY sq.queue_position), '[]'::jsonb)
                         FROM shipyard_queue sq LEFT JOIN ship_types st ON st.id = sq.ship_type_id LEFT JOIN defense_types dt ON dt.id = sq.defense_type_id
                         WHERE sq.planet_id = v_pl.id AND COALESCE(sq.status, 'pending') NOT IN ('completed', 'cancelled')),
      'ships', (SELECT COALESCE(jsonb_object_agg(st.code, ps.quantity), '{}'::jsonb) FROM planet_ships ps JOIN ship_types st ON st.id = ps.ship_type_id
                WHERE ps.planet_id = v_pl.id AND ps.quantity > 0),
      'defenses', (SELECT COALESCE(jsonb_object_agg(dt.code, pd.quantity), '{}'::jsonb) FROM planet_defenses pd JOIN defense_types dt ON dt.id = pd.defense_type_id
                   WHERE pd.planet_id = v_pl.id AND pd.quantity > 0),
      'ship_options', (SELECT COALESCE(jsonb_agg(jsonb_build_object('code', st.code, 'unit_cost', jsonb_build_array(st.metal_cost, st.crystal_cost, st.deuterium_cost),
                                  'attack', st.weapon_power, 'cargo', st.cargo_capacity) ORDER BY st.id), '[]'::jsonb)
                       FROM ship_types st WHERE st.code = ANY (_npc_ai_allowed('ship'))
                         AND (validate_ship_requirements(v_pl.id, st.id)->>'valid')::boolean),
      'defense_options', (SELECT COALESCE(jsonb_agg(jsonb_build_object('code', dt.code, 'unit_cost', jsonb_build_array(dt.metal_cost, dt.crystal_cost, dt.deuterium_cost)) ORDER BY dt.id), '[]'::jsonb)
                          FROM defense_types dt WHERE dt.code = ANY (_npc_ai_allowed('defense'))
                            AND (validate_defense_requirements(v_pl.id, dt.id)->>'valid')::boolean)
    ));
  END LOOP;

  -- [NPCMOON1] Lunas de los planetas gestionados: base lunar y phalanx, recursos, naves y defensas.
  FOR v_pl IN
    SELECT m.* FROM planets m
     WHERE m.user_id = p_bot AND m.planet_type = 'moon' AND NOT m.is_destroyed
       AND EXISTS (SELECT 1 FROM planets pp WHERE pp.user_id = p_bot AND pp.planet_type = 'planet' AND NOT pp.is_destroyed
                     AND pp.galaxy = m.galaxy AND pp.solar_system = m.solar_system AND pp.position = m.position
                     AND (v_kind = 'npc' OR COALESCE(pp.autopilot_enabled, true)))
     ORDER BY m.created_at
  LOOP
    BEGIN
      PERFORM _npc_ai_as_bot(p_bot, 'full_reconnect_sync');
      PERFORM full_reconnect_sync(v_pl.id);
      PERFORM _npc_ai_clear_session();
    EXCEPTION WHEN OTHERS THEN
      PERFORM _npc_ai_clear_session();
    END;
    SELECT * INTO v_pl FROM planets WHERE id = v_pl.id;
    SELECT * INTO v_res FROM planet_resources WHERE planet_id = v_pl.id;
    SELECT pp.id INTO v_parent FROM planets pp WHERE pp.user_id = p_bot AND pp.planet_type = 'planet' AND NOT pp.is_destroyed
       AND pp.galaxy = v_pl.galaxy AND pp.solar_system = v_pl.solar_system AND pp.position = v_pl.position LIMIT 1;

    SELECT COALESCE(jsonb_agg(x ORDER BY x->>'code'), '[]'::jsonb) INTO v_items FROM (
      SELECT jsonb_build_object(
        'code', bt.code, 'level', COALESCE(pb.level, 0),
        'next_cost', jsonb_build_array(
          floor(bt.base_metal * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n)),
          floor(bt.base_crystal * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n)),
          floor(bt.base_deuterium * power(bt.cost_factor, COALESCE(pb.level, 0) + q.n))),
        'can_build', (v.val->>'valid')::boolean
                     AND (bt.max_level IS NULL OR COALESCE(pb.level, 0) + q.n < bt.max_level),
        'queued', q.n) AS x
      FROM building_types bt
      LEFT JOIN planet_buildings pb ON pb.planet_id = v_pl.id AND pb.building_type_id = bt.id
      CROSS JOIN LATERAL (SELECT count(*)::int AS n FROM building_queue bq
                          WHERE bq.planet_id = v_pl.id AND bq.building_type_id = bt.id
                            AND COALESCE(bq.status, 'pending') NOT IN ('completed', 'cancelled')) q
      CROSS JOIN LATERAL (SELECT validate_building_requirements(v_pl.id, bt.id) AS val) v
      WHERE bt.code IN ('lunar_base', 'sensor_phalanx', 'robotics_factory') -- [NPCMOON2]
    ) s;

    v_moons := v_moons || jsonb_build_array(jsonb_build_object(
      'planet_id', v_pl.id, 'parent_planet_id', v_parent,
      'coords', format('%s:%s:%s', v_pl.galaxy, v_pl.solar_system, v_pl.position),
      'fields', format('%s/%s', v_pl.fields_used, v_pl.fields_max),
      'resources', jsonb_build_object('metal', floor(COALESCE(v_res.metal, 0)), 'crystal', floor(COALESCE(v_res.crystal, 0)),
                                      'deuterium', floor(COALESCE(v_res.deuterium, 0))),
      'buildings', v_items,
      'building_queue', (SELECT COALESCE(jsonb_agg(jsonb_build_object('code', bt.code, 'to_level', bq.target_level, 'ends', bq.end_time) ORDER BY bq.queue_position), '[]'::jsonb)
                         FROM building_queue bq JOIN building_types bt ON bt.id = bq.building_type_id
                         WHERE bq.planet_id = v_pl.id AND COALESCE(bq.status, 'pending') NOT IN ('completed', 'cancelled')),
      'ships', (SELECT COALESCE(jsonb_object_agg(st.code, ps.quantity), '{}'::jsonb) FROM planet_ships ps JOIN ship_types st ON st.id = ps.ship_type_id
                WHERE ps.planet_id = v_pl.id AND ps.quantity > 0),
      'defenses', (SELECT COALESCE(jsonb_object_agg(dt.code, pd.quantity), '{}'::jsonb) FROM planet_defenses pd JOIN defense_types dt ON dt.id = pd.defense_type_id
                   WHERE pd.planet_id = v_pl.id AND pd.quantity > 0)
    ));
  END LOOP;

  SELECT * INTO v_main FROM planets WHERE user_id = p_bot AND planet_type = 'planet' AND NOT is_destroyed
      AND (v_kind = 'npc' OR COALESCE(autopilot_enabled, true)) ORDER BY is_main_planet DESC, created_at LIMIT 1;

  -- Investigación: niveles + qué falta para poder investigar (como códigos).
  SELECT * INTO v_res FROM planet_resources WHERE planet_id = v_main.id;
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'code', tt.code, 'level', COALESCE(ut.level, 0),
           'next_cost', jsonb_build_array(floor(tt.base_metal * power(tt.cost_factor, COALESCE(ut.level, 0))),
                                          floor(tt.base_crystal * power(tt.cost_factor, COALESCE(ut.level, 0))),
                                          floor(tt.base_deuterium * power(tt.cost_factor, COALESCE(ut.level, 0)))),
           'can_research', v_main.id IS NOT NULL
                           AND COALESCE((v.val->>'valid')::boolean, false)
                           AND (tt.max_level IS NULL OR COALESCE(ut.level, 0) < tt.max_level)
                           AND NOT COALESCE(ut.is_researching, false)
                           AND NOT EXISTS (SELECT 1 FROM research_queue rq WHERE rq.user_id = p_bot
                                             AND rq.technology_type_id = tt.id AND rq.status IN ('queued', 'pending')),
           'missing', _npc_ai_missing(v.val),
           'affordable', floor(tt.base_metal * power(tt.cost_factor, COALESCE(ut.level, 0))) <= COALESCE(v_res.metal, 0)
                         AND floor(tt.base_crystal * power(tt.cost_factor, COALESCE(ut.level, 0))) <= COALESCE(v_res.crystal, 0)
                         AND floor(tt.base_deuterium * power(tt.cost_factor, COALESCE(ut.level, 0))) <= COALESCE(v_res.deuterium, 0)) ORDER BY tt.id), '[]'::jsonb)
    INTO v_research
  FROM technology_types tt
  LEFT JOIN user_technologies ut ON ut.user_id = p_bot AND ut.technology_type_id = tt.id
  CROSS JOIN LATERAL (SELECT CASE WHEN v_main.id IS NULL THEN NULL
                                  ELSE validate_research_requirements(p_bot, v_main.id, tt.id) END AS val) v;

  SELECT COALESCE(jsonb_agg(jsonb_build_object('code', tt.code, 'to_level', ut.level + 1, 'ends', ut.research_end_time)), '[]'::jsonb)
    INTO v_research_busy
  FROM user_technologies ut JOIN technology_types tt ON tt.id = ut.technology_type_id
  WHERE ut.user_id = p_bot AND ut.is_researching;

  IF jsonb_array_length(v_research_busy) = 0 THEN
    v_rslots := 1;
  ELSIF has_active_officer(p_bot, 'commander') THEN
    v_rslots := GREATEST(0, 2 - (SELECT count(*)::int FROM research_queue rq
                                 WHERE rq.user_id = p_bot AND rq.status IN ('queued', 'pending')));
  ELSE
    v_rslots := 0;
  END IF;

  -- Metas: qué le falta (en el planeta principal) para las unidades clave.
  IF v_main.id IS NOT NULL THEN
    SELECT COALESCE(jsonb_agg(g), '[]'::jsonb) INTO v_goals FROM (
      SELECT jsonb_build_object('kind', 'ship', 'code', st.code, 'missing', _npc_ai_missing(v.val)) AS g
      FROM ship_types st CROSS JOIN LATERAL (SELECT validate_ship_requirements(v_main.id, st.id) AS val) v
      WHERE st.code IN ('espionage_probe', 'small_cargo', 'large_cargo', 'colony_ship', 'recycler', 'cruiser', 'battleship', 'battlecruiser', 'destroyer')
        AND NOT COALESCE((v.val->>'valid')::boolean, false)
      UNION ALL
      SELECT jsonb_build_object('kind', 'defense', 'code', dt.code, 'missing', _npc_ai_missing(v.val))
      FROM defense_types dt CROSS JOIN LATERAL (SELECT validate_defense_requirements(v_main.id, dt.id) AS val) v
      WHERE dt.code IN ('light_laser', 'heavy_laser', 'ion_cannon', 'gauss_cannon', 'plasma_turret', 'small_shield_dome', 'large_shield_dome')
        AND NOT COALESCE((v.val->>'valid')::boolean, false)) s;
  END IF;

  -- Colonización: mismo límite que el juego (1 + floor((astrofísica+1)/2)) y posiciones libres no reservadas,
  -- en la galaxia del planeta principal, las más cercanas primero (y posiciones centrales).
  SELECT COALESCE(ut.level, 0) INTO v_astro FROM technology_types tt
  LEFT JOIN user_technologies ut ON ut.technology_type_id = tt.id AND ut.user_id = p_bot
  WHERE tt.code = 'astrophysics';
  v_max := 1 + floor((COALESCE(v_astro, 0) + 1) / 2);
  SELECT count(*) INTO v_count FROM planets WHERE user_id = p_bot AND NOT is_destroyed AND planet_type = 'planet';
  v_max_systems := COALESCE(NULLIF(_npc_ai_setting('max_systems', '499'), '')::int, 499);
  v_colony := jsonb_build_object('current', v_count, 'max', v_max, 'candidates', '[]'::jsonb);
  IF v_main.id IS NOT NULL AND v_count < v_max THEN
    v_colony := v_colony || jsonb_build_object('candidates', (
      SELECT COALESCE(jsonb_agg(format('%s:%s:%s', v_main.galaxy, c.s, c.p)), '[]'::jsonb) FROM (
        SELECT f.s, f.p FROM (
          SELECT s, p FROM generate_series(1, v_max_systems) s
          CROSS JOIN generate_series(1, 15) p
          WHERE NOT EXISTS (SELECT 1 FROM planets x WHERE x.galaxy = v_main.galaxy AND x.solar_system = s AND x.position = p)
            AND NOT EXISTS (SELECT 1 FROM fleets fl WHERE fl.target_galaxy = v_main.galaxy AND fl.target_system = s
                              AND fl.target_position = p AND NOT fl.is_completed AND fl.mission_type = 'colonize')
          ORDER BY abs(s - v_main.solar_system), abs(p - 8) LIMIT 15) f
        WHERE NOT _is_reserved_location(v_main.galaxy, f.s, f.p)
        LIMIT 5) c));
  END IF;

  -- Flotas propias en vuelo.
  SELECT COALESCE(jsonb_agg(jsonb_build_object('mission', f.mission_type,
           'target', format('%s:%s:%s', f.target_galaxy, f.target_system, f.target_position),
           'returning', f.is_returning, 'arrives', f.arrival_time,
           'target_type', f.target_type)), '[]'::jsonb)
    INTO v_fleets
  FROM fleets f WHERE f.user_id = p_bot AND NOT f.is_completed;

  -- Amenazas: flotas enemigas hacia sus planetas + puntos públicos del atacante (ranking).
  SELECT COALESCE(ut.level, 0) INTO v_spy FROM technology_types tt
  LEFT JOIN user_technologies ut ON ut.technology_type_id = tt.id AND ut.user_id = p_bot
  WHERE tt.code = 'espionage_tech';
  v_spy := COALESCE(v_spy, 0);
  SELECT COALESCE(jsonb_agg(jsonb_build_object('mission', f.mission_type, 'from_player', ap.username,
           'attacker_points', COALESCE(ap.points_total, 0),
           'beat_us', COALESCE(ii.beat_us, 0),
           'ships', CASE WHEN v_spy >= COALESCE(aspy.level, 0) THEN
                      (SELECT COALESCE(jsonb_object_agg(st.code, fs.quantity), '{}'::jsonb)
                       FROM fleet_ships fs JOIN ship_types st ON st.id = fs.ship_type_id
                       WHERE fs.fleet_id = f.id AND fs.quantity > 0) END,
           'target', format('%s:%s:%s', pl.galaxy, pl.solar_system, pl.position), 'arrives', f.arrival_time)
           ORDER BY f.arrival_time), '[]'::jsonb)
    INTO v_threats
  FROM planets pl
  JOIN fleets f ON f.target_galaxy = pl.galaxy AND f.target_system = pl.solar_system AND f.target_position = pl.position AND f.target_type = 'planet'
  JOIN profiles ap ON ap.id = f.user_id
  LEFT JOIN npc_ai_intel ii ON ii.player_id = f.user_id
  LEFT JOIN LATERAL (SELECT ut.level FROM user_technologies ut JOIN technology_types tt ON tt.id = ut.technology_type_id
                     WHERE ut.user_id = f.user_id AND tt.code = 'espionage_tech' LIMIT 1) aspy ON true
  WHERE pl.user_id = p_bot AND pl.planet_type = 'planet' AND NOT pl.is_destroyed AND f.user_id <> p_bot
    AND f.mission_type IN ('attack', 'destroy', 'acs_attack', 'espionage') AND NOT f.is_completed AND NOT f.is_returning AND f.arrival_time > now();

  -- [NPCMOON1] Ataques que van a sus lunas.
  SELECT COALESCE(jsonb_agg(jsonb_build_object('mission', f.mission_type, 'from_player', ap.username,
           'attacker_points', COALESCE(ap.points_total, 0),
           'beat_us', COALESCE(ii.beat_us, 0),
           'ships', CASE WHEN v_spy >= COALESCE(aspy.level, 0) THEN
                      (SELECT COALESCE(jsonb_object_agg(st.code, fs.quantity), '{}'::jsonb)
                       FROM fleet_ships fs JOIN ship_types st ON st.id = fs.ship_type_id
                       WHERE fs.fleet_id = f.id AND fs.quantity > 0) END,
           'target', format('%s:%s:%s', pl.galaxy, pl.solar_system, pl.position), 'arrives', f.arrival_time)
           ORDER BY f.arrival_time), '[]'::jsonb)
    INTO v_moon_threats
  FROM planets pl
  JOIN fleets f ON f.target_galaxy = pl.galaxy AND f.target_system = pl.solar_system AND f.target_position = pl.position AND f.target_type = 'moon'
  JOIN profiles ap ON ap.id = f.user_id
  LEFT JOIN npc_ai_intel ii ON ii.player_id = f.user_id
  LEFT JOIN LATERAL (SELECT ut.level FROM user_technologies ut JOIN technology_types tt ON tt.id = ut.technology_type_id
                     WHERE ut.user_id = f.user_id AND tt.code = 'espionage_tech' LIMIT 1) aspy ON true
  WHERE pl.user_id = p_bot AND pl.planet_type = 'moon' AND NOT pl.is_destroyed AND f.user_id <> p_bot
    AND f.mission_type IN ('attack', 'destroy', 'acs_attack', 'espionage') AND NOT f.is_completed AND NOT f.is_returning AND f.arrival_time > now();

  -- [NPCECO1] Aprendizaje economico del dia. Si falla, el cerebro sigue jugando con lo que ya sabia.
  BEGIN
    PERFORM _npc_ai_learn_eco(p_bot);
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  -- Lo aprendido + errores recientes (para no repetirlos).
  SELECT to_jsonb(l) - 'bot_id' INTO v_learned FROM npc_ai_learn l WHERE l.bot_id = p_bot;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('type', t, 'code', c, 'n', n)), '[]'::jsonb) INTO v_failures FROM (
    SELECT a.action->>'type' AS t, COALESCE(a.action->>'code', '') AS c, count(*) AS n
    FROM npc_ai_actions a WHERE a.bot_id = p_bot AND NOT a.success AND a.created_at > now() - interval '2 hours'
      -- [NPCAI11] rechazos por limite de ataques o antiespam son de UN objetivo: no bloquean todos los ataques
      AND COALESCE(a.result->>'error', '') !~* '(veces a este jugador|antiespam|escudo de paz)'
    GROUP BY 1, 2) s;

  SELECT COALESCE(jsonb_agg(r ORDER BY r->>'at' DESC), '[]'::jsonb) INTO v_intel FROM (
    SELECT jsonb_build_object('at', m.created_at,
             'coords', j->>'coordinates',
             'resources', j->'resources',
             'ships', j->'ships',
             'defenses', j->'defenses',
             'visibility', j->'visibility_level',
             'ship_codes', (SELECT COALESCE(jsonb_object_agg(st.code, (e->>'quantity')::bigint), '{}'::jsonb)
                            FROM jsonb_array_elements(CASE WHEN jsonb_typeof(j->'ships') = 'array' THEN j->'ships' ELSE '[]'::jsonb END) e
                            JOIN ship_types st ON st.name = e->>'name'
                            WHERE (e->>'quantity') ~ '^\d+$'),
             'defense_codes', (SELECT COALESCE(jsonb_object_agg(dt.code, (e->>'quantity')::bigint), '{}'::jsonb)
                               FROM jsonb_array_elements(CASE WHEN jsonb_typeof(j->'defenses') = 'array' THEN j->'defenses' ELSE '[]'::jsonb END) e
                               JOIN defense_types dt ON dt.name = e->>'name'
                               WHERE (e->>'quantity') ~ '^\d+$'),
             'unknown_units', (SELECT count(*) FROM jsonb_array_elements(
                                 (CASE WHEN jsonb_typeof(j->'ships') = 'array' THEN j->'ships' ELSE '[]'::jsonb END) ||
                                 (CASE WHEN jsonb_typeof(j->'defenses') = 'array' THEN j->'defenses' ELSE '[]'::jsonb END)) e
                               WHERE NOT EXISTS (SELECT 1 FROM ship_types st WHERE st.name = e->>'name')
                                 AND NOT EXISTS (SELECT 1 FROM defense_types dt WHERE dt.name = e->>'name')),
             'enemy_tech', (SELECT COALESCE(jsonb_object_agg(tt.code, (e->>'level')::int), '{}'::jsonb)
                            FROM jsonb_array_elements(CASE WHEN jsonb_typeof(j->'technologies') = 'array' THEN j->'technologies' ELSE '[]'::jsonb END) e
                            JOIN technology_types tt ON tt.name = e->>'name'
                            WHERE tt.code IN ('weapons_tech', 'shielding_tech', 'armour_tech') AND (e->>'level') ~ '^\d+$'),
             'allied_fleets', CASE WHEN jsonb_typeof(j->'allied_fleets') = 'array' THEN jsonb_array_length(j->'allied_fleets') ELSE 0 END
             ) AS r
    FROM (SELECT DISTINCT ON (x.j->>'coordinates') m0.created_at, x.j
          FROM messages m0 CROSS JOIN LATERAL (SELECT _npc_ai_jsonb(m0.body) AS j) x
          WHERE m0.recipient_id = p_bot AND m0.message_type = 'espionage'
            AND m0.created_at > now() - interval '12 hours' AND x.j IS NOT NULL
          ORDER BY x.j->>'coordinates', m0.created_at DESC) m
    ORDER BY m.created_at DESC LIMIT 30) s;

  IF v_main.id IS NOT NULL THEN
    SELECT COALESCE(jsonb_agg(t ORDER BY (t->>'distance')::int), '[]'::jsonb) INTO v_targets FROM (
      SELECT jsonb_build_object(
               'player', pr.username, 'points', COALESCE(pr.points_total, 0),
               'coords', format('%s:%s:%s', tp.galaxy, tp.solar_system, tp.position),
               'distance', CASE WHEN tp.galaxy = v_main.galaxy THEN abs(tp.solar_system - v_main.solar_system)
                                ELSE 500 + 100 * abs(tp.galaxy - v_main.galaxy) + abs(tp.solar_system - v_main.solar_system) END,
               'attackable', COALESCE((check_noob_protection(p_bot, pr.id)->>'can_attack')::boolean, false)
                             -- [NPCAI11] limite de 3 ataques/24 h (propio o de la alianza): no es objetivo ahora
                             AND COALESCE((check_bashing_limit(p_bot, pr.id)->>'allowed')::boolean, true),
               'repelled_us', COALESCE((SELECT ii.repelled_us FROM npc_ai_intel ii
                                        WHERE ii.player_id = pr.id AND ii.last_at > now() - interval '7 days'), 0),
               'enemy_hits', COALESCE(gr.hits, 0)) AS t
      FROM planets tp JOIN profiles pr ON pr.id = tp.user_id
      LEFT JOIN npc_ai_grudges gr ON gr.bot_id = p_bot AND gr.attacker_id = tp.user_id
                                  AND gr.last_at > now() - interval '14 days'
      WHERE (gr.attacker_id IS NOT NULL
             OR (tp.galaxy = v_main.galaxy AND abs(tp.solar_system - v_main.solar_system) <= 40))
        AND tp.planet_type = 'planet' AND NOT tp.is_destroyed
        AND NOT COALESCE(pr.is_bot, false) AND NOT COALESCE(pr.is_admin, false)
        AND NOT COALESCE(pr.is_banned, false) AND NOT COALESCE(pr.vacation_mode, false)
        AND tp.user_id <> p_bot AND NOT EXISTS (SELECT 1 FROM alliance_members am1 JOIN alliance_members am2 ON am2.alliance_id = am1.alliance_id WHERE am1.user_id = p_bot AND am2.user_id = tp.user_id)
      ORDER BY (gr.attacker_id IS NULL), abs(tp.galaxy - v_main.galaxy), abs(tp.solar_system - v_main.solar_system) LIMIT 25) s;
  END IF;
  -- [NPCAI12] Con Escudo de Paz activo no hay objetivos: el cerebro sigue construyendo/defendiendo pero no ataca ni espia.
  IF public._peace_shield_until(p_bot) IS NOT NULL THEN
    v_targets := '[]'::jsonb;
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object('at', br.created_at,
           'role', CASE WHEN br.attacker_id = p_bot THEN 'attacker' ELSE 'defender' END,
           'result', br.result, 'coords', br.coordinates,
           'loot', jsonb_build_array(br.loot_metal, br.loot_crystal, br.loot_deuterium)) ORDER BY br.created_at DESC), '[]'::jsonb)
    INTO v_battles
  FROM (SELECT * FROM battle_reports WHERE (attacker_id = p_bot OR defender_id = p_bot)
          AND created_at > now() - interval '24 hours' ORDER BY created_at DESC LIMIT 6) br;

  SELECT * INTO v_profile FROM profiles WHERE id = p_bot;
  RETURN jsonb_build_object(
    'success', true,
    'now', now(),
    'player', jsonb_build_object('username', v_profile.username, 'points', COALESCE(v_profile.points_total, 0),
                                 'points_fleet', COALESCE(v_profile.points_fleet, 0), 'points_defense', COALESCE(v_profile.points_defense, 0)),
    'planets', v_planets,
    'research', v_research,
    'research_in_progress', v_research_busy,
    'build_slots', CASE WHEN has_active_officer(p_bot, 'commander') THEN 5 ELSE 3 END,
    'research_slots', v_rslots,
    'goals', COALESCE(v_goals, '[]'::jsonb),
    'colonization', v_colony,
    'my_fleets', v_fleets,
    'threats', v_threats,
    'moons', v_moons,
    'moon_threats', COALESCE(v_moon_threats, '[]'::jsonb),
    'spy_reports', v_intel,
    'nearby_targets', COALESCE(v_targets, '[]'::jsonb),
    'recent_battles', v_battles,
    'ship_catalog', (SELECT jsonb_object_agg(st.code, jsonb_build_object('cargo', st.cargo_capacity, 'attack', st.weapon_power, 'speed', st.base_speed))
                     FROM ship_types st WHERE st.code = ANY (_npc_ai_allowed('ship'))),
    'unit_stats', (SELECT jsonb_object_agg(code, s) FROM (
                     SELECT st.code, jsonb_build_array(st.weapon_power, st.shield_power, st.structural_integrity) AS s FROM ship_types st
                     UNION ALL
                     SELECT dt.code, jsonb_build_array(dt.weapon_power, dt.shield_power, dt.structural_integrity) FROM defense_types dt) u),
    'learned', COALESCE(v_learned, '{}'::jsonb),
    'recent_failures', COALESCE(v_failures, '[]'::jsonb));
END;
$function$;

CREATE OR REPLACE FUNCTION public.npc_ai_exec(p_bot uuid, p_action jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_type text := lower(COALESCE(p_action->>'type', ''));
  v_planet uuid;
  v_planet_row planets%ROWTYPE;
  v_res jsonb;
  v_id integer;
  v_qty integer;
  v_g integer; v_s integer; v_p integer;
  v_target_user uuid;
  v_ships jsonb;
  v_key text; v_val text;
  v_bot_mode text;
  v_cm bigint; v_cc bigint; v_cd bigint;
  v_fuel bigint; v_deut bigint;
  v_speed integer;
  v_kind text;
  v_ok boolean;
  v_free integer; v_lb integer;
  v_ttype text;
BEGIN
  -- Candados por tipo de cuenta: NPC (bot inscrito) o jugador con Piloto Pro+ vigente y encendido.
  v_kind := _npc_ai_kind(p_bot);
  IF v_kind = 'npc' THEN
    IF _npc_ai_setting('npc_ai_enabled', 'false') <> 'true' OR _npc_ai_setting('npc_ai_mode', 'shadow') <> 'live' THEN
      RETURN jsonb_build_object('success', false, 'error', 'agente desactivado o en modo sombra');
    END IF;
    SELECT b.mode INTO v_bot_mode FROM npc_ai_bots b WHERE b.bot_id = p_bot AND b.enabled AND b.kind = 'npc';
    IF v_bot_mode IS DISTINCT FROM 'live' THEN
      RETURN jsonb_build_object('success', false, 'error', 'bot no inscrito en modo real');
    END IF;
  ELSIF v_kind = 'pro' THEN
    IF _npc_ai_setting('autopilot_pro_enabled', 'true') <> 'true' THEN
      RETURN jsonb_build_object('success', false, 'error', 'IA suprema en pausa');
    END IF;
  ELSE
    RETURN jsonb_build_object('success', false, 'error', 'cuenta no gestionada');
  END IF;
  IF (SELECT count(*) FROM npc_ai_actions WHERE bot_id = p_bot AND created_at > now() - interval '1 hour')
     >= _npc_ai_setting('npc_ai_max_actions_per_hour', '60')::int THEN
    RETURN jsonb_build_object('success', false, 'error', 'limite de acciones por hora');
  END IF;

  IF v_type = 'wait' THEN
    RETURN jsonb_build_object('success', true, 'skipped', true);
  END IF;

  BEGIN
    v_planet := (p_action->>'planet_id')::uuid;
  EXCEPTION WHEN OTHERS THEN
    RETURN jsonb_build_object('success', false, 'error', 'planet_id invalido');
  END;
  SELECT * INTO v_planet_row FROM planets WHERE id = v_planet AND user_id = p_bot AND NOT is_destroyed
    AND (v_kind = 'npc' OR COALESCE(autopilot_enabled, true));
  IF v_planet_row.id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'planeta no pertenece al bot');
  END IF;

  PERFORM _npc_ai_as_bot(p_bot, 'calculate_and_sync_resources');
  PERFORM calculate_and_sync_resources(v_planet);

  IF v_type IN ('espionage', 'attack', 'colonize', 'deploy', 'transport') THEN
    BEGIN
      v_g := (p_action->>'galaxy')::int; v_s := (p_action->>'system')::int; v_p := (p_action->>'position')::int;
    EXCEPTION WHEN OTHERS THEN
      PERFORM _npc_ai_clear_session();
      RETURN jsonb_build_object('success', false, 'error', 'coordenadas invalidas');
    END;
    IF v_g IS NULL OR v_s IS NULL OR v_p IS NULL THEN
      PERFORM _npc_ai_clear_session();
      RETURN jsonb_build_object('success', false, 'error', 'coordenadas invalidas');
    END IF;
  END IF;

  IF v_type = 'build' THEN
    -- [NPCMOON1] En lunas solo base lunar y sensor phalanx; siempre queda 1 campo para la siguiente base lunar.
    IF v_planet_row.planet_type = 'moon' THEN
      SELECT COALESCE(pb.level, 0) INTO v_lb FROM building_types bt
        LEFT JOIN planet_buildings pb ON pb.building_type_id = bt.id AND pb.planet_id = v_planet
       WHERE bt.code = 'lunar_base';
      v_free := v_planet_row.fields_max - v_planet_row.fields_used
                - (SELECT count(*)::int FROM building_queue bq WHERE bq.planet_id = v_planet
                     AND COALESCE(bq.status, 'pending') NOT IN ('completed', 'cancelled'));
    END IF;
    IF v_planet_row.planet_type = 'moon' AND NOT (p_action->>'code') IN ('lunar_base', 'sensor_phalanx', 'robotics_factory') THEN
      v_res := jsonb_build_object('success', false, 'error', 'edificio no permitido en luna');
    ELSIF v_planet_row.planet_type = 'moon' AND (p_action->>'code') <> 'lunar_base'
          AND COALESCE(v_lb, 0) < 8 AND COALESCE(v_free, 0) <= 1 THEN
      v_res := jsonb_build_object('success', false, 'error', 'campo reservado para la base lunar');
    ELSIF v_planet_row.planet_type <> 'moon' AND NOT (p_action->>'code') = ANY (_npc_ai_allowed('building')) THEN
      v_res := jsonb_build_object('success', false, 'error', 'edificio no permitido');
    ELSE
      SELECT id INTO v_id FROM building_types WHERE code = p_action->>'code';
      PERFORM _npc_ai_as_bot(p_bot, 'secure_add_to_building_queue');
      v_res := secure_add_to_building_queue(v_planet, v_id);
    END IF;

  ELSIF v_type = 'research' THEN
    SELECT id INTO v_id FROM technology_types WHERE code = p_action->>'code';
    IF v_id IS NULL THEN
      v_res := jsonb_build_object('success', false, 'error', 'tecnologia desconocida');
    ELSE
      PERFORM _npc_ai_as_bot(p_bot, 'secure_start_research');
      v_res := secure_start_research(v_planet, v_id);
    END IF;

  ELSIF v_type IN ('ship', 'defense') THEN
    v_qty := LEAST(GREATEST(COALESCE((p_action->>'qty')::int, 0), 0), 5000);
    IF v_qty < 1 THEN
      v_res := jsonb_build_object('success', false, 'error', 'cantidad invalida');
    ELSIF NOT (p_action->>'code') = ANY (_npc_ai_allowed(v_type)) THEN
      v_res := jsonb_build_object('success', false, 'error', 'unidad no permitida');
    ELSE
      IF v_type = 'ship' THEN
        SELECT id INTO v_id FROM ship_types WHERE code = p_action->>'code';
      ELSE
        SELECT id INTO v_id FROM defense_types WHERE code = p_action->>'code';
      END IF;
      PERFORM _npc_ai_as_bot(p_bot, 'secure_add_to_shipyard_queue');
      v_res := secure_add_to_shipyard_queue(v_planet, v_type, v_id, v_qty);
    END IF;

  ELSIF v_type IN ('espionage', 'attack') THEN
    SELECT tp.user_id INTO v_target_user FROM planets tp JOIN profiles pr ON pr.id = tp.user_id
    WHERE tp.galaxy = v_g AND tp.solar_system = v_s AND tp.position = v_p AND tp.planet_type = 'planet' AND NOT tp.is_destroyed
      AND NOT COALESCE(pr.is_bot, false) AND NOT COALESCE(pr.is_admin, false)
      AND NOT COALESCE(pr.is_banned, false) AND NOT COALESCE(pr.vacation_mode, false)
      AND tp.user_id <> p_bot AND NOT EXISTS (SELECT 1 FROM alliance_members am1 JOIN alliance_members am2 ON am2.alliance_id = am1.alliance_id WHERE am1.user_id = p_bot AND am2.user_id = tp.user_id);
    -- [NPCAI12] Escudo de Paz activo en la cuenta: el cerebro no ataca ni espia (atacar lo romperia).
    -- Si el jugador ataca a mano y lo rompe, es su decision: esta guarda solo afecta al cerebro.
    IF public._peace_shield_until(p_bot) IS NOT NULL THEN
      v_res := jsonb_build_object('success', false, 'error', 'escudo de paz activo: el cerebro no ataca ni espia');
    ELSIF v_target_user IS NULL THEN
      v_res := jsonb_build_object('success', false, 'error', 'objetivo no valido');
    ELSIF v_type = 'espionage' AND EXISTS (
            SELECT 1 FROM npc_ai_actions xa
            JOIN planets xp ON xp.galaxy = (xa.action->>'galaxy')::int AND xp.solar_system = (xa.action->>'system')::int
                           AND xp.position = (xa.action->>'position')::int AND xp.planet_type = 'planet'
            WHERE xa.bot_id = p_bot AND xa.success AND xa.action->>'type' = 'espionage'
              AND xp.user_id = v_target_user
              AND xa.created_at > now() - CASE WHEN EXISTS (SELECT 1 FROM npc_ai_grudges gg WHERE gg.bot_id = p_bot AND gg.attacker_id = v_target_user AND gg.last_at > now() - interval '14 days')
                                               THEN interval '2 hours' ELSE interval '4 hours' END) THEN
      -- NPCAI10 antiespam: 1 espionaje por jugador cada 4 h (2 h si nos atacó), cuenten todos sus planetas.
      v_res := jsonb_build_object('success', false, 'error', 'antiespam: ya espiamos a este jugador hace poco');
    ELSIF v_type = 'espionage' THEN
      v_qty := LEAST(GREATEST(COALESCE((p_action->>'probes')::int, 1), 1), 20);
      SELECT id INTO v_id FROM ship_types WHERE code = 'espionage_probe';
      PERFORM _npc_ai_as_bot(p_bot, 'secure_send_fleet');
      v_res := secure_send_fleet(v_planet, v_g, v_s, v_p, 'espionage',
                 jsonb_build_array(jsonb_build_object('ship_type_id', v_id, 'quantity', v_qty)),
                 0, 0, 0, 100, 'planet', NULL);
    ELSIF (CASE WHEN v_kind = 'pro' THEN _npc_ai_setting('autopilot_pro_allow_raids', 'true')
                ELSE _npc_ai_setting('npc_ai_allow_attacks', 'false') END) <> 'true' THEN
      v_res := jsonb_build_object('success', false, 'error', 'ataques desactivados por el admin');
    ELSIF NOT EXISTS (SELECT 1 FROM messages m WHERE m.recipient_id = p_bot AND m.message_type = 'espionage'
                        AND m.created_at > now() - interval '6 hours'
                        AND _npc_ai_jsonb(m.body)->>'coordinates' = format('[%s:%s:%s]', v_g, v_s, v_p)) THEN
      v_res := jsonb_build_object('success', false, 'error', 'primero hay que espiar el objetivo (ultimas 6 h)');
    ELSE
      v_ships := '[]'::jsonb;
      FOR v_key, v_val IN SELECT key, value FROM jsonb_each_text(COALESCE(p_action->'ships', '{}'::jsonb)) LOOP
        IF v_key = ANY (_npc_ai_allowed('ship')) AND v_key NOT IN ('solar_satellite', 'colony_ship') AND v_val ~ '^\d+$' AND v_val::bigint > 0 THEN
          SELECT id INTO v_id FROM ship_types WHERE code = v_key;
          v_ships := v_ships || jsonb_build_array(jsonb_build_object('ship_type_id', v_id, 'quantity', LEAST(v_val::bigint, 1000000)));
        END IF;
      END LOOP;
      IF jsonb_array_length(v_ships) = 0 THEN
        v_res := jsonb_build_object('success', false, 'error', 'flota vacia');
      ELSE
        PERFORM _npc_ai_as_bot(p_bot, 'secure_send_fleet');
        v_res := secure_send_fleet(v_planet, v_g, v_s, v_p, 'attack', v_ships, 0, 0, 0, 100, 'planet', NULL);
      END IF;
    END IF;

  ELSIF v_type = 'colonize' THEN
    -- Solo posiciones libres (sin ningún planeta/luna/escombro registrado) y no reservadas.
    IF v_g < 1 OR v_g > COALESCE(NULLIF(_npc_ai_setting('max_galaxies', '5'), '')::int, 5)
       OR v_s < 1 OR v_s > COALESCE(NULLIF(_npc_ai_setting('max_systems', '499'), '')::int, 499)
       OR v_p < 1 OR v_p > 15 THEN
      v_res := jsonb_build_object('success', false, 'error', 'coordenadas fuera del universo');
    ELSIF EXISTS (SELECT 1 FROM planets x WHERE x.galaxy = v_g AND x.solar_system = v_s AND x.position = v_p) THEN
      v_res := jsonb_build_object('success', false, 'error', 'posicion ocupada');
    ELSIF _is_reserved_location(v_g, v_s, v_p) THEN
      v_res := jsonb_build_object('success', false, 'error', 'posicion reservada');
    ELSIF EXISTS (SELECT 1 FROM fleets f WHERE f.user_id = p_bot AND f.mission_type = 'colonize' AND NOT f.is_completed) THEN
      v_res := jsonb_build_object('success', false, 'error', 'ya hay una colonizacion en curso');
    ELSE
      SELECT id INTO v_id FROM ship_types WHERE code = 'colony_ship';
      PERFORM _npc_ai_as_bot(p_bot, 'secure_send_fleet');
      v_res := secure_send_fleet(v_planet, v_g, v_s, v_p, 'colonize',
                 jsonb_build_array(jsonb_build_object('ship_type_id', v_id, 'quantity', 1)),
                 0, 0, 0, 100, 'planet', NULL);
    END IF;

  ELSIF v_type = 'deploy' THEN
    -- Solo entre planetas propios (repliegue de flota/recursos ante un ataque).
    -- [NPCMOON2] o a su propia luna (target_type = 'moon'): refugio en las mismas coordenadas.
    v_ttype := CASE WHEN p_action->>'target_type' = 'moon' THEN 'moon' ELSE 'planet' END;
    IF NOT EXISTS (SELECT 1 FROM planets x WHERE x.user_id = p_bot AND x.galaxy = v_g AND x.solar_system = v_s
                     AND x.position = v_p AND x.planet_type = v_ttype AND NOT x.is_destroyed AND x.id <> v_planet) THEN
      v_res := jsonb_build_object('success', false, 'error', 'destino no es otro planeta o luna propia');
    ELSE
      v_ships := '[]'::jsonb;
      FOR v_key, v_val IN SELECT key, value FROM jsonb_each_text(COALESCE(p_action->'ships', '{}'::jsonb)) LOOP
        IF v_key = ANY (_npc_ai_allowed('ship')) AND v_key <> 'solar_satellite' AND v_val ~ '^\d+$' AND v_val::bigint > 0 THEN
          SELECT id INTO v_id FROM ship_types WHERE code = v_key;
          v_ships := v_ships || jsonb_build_array(jsonb_build_object('ship_type_id', v_id, 'quantity', LEAST(v_val::bigint, 1000000)));
        END IF;
      END LOOP;
      v_cm := CASE WHEN (p_action->>'cargo_metal') ~ '^\d{1,15}$' THEN (p_action->>'cargo_metal')::bigint ELSE 0 END;
      v_cc := CASE WHEN (p_action->>'cargo_crystal') ~ '^\d{1,15}$' THEN (p_action->>'cargo_crystal')::bigint ELSE 0 END;
      v_cd := CASE WHEN (p_action->>'cargo_deuterium') ~ '^\d{1,15}$' THEN (p_action->>'cargo_deuterium')::bigint ELSE 0 END;
      v_speed := CASE WHEN (p_action->>'speed') ~ '^\d{1,3}$' THEN LEAST(GREATEST((p_action->>'speed')::int / 10 * 10, 10), 100) ELSE 100 END;
      IF jsonb_array_length(v_ships) = 0 THEN
        v_res := jsonb_build_object('success', false, 'error', 'flota vacia');
      ELSE
        -- Deuterio de carga = lo pedido, sin pasar de (deuterio del planeta - combustible real del viaje).
        SELECT fleet_calc_fuel(v_ships, fleet_calc_distance(o.galaxy, o.solar_system, o.position, v_g, v_s, v_p), v_speed)
          INTO v_fuel FROM planets o WHERE o.id = v_planet;
        SELECT floor(deuterium)::bigint INTO v_deut FROM planet_resources WHERE planet_id = v_planet;
        v_cd := LEAST(v_cd, GREATEST(0, COALESCE(v_deut, 0) - COALESCE(v_fuel, 0) - 1));
        PERFORM _npc_ai_as_bot(p_bot, 'secure_send_fleet');
        v_res := secure_send_fleet(v_planet, v_g, v_s, v_p, 'deploy', v_ships, v_cm, v_cc, v_cd, v_speed, v_ttype, NULL);
      END IF;
    END IF;

  ELSIF v_type = 'transport' THEN
    -- [NPCMOON1] De un planeta propio a una luna propia, o [NPCECO1] a otro planeta propio (target_type = 'planet').
    v_ttype := CASE WHEN p_action->>'target_type' = 'planet' THEN 'planet' ELSE 'moon' END;
    IF v_planet_row.planet_type <> 'planet'
       OR NOT EXISTS (SELECT 1 FROM planets x WHERE x.user_id = p_bot AND x.galaxy = v_g AND x.solar_system = v_s
                        AND x.position = v_p AND x.planet_type = v_ttype AND NOT x.is_destroyed AND x.id <> v_planet) THEN
      v_res := jsonb_build_object('success', false, 'error', 'destino no es una luna ni otro planeta propio');
    ELSE
      v_ships := '[]'::jsonb;
      FOR v_key, v_val IN SELECT key, value FROM jsonb_each_text(COALESCE(p_action->'ships', '{}'::jsonb)) LOOP
        IF v_key IN ('small_cargo', 'large_cargo') AND v_val ~ '^\d+$' AND v_val::bigint > 0 THEN
          SELECT id INTO v_id FROM ship_types WHERE code = v_key;
          v_ships := v_ships || jsonb_build_array(jsonb_build_object('ship_type_id', v_id, 'quantity', LEAST(v_val::bigint, 1000000)));
        END IF;
      END LOOP;
      v_cm := CASE WHEN (p_action->>'cargo_metal') ~ '^\d{1,15}$' THEN (p_action->>'cargo_metal')::bigint ELSE 0 END;
      v_cc := CASE WHEN (p_action->>'cargo_crystal') ~ '^\d{1,15}$' THEN (p_action->>'cargo_crystal')::bigint ELSE 0 END;
      v_cd := CASE WHEN (p_action->>'cargo_deuterium') ~ '^\d{1,15}$' THEN (p_action->>'cargo_deuterium')::bigint ELSE 0 END;
      IF jsonb_array_length(v_ships) = 0 THEN
        v_res := jsonb_build_object('success', false, 'error', 'flota vacia');
      ELSIF v_cm + v_cc + v_cd <= 0 THEN
        v_res := jsonb_build_object('success', false, 'error', 'transporte sin carga');
      ELSE
        SELECT fleet_calc_fuel(v_ships, fleet_calc_distance(o.galaxy, o.solar_system, o.position, v_g, v_s, v_p), 100)
          INTO v_fuel FROM planets o WHERE o.id = v_planet;
        SELECT floor(deuterium)::bigint INTO v_deut FROM planet_resources WHERE planet_id = v_planet;
        v_cd := LEAST(v_cd, GREATEST(0, COALESCE(v_deut, 0) - COALESCE(v_fuel, 0) - 1));
        PERFORM _npc_ai_as_bot(p_bot, 'secure_send_fleet');
        v_res := secure_send_fleet(v_planet, v_g, v_s, v_p, 'transport', v_ships, v_cm, v_cc, v_cd, 100, v_ttype, NULL);
      END IF;
    END IF;

  ELSE
    v_res := jsonb_build_object('success', false, 'error', 'accion no permitida');
  END IF;

  PERFORM _npc_ai_clear_session();
  v_res := COALESCE(v_res, jsonb_build_object('success', false, 'error', 'sin respuesta'));
  v_ok := COALESCE((v_res->>'success')::boolean, false);
  INSERT INTO npc_ai_actions(bot_id, action, result, success) VALUES (p_bot, p_action, v_res, v_ok);
  -- Pro+: el jugador ve lo que hizo su piloto en el mismo registro del piloto automático.
  IF v_kind = 'pro' AND v_ok THEN
    INSERT INTO autopilot_events(user_id, planet_id, event_type, payload)
    VALUES (p_bot, v_planet,
      CASE v_type WHEN 'build' THEN 'building_queued' WHEN 'research' THEN 'research_started'
                  WHEN 'ship' THEN 'ships_queued' WHEN 'defense' THEN 'defenses_queued'
                  WHEN 'espionage' THEN 'espionage_sent' WHEN 'attack' THEN 'attack_sent'
                  WHEN 'colonize' THEN 'colonization_sent' WHEN 'deploy' THEN 'fleet_save' WHEN 'transport' THEN 'transport_sent' ELSE v_type END,
      jsonb_strip_nulls(jsonb_build_object('pro', true,
        'item', CASE WHEN v_type IN ('build', 'research', 'ship', 'defense') THEN p_action->>'code' END,
        'quantity', CASE WHEN v_type IN ('ship', 'defense') THEN v_qty END,
        'target', CASE WHEN v_g IS NOT NULL THEN format('%s:%s:%s', v_g, v_s, v_p) END)));
  END IF;
  RETURN v_res;
EXCEPTION WHEN OTHERS THEN
  PERFORM _npc_ai_clear_session();
  RETURN jsonb_build_object('success', false, 'error', 'error interno: ' || SQLERRM);
END;
$function$;
