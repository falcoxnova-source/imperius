-- [MULTI1] Detector de multicuentas: apunta la IP real y el dispositivo de cada cuenta y los agrupa para el admin.
CREATE TABLE IF NOT EXISTS public.account_access (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('ip','device')),
  value text NOT NULL CHECK (length(value) <= 64),
  first_seen timestamptz NOT NULL DEFAULT now(),
  last_seen timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, kind, value));
CREATE INDEX IF NOT EXISTS account_access_value ON public.account_access (kind, value);
ALTER TABLE public.account_access ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.account_access FROM PUBLIC, anon, authenticated;

-- IP que ve nuestro servidor: se lee desde el final, porque el principio de la cabecera lo puede inventar el visitante.
CREATE OR REPLACE FUNCTION public._client_ip() RETURNS text
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $f$
DECLARE a text[]; ip inet; i int;
BEGIN
  a := string_to_array(current_setting('request.headers', true)::json->>'x-forwarded-for', ',');
  FOR i IN REVERSE COALESCE(array_length(a, 1), 0)..1 LOOP
    ip := trim(a[i])::inet;
    CONTINUE WHEN ip <<= '10.0.0.0/8' OR ip <<= '172.16.0.0/12' OR ip <<= '192.168.0.0/16' OR ip <<= '127.0.0.0/8' OR ip <<= '::1' OR ip <<= 'fc00::/7';
    RETURN CASE family(ip) WHEN 4 THEN host(ip) ELSE network(set_masklen(ip, 64))::text END;
  END LOOP;
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN RETURN NULL;
END $f$;

