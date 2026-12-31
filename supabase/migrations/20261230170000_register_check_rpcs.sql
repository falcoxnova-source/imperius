-- [REGFIX1] El registro leia la tabla profiles como visitante; al cerrarla (ANONCLOSE1) dejo de funcionar.
-- Dos funciones minimas sustituyen esas lecturas: "nombre ocupado" (si/no) y nombre de quien invita con su codigo.
-- No abren ninguna tabla ni devuelven otros datos.
CREATE OR REPLACE FUNCTION public.register_username_taken(p_username text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  SELECT length(btrim(COALESCE(p_username, ''))) BETWEEN 1 AND 60
     AND EXISTS (SELECT 1 FROM profiles WHERE username = btrim(p_username));
$$;
CREATE OR REPLACE FUNCTION public.register_referrer_name(p_code text)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  SELECT username FROM profiles
   WHERE length(btrim(COALESCE(p_code, ''))) BETWEEN 4 AND 40 AND referral_code = upper(btrim(p_code)) LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.register_username_taken(text), public.register_referrer_name(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.register_username_taken(text), public.register_referrer_name(text) TO anon, authenticated;
