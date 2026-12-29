-- [SAQUEO1] El cerebro saquea y recicla cuando le faltan recursos.
-- npc_ai_snapshot: objetivos cerca de todos sus planetas (antes, solo del principal), botin que ya les saco,
--   escombros cercanos, combustible y velocidad de las naves.
-- npc_ai_exec: accion 'recycle' (solo recicladores, solo donde hay escombros), por la misma RPC del jugador.
-- No crea funciones nuevas ni cambia permisos. Las protecciones del juego siguen en check_noob_protection,
-- check_bashing_limit y secure_send_fleet, que no se tocan.
DO $mig$
DECLARE
  d text; o text;
  r record;
BEGIN
  -- ---------------- foto
  d := replace(pg_get_functiondef('public.npc_ai_snapshot(uuid)'::regprocedure), E'\r', '');
  IF position('[SAQUEO1]' in d) = 0 THEN
    FOR r IN SELECT * FROM (VALUES
      ($a$'distance', CASE WHEN tp.galaxy = v_main.galaxy THEN abs(tp.solar_system - v_main.solar_system)
                                ELSE 500 + 100 * abs(tp.galaxy - v_main.galaxy) + abs(tp.solar_system - v_main.solar_system) END,$a$,
       $a$'distance', dd.dist, -- [SAQUEO1] desde el planeta propio mas cercano
               'avg_loot', COALESCE((SELECT round(avg(COALESCE(lb.loot_metal, 0) + COALESCE(lb.loot_crystal, 0) + COALESCE(lb.loot_deuterium, 0)))
                                     FROM battle_reports lb WHERE lb.attacker_id = p_bot AND lb.defender_id = pr.id
                                       AND lb.created_at > now() - interval '14 days'
                                       AND trim(both '[]' from lb.coordinates) = format('%s:%s:%s', tp.galaxy, tp.solar_system, tp.position)), 0),$a$),
      ($a$                                  AND gr.last_at > now() - interval '14 days'
      WHERE (gr.attacker_id IS NOT NULL
             OR (tp.galaxy = v_main.galaxy AND abs(tp.solar_system - v_main.solar_system) <= 40))$a$,
       $a$                                  AND gr.last_at > now() - interval '14 days'
      CROSS JOIN LATERAL (SELECT min(CASE WHEN tp.galaxy = op.galaxy THEN abs(tp.solar_system - op.solar_system)
                                          ELSE 500 + 100 * abs(tp.galaxy - op.galaxy) + abs(tp.solar_system - op.solar_system) END) AS dist
                          FROM planets op WHERE op.user_id = p_bot AND op.planet_type = 'planet' AND NOT op.is_destroyed
                            AND (v_kind = 'npc' OR COALESCE(op.autopilot_enabled, true))) dd
      WHERE (gr.attacker_id IS NOT NULL OR dd.dist <= 40)$a$),
      ($a$ORDER BY (gr.attacker_id IS NULL), abs(tp.galaxy - v_main.galaxy), abs(tp.solar_system - v_main.solar_system) LIMIT 25) s;$a$,
       $a$ORDER BY (gr.attacker_id IS NULL), dd.dist LIMIT 40) s;$a$),
      ($a$AND created_at > now() - interval '24 hours' ORDER BY created_at DESC LIMIT 6) br;$a$,
       $a$AND created_at > now() - interval '24 hours' ORDER BY created_at DESC LIMIT 20) br;$a$),
      ($a$'cargo', st.cargo_capacity, 'attack', st.weapon_power, 'speed', st.base_speed)$a$,
       $a$'cargo', st.cargo_capacity, 'attack', st.weapon_power, 'speed', st.base_speed, 'fuel', st.fuel_consumption)$a$),
      ($a$    'recent_battles', v_battles,
$a$,
       $a$    'recent_battles', v_battles,
    'fleet_speed', get_fleet_speed(),
    'unit_costs', (SELECT jsonb_object_agg(code, c) FROM (
                     SELECT st.code, jsonb_build_array(st.metal_cost, st.crystal_cost) AS c FROM ship_types st
                     UNION ALL
                     SELECT dt.code, jsonb_build_array(dt.metal_cost, dt.crystal_cost) FROM defense_types dt) uc),
    'rapid_fire', (SELECT jsonb_object_agg(st.code, st.rapid_fire) FROM ship_types st
                   WHERE jsonb_typeof(st.rapid_fire) = 'object' AND st.rapid_fire <> '{}'::jsonb),
    'fleet_debris', COALESCE((SELECT COALESCE(aps.fleet_debris_ratio, 30) / 100.0 FROM admin_speed_settings aps WHERE aps.id = 1), 0.3),
    'defense_debris', COALESCE((SELECT COALESCE(aps.defense_debris_ratio, 0) / 100.0 FROM admin_speed_settings aps WHERE aps.id = 1), 0),
    'debris', (SELECT COALESCE(jsonb_agg(jsonb_build_object('coords', format('%s:%s:%s', q.galaxy, q.solar_system, q.position),
                                                            'metal', floor(q.metal), 'crystal', floor(q.crystal))), '[]'::jsonb)
               FROM (SELECT df.* FROM debris_fields df
                     WHERE COALESCE(df.metal, 0) + COALESCE(df.crystal, 0) >= 10000 AND df.position BETWEEN 1 AND 15
                       AND EXISTS (SELECT 1 FROM planets op WHERE op.user_id = p_bot AND op.planet_type = 'planet' AND NOT op.is_destroyed
                                     AND (v_kind = 'npc' OR COALESCE(op.autopilot_enabled, true))
                                     AND op.galaxy = df.galaxy AND abs(op.solar_system - df.solar_system) <= 40)
                     ORDER BY df.metal + df.crystal DESC LIMIT 12) q),
$a$)
    ) v(a, b) LOOP
      IF (length(d) - length(replace(d, r.a, ''))) / length(r.a) <> 1 THEN
        RAISE EXCEPTION 'npc_ai_snapshot: no coincide: %', left(r.a, 80);
      END IF;
      d := replace(d, r.a, r.b);
    END LOOP;
    EXECUTE d;
  END IF;

  -- ---------------- ejecutar
  d := replace(pg_get_functiondef('public.npc_ai_exec(uuid,jsonb)'::regprocedure), E'\r', '');
  IF position('[SAQUEO1]' in d) = 0 THEN
    FOR r IN SELECT * FROM (VALUES
      ($a$IF v_type IN ('espionage', 'attack', 'colonize', 'deploy', 'transport') THEN$a$,
       $a$IF v_type IN ('espionage', 'attack', 'colonize', 'deploy', 'transport', 'recycle') THEN$a$),
      ($a$  ELSIF v_type = 'colonize' THEN
$a$,
       $a$  ELSIF v_type = 'recycle' THEN
    -- [SAQUEO1] Recicladores propios a un campo de escombros que existe.
    v_qty := CASE WHEN (p_action->'ships'->>'recycler') ~ '^\d{1,7}$' THEN (p_action->'ships'->>'recycler')::int ELSE 0 END;
    IF v_qty < 1 THEN
      v_res := jsonb_build_object('success', false, 'error', 'sin recicladores');
    ELSIF NOT EXISTS (SELECT 1 FROM debris_fields df WHERE df.galaxy = v_g AND df.solar_system = v_s AND df.position = v_p
                        AND COALESCE(df.metal, 0) + COALESCE(df.crystal, 0) >= 1000) THEN
      v_res := jsonb_build_object('success', false, 'error', 'ya no hay escombros');
    ELSE
      SELECT id INTO v_id FROM ship_types WHERE code = 'recycler';
      PERFORM _npc_ai_as_bot(p_bot, 'secure_send_fleet');
      v_res := secure_send_fleet(v_planet, v_g, v_s, v_p, 'recycle',
                 jsonb_build_array(jsonb_build_object('ship_type_id', v_id, 'quantity', v_qty)), 0, 0, 0, 100, 'planet', NULL);
    END IF;

  ELSIF v_type = 'colonize' THEN
$a$),
      ($a$WHEN 'transport' THEN 'transport_sent' ELSE v_type END$a$,
       $a$WHEN 'transport' THEN 'transport_sent' WHEN 'recycle' THEN 'transport_sent' ELSE v_type END$a$)
    ) v(a, b) LOOP
      IF (length(d) - length(replace(d, r.a, ''))) / length(r.a) <> 1 THEN
        RAISE EXCEPTION 'npc_ai_exec: no coincide: %', left(r.a, 80);
      END IF;
      d := replace(d, r.a, r.b);
    END LOOP;
    EXECUTE d;
  END IF;
END $mig$;