CREATE OR REPLACE FUNCTION public._note_access(p_kind text, p_value text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
BEGIN
  IF auth.uid() IS NULL OR p_value IS NULL THEN RETURN; END IF;
  INSERT INTO account_access AS x (user_id, kind, value) VALUES (auth.uid(), p_kind, p_value)
  ON CONFLICT (user_id, kind, value) DO UPDATE SET last_seen = now() WHERE x.last_seen < now() - interval '10 minutes';
EXCEPTION WHEN OTHERS THEN NULL; -- nunca debe estropear el juego
END $f$;

CREATE OR REPLACE FUNCTION public.track_device(p_device text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
BEGIN
  IF auth.uid() IS NULL OR p_device IS NULL OR p_device !~ '^[A-Za-z0-9_-]{16,64}$' THEN RETURN; END IF;
  IF (SELECT count(*) FROM account_access WHERE user_id = auth.uid() AND kind = 'device' AND value <> p_device) >= 30 THEN RETURN; END IF;
  PERFORM _note_access('device', p_device);
END $f$;

DO $m$ DECLARE d text := replace(pg_get_functiondef('public.heartbeat()'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('MULTI1' IN d) = 0 THEN
    IF position('  RETURN jsonb_build_object(''ok'', true' IN d) = 0 THEN RAISE EXCEPTION 'heartbeat: texto no encontrado'; END IF;
    EXECUTE replace(d, '  RETURN jsonb_build_object(''ok'', true', E'  PERFORM public._note_access(''ip'', public._client_ip()); -- [MULTI1]\n  RETURN jsonb_build_object(''ok'', true');
  END IF;
  d := replace(pg_get_functiondef('public.log_login_session(text,text,text,text)'::regprocedure), E'\r\n', E'\n');
  IF position('MULTI1' IN d) = 0 THEN
    IF position('  v_real_ip := TRIM(v_real_ip);' IN d) = 0 THEN RAISE EXCEPTION 'log_login_session: texto no encontrado'; END IF;
    EXECUTE replace(d, '  v_real_ip := TRIM(v_real_ip);', '  v_real_ip := COALESCE(public._client_ip(), ''unknown''); -- [MULTI1] la cabecera se podia falsificar');
  END IF;
END $m$;

CREATE OR REPLACE FUNCTION public.admin_get_multi_accounts(p_days integer DEFAULT 30) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
DECLARE r jsonb; v_from timestamptz := now() - make_interval(days => LEAST(GREATEST(COALESCE(p_days, 30), 1), 90));
BEGIN
  IF NOT EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_admin) THEN RAISE EXCEPTION 'Access denied'; END IF;
  DELETE FROM account_access WHERE last_seen < now() - interval '90 days';
  WITH k AS (
    SELECT a.kind, a.value, array_agg(a.user_id ORDER BY a.user_id) us, max(a.last_seen) seen
    FROM account_access a JOIN profiles p ON p.id = a.user_id AND NOT COALESCE(p.is_bot, false)
    WHERE a.last_seen >= v_from GROUP BY 1, 2 HAVING count(*) > 1),
  s AS (SELECT DISTINCT us FROM k),
  g AS (SELECT us FROM s WHERE NOT EXISTS (SELECT 1 FROM s b WHERE b.us @> s.us AND b.us <> s.us)),
  e AS (SELECT g.us, count(*) FILTER (WHERE k.kind = 'ip') ips, count(*) FILTER (WHERE k.kind = 'device') devs, max(k.seen) seen,
      (array_agg(k.value ORDER BY k.seen DESC) FILTER (WHERE k.kind = 'ip'))[1:5] ip_list
    FROM g JOIN k ON k.us <@ g.us GROUP BY g.us),
  o AS (SELECT e.*, md5(array_to_string(e.us, ',')) id, CASE WHEN devs > 0 THEN 'alta' WHEN ips >= 2 THEN 'media' ELSE 'baja' END lvl,
      (SELECT jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'rank', NULLIF(p.rank_position, 0), 'points', p.points_total,
          'is_banned', COALESCE(p.is_banned, false), 'is_admin', COALESCE(p.is_admin, false), 'created_at', p.created_at, 'last_activity', p.last_activity,
          'same_device', EXISTS (SELECT 1 FROM k WHERE k.kind = 'device' AND k.us <@ e.us AND p.id = ANY (k.us)),
          'referred_by', (SELECT q.username FROM profiles q WHERE q.id = p.referred_by AND q.id = ANY (e.us)))
        ORDER BY COALESCE(p.points_total, 0) DESC, p.created_at) FROM profiles p WHERE p.id = ANY (e.us)) accounts,
      (SELECT min(NULLIF(p.rank_position, 0)) FROM profiles p WHERE p.id = ANY (e.us)) best
    FROM e)
  SELECT jsonb_build_object('success', true, 'groups', COALESCE(jsonb_agg(jsonb_build_object('id', id, 'level', lvl, 'ips', ips, 'ip_list', ip_list, 'devices', devs, 'last_seen', seen, 'accounts', accounts)
      ORDER BY array_length(us, 1) DESC, CASE lvl WHEN 'alta' THEN 0 WHEN 'media' THEN 1 ELSE 2 END, best NULLS LAST), '[]'::jsonb),
    'tracked', (SELECT count(DISTINCT user_id) FROM account_access WHERE last_seen >= v_from)) INTO r
  FROM (SELECT * FROM o ORDER BY array_length(us, 1) DESC, best NULLS LAST LIMIT 300) o;
  RETURN r;
END $f$;

REVOKE ALL ON FUNCTION public._client_ip(), public._note_access(text,text), public.track_device(text), public.admin_get_multi_accounts(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.track_device(text), public.admin_get_multi_accounts(integer) TO authenticated;

-- Arranque con las IP de las sesiones abiertas que ya guarda el sistema de acceso
INSERT INTO public.account_access (user_id, kind, value, first_seen, last_seen)
SELECT s.user_id, 'ip', CASE family(s.ip) WHEN 4 THEN host(s.ip) ELSE network(set_masklen(s.ip, 64))::text END, min(s.created_at), max(COALESCE(s.updated_at, s.created_at))
FROM auth.sessions s JOIN public.profiles p ON p.id = s.user_id
WHERE s.ip IS NOT NULL AND NOT (s.ip <<= '10.0.0.0/8' OR s.ip <<= '172.16.0.0/12' OR s.ip <<= '127.0.0.0/8') GROUP BY 1, 3
ON CONFLICT DO NOTHING;
