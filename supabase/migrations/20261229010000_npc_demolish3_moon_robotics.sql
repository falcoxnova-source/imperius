-- [CAMPOS1] En una luna llena sin almacenes ni phalanx, el cerebro puede bajar 1 nivel de la fabrica de robots
-- para que quepa la base lunar. Solo cambia la lista permitida de la accion 'demolish' (la robotica, solo en lunas).
DO $mig$
DECLARE d text := pg_get_functiondef('public.npc_ai_exec(uuid,jsonb)'::regprocedure);
  a text := 'IF NOT (p_action->>''code'') = ANY (ARRAY[''sensor_phalanx'', ''deuterium_tank'', ''crystal_storage'', ''metal_storage'']) THEN';
  b text := 'IF NOT ((p_action->>''code'') = ANY (ARRAY[''sensor_phalanx'', ''deuterium_tank'', ''crystal_storage'', ''metal_storage'']) OR (p_action->>''code'' = ''robotics_factory'' AND v_planet_row.planet_type = ''moon'')) THEN';
BEGIN
  IF position(b in d) > 0 THEN RETURN; END IF;
  IF position(a in d) = 0 THEN RAISE EXCEPTION 'npc_ai_exec: no coincide'; END IF;
  EXECUTE replace(d, a, b);
END $mig$;
