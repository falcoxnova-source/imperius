-- [DEMOL1] npc_ai_exec acepta la accion 'demolish': el cerebro desmonta lo menos importante
-- cuando el planeta o la luna no tiene campos libres (el juego no deja construir sin campo).
-- Solo cambia esa rama: el resto de la funcion queda igual. Se llama a la misma RPC del juego
-- (secure_demolish_building) que usa un jugador; la lista de edificios permitidos es fija.
DO $mig$
DECLARE
  d text;
  a text := '  ELSIF v_type = ''research'' THEN';
  n text := $new$  ELSIF v_type = 'demolish' THEN
    -- [DEMOL1] Solo lo menos importante; el juego valida que no haya obra en curso.
    IF NOT (p_action->>'code') = ANY (ARRAY['sensor_phalanx', 'deuterium_tank', 'crystal_storage', 'metal_storage']) THEN
      v_res := jsonb_build_object('success', false, 'error', 'edificio no permitido para desmontar');
    ELSE
      SELECT id INTO v_id FROM building_types WHERE code = p_action->>'code';
      PERFORM _npc_ai_as_bot(p_bot, 'secure_demolish_building');
      v_res := secure_demolish_building(v_planet, v_id);
    END IF;

$new$;
BEGIN
  d := pg_get_functiondef('public.npc_ai_exec(uuid,jsonb)'::regprocedure);
  IF position('demolish' in d) > 0 THEN RETURN; END IF;
  IF (length(d) - length(replace(d, a, ''))) / length(a) <> 1 THEN
    RAISE EXCEPTION 'npc_ai_exec: ancla no encontrada o repetida';
  END IF;
  EXECUTE replace(d, a, n || a);
END $mig$;
