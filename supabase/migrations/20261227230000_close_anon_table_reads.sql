-- [ANONCLOSE1] Un visitante sin cuenta no lee ninguna tabla ni vista. La web publica solo usa RPC con permiso propio.
DO $m$ DECLARE r record; c text; BEGIN
  REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
  REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;
  FOR r IN SELECT c2.oid::regclass AS t, string_agg(DISTINCT quote_ident(a.attname), ',') AS cols
           FROM pg_attribute a JOIN pg_class c2 ON c2.oid = a.attrelid, aclexplode(a.attacl) x
           WHERE c2.relnamespace = 'public'::regnamespace AND x.grantee = 'anon'::regrole GROUP BY c2.oid LOOP
    EXECUTE format('REVOKE ALL (%s) ON %s FROM anon', r.cols, r.t);
  END LOOP;
END $m$;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON TABLES FROM anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON SEQUENCES FROM anon;
-- La raiz de la API deja de listar los nombres de tablas y funciones.
ALTER ROLE authenticator SET pgrst.openapi_mode = 'disabled';
-- GraphQL no se usa y tambien dejaba ver la lista (igual que en Xnova).
REVOKE USAGE ON SCHEMA graphql_public FROM PUBLIC, anon, authenticated;
