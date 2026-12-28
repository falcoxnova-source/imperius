-- [COMERCIAL1] Rol "comercial": solo crea rifas y envia comunicados. El admin lo da o lo quita por nombre exacto.
-- No abre/cierra/sortea/borra rifas ni toca nada mas del panel. No puede poner TUNG como premio: es dinero retirable.
CREATE TABLE IF NOT EXISTS public.commercial_staff (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  granted_by uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.commercial_staff ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.commercial_staff FROM PUBLIC, anon, authenticated, authenticator, service_role;

-- Admin, o comercial no baneado. La usan tambien los servicios de email, Telegram y traduccion.
CREATE OR REPLACE FUNCTION public._comm_can(p_user uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  SELECT COALESCE((
    SELECT COALESCE(p.is_admin, false)
        OR (NOT COALESCE(p.is_banned, false) AND EXISTS (SELECT 1 FROM commercial_staff c WHERE c.user_id = p.id))
    FROM profiles p WHERE p.id = p_user), false);
$$;
REVOKE ALL ON FUNCTION public._comm_can(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public._comm_can(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.is_current_user_commercial()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  SELECT public._comm_can(auth.uid());
$$;
REVOKE ALL ON FUNCTION public.is_current_user_commercial() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.is_current_user_commercial() TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_list_commercial_staff()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
  IF NOT COALESCE((SELECT is_admin FROM profiles WHERE id = auth.uid()), false) THEN
    RETURN jsonb_build_object('success', false, 'error', 'No autorizado');
  END IF;
  RETURN jsonb_build_object('success', true, 'items', COALESCE((
    SELECT jsonb_agg(jsonb_build_object('user_id', p.id, 'username', p.username, 'is_banned', COALESCE(p.is_banned, false),
                                        'has_2fa', COALESCE(p.two_factor_login_enabled, false)) ORDER BY c.created_at)
      FROM commercial_staff c JOIN profiles p ON p.id = c.user_id), '[]'::jsonb));
END $$;
REVOKE ALL ON FUNCTION public.admin_list_commercial_staff() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_list_commercial_staff() TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_set_commercial(p_username text, p_enabled boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_admin uuid := auth.uid(); r record; n integer; v_name text := btrim(COALESCE(p_username, ''));
BEGIN
  IF NOT COALESCE((SELECT is_admin FROM profiles WHERE id = v_admin), false) THEN
    RETURN jsonb_build_object('success', false, 'error', 'No autorizado');
  END IF;
  IF p_enabled IS NULL OR v_name = '' THEN RETURN jsonb_build_object('success', false, 'error', 'Escribe el nombre del usuario'); END IF;
  SELECT count(*) INTO n FROM profiles WHERE username = v_name;
  IF n <> 1 THEN
    RETURN jsonb_build_object('success', false, 'error', CASE WHEN n = 0
      THEN 'No existe ese usuario. Escribe el nombre exacto, con sus mayusculas.' ELSE 'Hay varias cuentas con ese nombre.' END);
  END IF;
  SELECT id, username, is_admin, is_bot, is_banned INTO r FROM profiles WHERE username = v_name;
  IF NOT p_enabled THEN
    DELETE FROM commercial_staff WHERE user_id = r.id;
    RETURN jsonb_build_object('success', true, 'username', r.username);
  END IF;
  IF COALESCE(r.is_admin, false) THEN RETURN jsonb_build_object('success', false, 'error', 'Ese usuario ya es administrador'); END IF;
  IF COALESCE(r.is_bot, false) OR COALESCE(r.is_banned, false) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Esa cuenta es un NPC o esta baneada');
  END IF;
  INSERT INTO commercial_staff (user_id, granted_by) VALUES (r.id, v_admin) ON CONFLICT (user_id) DO NOTHING;
  RETURN jsonb_build_object('success', true, 'username', r.username);
END $$;
REVOKE ALL ON FUNCTION public.admin_set_commercial(text, boolean) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_set_commercial(text, boolean) TO authenticated;

-- Se cambia SOLO el control de permiso de estas 4 funciones; el resto queda identico.
DO $mig$
DECLARE f record; d text; o text;
BEGIN
  FOR f IN SELECT oid, proname FROM pg_proc WHERE pronamespace = 'public'::regnamespace
           AND proname IN ('admin_create_raffle', 'admin_list_raffles', 'admin_raffle_catalog', 'send_broadcast_message') LOOP
    d := pg_get_functiondef(f.oid);
    CONTINUE WHEN position('_comm_can' in d) > 0;
    o := d;
    d := replace(d, 'IF NOT COALESCE((SELECT is_admin FROM profiles WHERE id = auth.uid()), false) THEN', 'IF NOT public._comm_can(auth.uid()) THEN');
    d := replace(d, 'IF NOT EXISTS (SELECT 1 FROM profiles WHERE id = v_admin_id AND is_admin = true) THEN', 'IF NOT public._comm_can(v_admin_id) THEN');
    d := replace(d, 'IF NOT COALESCE((SELECT is_admin FROM profiles WHERE id = v_admin), false) THEN', 'IF NOT public._comm_can(v_admin) THEN');
    -- El TUNG es dinero retirable: solo el admin lo pone como premio.
    d := replace(d, 'ELSIF v_type = ''tung'' THEN', $a$ELSIF v_type = 'tung' THEN
      -- [COMERCIAL1]
      IF NOT COALESCE((SELECT is_admin FROM profiles WHERE id = v_admin), false) THEN RAISE EXCEPTION 'Los premios en TUNG solo los puede poner el administrador'; END IF;$a$);
    IF position('_comm_can' in d) = 0 OR (f.proname = 'admin_create_raffle' AND position('[COMERCIAL1]' in d) = 0) THEN
      RAISE EXCEPTION '%: no coincide', f.proname;
    END IF;
    EXECUTE d;
  END LOOP;
  IF (SELECT count(*) FROM pg_proc WHERE pronamespace = 'public'::regnamespace AND prosrc LIKE '%_comm_can(%'
        AND proname IN ('admin_create_raffle', 'admin_list_raffles', 'admin_raffle_catalog', 'send_broadcast_message')) <> 4 THEN
    RAISE EXCEPTION 'faltan funciones por cambiar';
  END IF;
END $mig$;
