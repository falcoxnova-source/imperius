-- [DEMOL2] La foto de cada luna trae sus almacenes y su capacidad, para que el cerebro pueda
-- desmontar un almacén casi vacío cuando la luna no tiene campo libre. Solo se tocan 2 cosas de
-- npc_ai_snapshot: la lista de edificios de la luna y la capacidad de almacenamiento de la luna.
DO $mig$
DECLARE
  d text;
  a1 text := 'WHERE bt.code IN (''lunar_base'', ''sensor_phalanx'', ''robotics_factory'') -- [NPCMOON2]';
  b1 text := 'WHERE bt.code IN (''lunar_base'', ''sensor_phalanx'', ''robotics_factory'', ''metal_storage'', ''crystal_storage'', ''deuterium_tank'') -- [NPCMOON2][DEMOL2]';
BEGIN
  d := pg_get_functiondef('public.npc_ai_snapshot(uuid)'::regprocedure);
  IF position('[DEMOL2]' in d) > 0 THEN RETURN; END IF;
  IF (length(d) - length(replace(d, a1, ''))) / length(a1) <> 1 THEN
    RAISE EXCEPTION 'npc_ai_snapshot: ancla de edificios de luna no encontrada o repetida';
  END IF;
  d := replace(d, a1, b1);
  -- Capacidad de almacenamiento de la luna (misma forma que en el planeta).
  IF (SELECT count(*) FROM regexp_matches(d, '''deuterium'', floor\(COALESCE\(v_res\.deuterium, 0\)\)\),\s*''buildings'', v_items,', 'g')) <> 1 THEN
    RAISE EXCEPTION 'npc_ai_snapshot: ancla de recursos de luna no encontrada o repetida';
  END IF;
  d := regexp_replace(d,
    '(''deuterium'', floor\(COALESCE\(v_res\.deuterium, 0\)\)\)),(\s*)''buildings'', v_items,',
    E'\\1,\\2''storage'', jsonb_build_object(''metal'', floor(COALESCE(v_res.metal_storage, 0)), ''crystal'', floor(COALESCE(v_res.crystal_storage, 0)), ''deuterium'', floor(COALESCE(v_res.deuterium_storage, 0))),\\2''buildings'', v_items,');
  EXECUTE d;
END $mig$;
