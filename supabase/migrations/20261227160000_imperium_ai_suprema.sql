-- [IASUP1] IA suprema de Imperium (Sol Invictus): copia del cerebro Pro+ de XNova. Generado por _trabajo_local/iapro/build.py
-- Ningun jugador escribe en estas tablas; el agente entra con un rol que solo puede ejecutar 5 funciones.
SET LOCAL check_function_bodies = off;

CREATE TABLE public.npc_ai_actions (
    id bigint NOT NULL,
    bot_id uuid NOT NULL,
    action jsonb NOT NULL,
    result jsonb,
    success boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE SEQUENCE public.npc_ai_actions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;
ALTER SEQUENCE public.npc_ai_actions_id_seq OWNED BY public.npc_ai_actions.id;
CREATE TABLE public.npc_ai_bots (
    bot_id uuid NOT NULL,
    enabled boolean DEFAULT true NOT NULL,
    mode text DEFAULT 'shadow'::text NOT NULL,
    personality text DEFAULT 'balanced'::text NOT NULL,
    memory text DEFAULT ''::text NOT NULL,
    next_run_at timestamp with time zone DEFAULT now() NOT NULL,
    last_run_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    kind text DEFAULT 'npc'::text NOT NULL,
    last_fp text,
    CONSTRAINT npc_ai_bots_kind_check CHECK ((kind = ANY (ARRAY['npc'::text, 'pro'::text]))),
    CONSTRAINT npc_ai_bots_mode_check CHECK ((mode = ANY (ARRAY['shadow'::text, 'live'::text]))),
    CONSTRAINT npc_ai_bots_personality_check CHECK ((personality = ANY (ARRAY['balanced'::text, 'miner'::text, 'military'::text, 'research'::text, 'defensive'::text, 'raider'::text])))
);
CREATE TABLE public.npc_ai_decisions (
    id bigint NOT NULL,
    bot_id uuid NOT NULL,
    mode text NOT NULL,
    reasoning text,
    actions jsonb DEFAULT '[]'::jsonb NOT NULL,
    results jsonb DEFAULT '[]'::jsonb NOT NULL,
    tokens_in integer,
    tokens_out integer,
    error text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE SEQUENCE public.npc_ai_decisions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;
ALTER SEQUENCE public.npc_ai_decisions_id_seq OWNED BY public.npc_ai_decisions.id;
CREATE TABLE public.npc_ai_grudges (
    bot_id uuid NOT NULL,
    attacker_id uuid NOT NULL,
    hits integer DEFAULT 1 NOT NULL,
    last_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.npc_ai_intel (
    player_id uuid NOT NULL,
    beat_us integer DEFAULT 0 NOT NULL,
    we_repelled integer DEFAULT 0 NOT NULL,
    repelled_us integer DEFAULT 0 NOT NULL,
    last_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.npc_ai_learn (
    bot_id uuid NOT NULL,
    defense_bias numeric DEFAULT 0 NOT NULL,
    raid_bias numeric DEFAULT 0 NOT NULL,
    evac_margin numeric DEFAULT 1 NOT NULL,
    won integer DEFAULT 0 NOT NULL,
    lost integer DEFAULT 0 NOT NULL,
    raids_ok integer DEFAULT 0 NOT NULL,
    raids_bad integer DEFAULT 0 NOT NULL,
    last_battle_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.npc_ai_runtime (
    id smallint DEFAULT 1 NOT NULL,
    stats jsonb DEFAULT '{}'::jsonb NOT NULL,
    updated_at timestamp with time zone,
    CONSTRAINT npc_ai_runtime_id_check CHECK ((id = 1))
);
ALTER TABLE ONLY public.npc_ai_actions ALTER COLUMN id SET DEFAULT nextval('public.npc_ai_actions_id_seq'::regclass);
ALTER TABLE ONLY public.npc_ai_decisions ALTER COLUMN id SET DEFAULT nextval('public.npc_ai_decisions_id_seq'::regclass);
ALTER TABLE ONLY public.npc_ai_actions
    ADD CONSTRAINT npc_ai_actions_pkey PRIMARY KEY (id);
ALTER TABLE ONLY public.npc_ai_bots
    ADD CONSTRAINT npc_ai_bots_pkey PRIMARY KEY (bot_id);
ALTER TABLE ONLY public.npc_ai_decisions
    ADD CONSTRAINT npc_ai_decisions_pkey PRIMARY KEY (id);
ALTER TABLE ONLY public.npc_ai_grudges
    ADD CONSTRAINT npc_ai_grudges_pkey PRIMARY KEY (bot_id, attacker_id);
ALTER TABLE ONLY public.npc_ai_intel
    ADD CONSTRAINT npc_ai_intel_pkey PRIMARY KEY (player_id);
ALTER TABLE ONLY public.npc_ai_learn
    ADD CONSTRAINT npc_ai_learn_pkey PRIMARY KEY (bot_id);
ALTER TABLE ONLY public.npc_ai_runtime
    ADD CONSTRAINT npc_ai_runtime_pkey PRIMARY KEY (id);
CREATE INDEX npc_ai_actions_bot_idx ON public.npc_ai_actions USING btree (bot_id, created_at DESC);
CREATE INDEX npc_ai_bots_due_idx ON public.npc_ai_bots USING btree (enabled, next_run_at);
CREATE INDEX npc_ai_decisions_bot_idx ON public.npc_ai_decisions USING btree (bot_id, created_at DESC);
CREATE INDEX npc_ai_decisions_created_idx ON public.npc_ai_decisions USING btree (created_at DESC);
ALTER TABLE ONLY public.npc_ai_actions
    ADD CONSTRAINT npc_ai_actions_bot_id_fkey FOREIGN KEY (bot_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.npc_ai_bots
    ADD CONSTRAINT npc_ai_bots_bot_id_fkey FOREIGN KEY (bot_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.npc_ai_decisions
    ADD CONSTRAINT npc_ai_decisions_bot_id_fkey FOREIGN KEY (bot_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.npc_ai_grudges
    ADD CONSTRAINT npc_ai_grudges_attacker_id_fkey FOREIGN KEY (attacker_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.npc_ai_grudges
    ADD CONSTRAINT npc_ai_grudges_bot_id_fkey FOREIGN KEY (bot_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.npc_ai_intel
    ADD CONSTRAINT npc_ai_intel_player_id_fkey FOREIGN KEY (player_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.npc_ai_learn
    ADD CONSTRAINT npc_ai_learn_bot_id_fkey FOREIGN KEY (bot_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE public.npc_ai_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.npc_ai_bots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.npc_ai_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.npc_ai_grudges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.npc_ai_intel ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.npc_ai_learn ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.npc_ai_runtime ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.npc_ai_actions, public.npc_ai_bots, public.npc_ai_decisions, public.npc_ai_grudges, public.npc_ai_intel, public.npc_ai_learn, public.npc_ai_runtime FROM PUBLIC, anon, authenticated, authenticator;
REVOKE ALL ON SEQUENCE public.npc_ai_actions_id_seq, public.npc_ai_decisions_id_seq FROM PUBLIC, anon, authenticated, authenticator;

CREATE OR REPLACE FUNCTION public._autopilot_pro_active(p_user uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT EXISTS (SELECT 1 FROM user_officers uo JOIN officer_types ot ON ot.id = uo.officer_type_id
                 WHERE uo.user_id = p_user AND ot.code = 'android_pro' AND uo.expires_at > now());
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_allowed(p_kind text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  SELECT CASE p_kind
    WHEN 'building' THEN ARRAY['metal_mine','crystal_mine','deuterium_synthesizer','solar_plant','fusion_reactor',
      'metal_storage','crystal_storage','deuterium_tank','robotics_factory','nanite_factory','shipyard','research_lab',
      'university','terraformer']
    WHEN 'ship' THEN ARRAY['small_cargo','large_cargo','recycler','espionage_probe','solar_satellite',
      'light_fighter','heavy_fighter','cruiser','battleship','battlecruiser','bomber','destroyer','colony_ship','deathstar',
      'nova','destruccion_masiva']
    WHEN 'defense' THEN ARRAY['rocket_launcher','light_laser','heavy_laser','gauss_cannon','ion_cannon',
      'plasma_turret','small_shield_dome','large_shield_dome']
    ELSE ARRAY[]::text[] END;
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_as_bot(p_bot uuid, p_rpc text)
 RETURNS void
 LANGUAGE plpgsql
AS $function$
BEGIN
  PERFORM set_config('request.jwt.claims', json_build_object('sub', p_bot, 'role', 'authenticated')::text, true);
  PERFORM set_config('request.path', '/rpc/' || p_rpc, true);
END;
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_clear_session()
 RETURNS void
 LANGUAGE plpgsql
AS $function$
BEGIN
  PERFORM set_config('request.jwt.claims', '', true);
  PERFORM set_config('request.path', '', true);
END;
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_fp(p_user uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT concat_ws('|',
    (SELECT count(*) FROM building_queue bq JOIN planets pl ON pl.id = bq.planet_id WHERE pl.user_id = p_user),
    (SELECT count(*) FROM shipyard_queue sq JOIN planets pl ON pl.id = sq.planet_id WHERE pl.user_id = p_user),
    (SELECT count(*) FROM user_technologies WHERE user_id = p_user AND is_researching),
    (SELECT count(*) FROM fleets WHERE user_id = p_user AND NOT is_completed AND mission_type <> 'espionage'),
    (SELECT count(*) FROM planets pl JOIN fleets f
       ON f.target_galaxy = pl.galaxy AND f.target_system = pl.solar_system AND f.target_position = pl.position
      AND f.target_type = 'planet'
     WHERE pl.user_id = p_user AND NOT pl.is_destroyed AND f.user_id <> p_user
       AND f.mission_type IN ('attack', 'espionage') AND NOT f.is_completed AND NOT f.is_returning AND f.arrival_time > now()),
    (SELECT count(*) FROM planets WHERE user_id = p_user AND NOT is_destroyed));
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_jsonb(p_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
BEGIN
  IF p_text IS NULL OR left(p_text, 1) <> '{' THEN RETURN NULL; END IF;
  RETURN p_text::jsonb;
EXCEPTION WHEN OTHERS THEN
  RETURN NULL;
END;
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_kind(p_user uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT CASE
    WHEN COALESCE(p.is_banned, false) THEN NULL
    WHEN COALESCE(p.is_bot, false) THEN
      CASE WHEN EXISTS (SELECT 1 FROM npc_ai_bots b WHERE b.bot_id = p.id AND b.enabled AND b.kind = 'npc') THEN 'npc' END
    WHEN COALESCE(p.autopilot_active, false) AND NOT COALESCE(p.vacation_mode, false)
         AND _autopilot_pro_active(p.id) THEN 'pro'
  END
  FROM profiles p WHERE p.id = p_user;
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_learn(p_bot uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_l npc_ai_learn%ROWTYPE;
  v_br record;
  v_days numeric;
  v_last timestamptz;
  v_other uuid;
  v_loot numeric;
BEGIN
  INSERT INTO npc_ai_learn(bot_id) VALUES (p_bot) ON CONFLICT (bot_id) DO NOTHING;
  SELECT * INTO v_l FROM npc_ai_learn WHERE bot_id = p_bot FOR UPDATE;

  -- Olvido gradual hacia lo neutral.
  v_days := LEAST(30, EXTRACT(epoch FROM (now() - v_l.updated_at)) / 86400.0);
  v_l.defense_bias := v_l.defense_bias * power(0.9, GREATEST(v_days, 0));
  v_l.raid_bias := v_l.raid_bias * power(0.9, GREATEST(v_days, 0));
  v_l.evac_margin := 1 + (v_l.evac_margin - 1) * power(0.9, GREATEST(v_days, 0));

  v_last := v_l.last_battle_at;
  FOR v_br IN
    SELECT br.* FROM battle_reports br
    WHERE (br.attacker_id = p_bot OR br.defender_id = p_bot)
      AND br.created_at > v_l.last_battle_at
      AND COALESCE(br.battle_type, 'attack') IN ('attack', 'acs')
    ORDER BY br.created_at LIMIT 50
  LOOP
    v_last := GREATEST(v_last, v_br.created_at);
    IF v_br.defender_id = p_bot THEN
      v_other := v_br.attacker_id;
      -- Memoria de rencor: quien nos atacó (gane o pierda) queda apuntado para devolver el golpe.
      IF v_other IS NOT NULL AND v_other <> p_bot THEN
        INSERT INTO npc_ai_grudges(bot_id, attacker_id, hits, last_at) VALUES (p_bot, v_other, 1, v_br.created_at)
        ON CONFLICT (bot_id, attacker_id) DO UPDATE
          SET hits = npc_ai_grudges.hits + 1, last_at = GREATEST(npc_ai_grudges.last_at, EXCLUDED.last_at);
      END IF;
      IF v_br.result = 'attacker_won' THEN
        v_l.lost := v_l.lost + 1;
        v_l.defense_bias := LEAST(0.6, v_l.defense_bias + 0.1);
        v_l.evac_margin := LEAST(2.0, v_l.evac_margin + 0.25);
        IF v_other IS NOT NULL AND v_other <> p_bot THEN
          INSERT INTO npc_ai_intel(player_id, beat_us, last_at) VALUES (v_other, 1, now())
          ON CONFLICT (player_id) DO UPDATE SET beat_us = npc_ai_intel.beat_us + 1, last_at = now();
        END IF;
      ELSIF v_br.result = 'defender_won' THEN
        v_l.won := v_l.won + 1;
        v_l.defense_bias := GREATEST(0, v_l.defense_bias - 0.02);
        v_l.evac_margin := GREATEST(1.0, v_l.evac_margin - 0.05);
        IF v_other IS NOT NULL AND v_other <> p_bot THEN
          INSERT INTO npc_ai_intel(player_id, we_repelled, last_at) VALUES (v_other, 1, now())
          ON CONFLICT (player_id) DO UPDATE SET we_repelled = npc_ai_intel.we_repelled + 1, last_at = now();
        END IF;
      ELSE
        v_l.evac_margin := LEAST(2.0, v_l.evac_margin + 0.1);
      END IF;
    ELSE
      v_other := v_br.defender_id;
      v_loot := COALESCE(v_br.loot_metal, 0) + COALESCE(v_br.loot_crystal, 0) + COALESCE(v_br.loot_deuterium, 0);
      -- [NPCAI11] pesos equilibrados: un saqueo bueno compensa un empate; perder la flota pesa mas.
      IF v_br.result = 'attacker_won' AND v_loot > 0 THEN
        v_l.raids_ok := v_l.raids_ok + 1;
        v_l.raid_bias := LEAST(1.0, v_l.raid_bias + CASE WHEN v_loot >= 50000 THEN 0.15 ELSE 0.1 END);
      ELSIF v_br.result = 'attacker_won' THEN
        v_l.raid_bias := GREATEST(-1.0, v_l.raid_bias - 0.05);  -- gano pero no habia nada que llevarse
      ELSE
        v_l.raids_bad := v_l.raids_bad + 1;
        v_l.raid_bias := GREATEST(-1.0, v_l.raid_bias - CASE WHEN v_br.result = 'draw' THEN 0.1 ELSE 0.25 END);
        IF v_other IS NOT NULL AND v_other <> p_bot THEN
          INSERT INTO npc_ai_intel(player_id, repelled_us, last_at) VALUES (v_other, 1, now())
          ON CONFLICT (player_id) DO UPDATE SET repelled_us = npc_ai_intel.repelled_us + 1, last_at = now();
        END IF;
      END IF;
    END IF;
  END LOOP;

  UPDATE npc_ai_learn SET
    defense_bias = round(v_l.defense_bias, 4), raid_bias = round(v_l.raid_bias, 4), evac_margin = round(v_l.evac_margin, 4),
    won = v_l.won, lost = v_l.lost, raids_ok = v_l.raids_ok, raids_bad = v_l.raids_bad,
    last_battle_at = v_last, updated_at = now()
  WHERE bot_id = p_bot;
END;
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_missing(p_validation jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'type', m->>'type',
           'code', CASE WHEN m->>'type' = 'technology'
                        THEN (SELECT code FROM technology_types WHERE name = m->>'name' LIMIT 1)
                        ELSE (SELECT code FROM building_types WHERE name = m->>'name' LIMIT 1) END,
           'current', CASE WHEN (m->>'current') ~ '^\d+$' THEN (m->>'current')::int ELSE 0 END,
           'required', CASE WHEN (m->>'required') ~ '^\d+$' THEN (m->>'required')::int ELSE 0 END)), '[]'::jsonb)
  FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_validation->'missing') = 'array'
                                 THEN p_validation->'missing' ELSE '[]'::jsonb END) m;
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_require_admin()
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT COALESCE((SELECT is_admin FROM profiles WHERE id = auth.uid()), false) THEN
    RAISE EXCEPTION 'Access denied: admin only';
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_setting(p_key text, p_default text)
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  SELECT COALESCE((SELECT NULLIF(value, '') FROM public.game_settings WHERE key = p_key), p_default);
$function$;

CREATE OR REPLACE FUNCTION public._npc_ai_sync_autopilot(p_bot uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_live boolean;
BEGIN
  SELECT b.enabled AND b.mode = 'live' AND _npc_ai_setting('npc_ai_enabled', 'false') = 'true'
         AND _npc_ai_setting('npc_ai_mode', 'shadow') = 'live'
    INTO v_live FROM npc_ai_bots b WHERE b.bot_id = p_bot;
  UPDATE planets SET autopilot_enabled = NOT COALESCE(v_live, false)
  WHERE user_id = p_bot AND EXISTS (SELECT 1 FROM profiles WHERE id = p_bot AND is_bot)
    AND autopilot_enabled IS DISTINCT FROM NOT COALESCE(v_live, false);
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_autopilot_pro_status(p_user_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM _npc_ai_require_admin();
  RETURN (SELECT COALESCE(jsonb_object_agg(uo.user_id, uo.expires_at), '{}'::jsonb)
          FROM user_officers uo JOIN officer_types ot ON ot.id = uo.officer_type_id AND ot.code = 'android_pro'
          WHERE uo.user_id = ANY ((COALESCE(p_user_ids, ARRAY[]::uuid[]))[1:500]) AND uo.expires_at > now());
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_npc_ai_decisions(p_bot uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM _npc_ai_require_admin();
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_build_object(
            'id', d.id, 'bot', p.username, 'mode', d.mode, 'reasoning', d.reasoning,
            'actions', d.actions, 'results', d.results, 'error', d.error,
            'tokens', COALESCE(d.tokens_in, 0) + COALESCE(d.tokens_out, 0), 'at', d.created_at) ORDER BY d.created_at DESC), '[]'::jsonb)
          FROM (SELECT * FROM npc_ai_decisions WHERE p_bot IS NULL OR bot_id = p_bot
                ORDER BY created_at DESC LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 200)) d
          JOIN profiles p ON p.id = d.bot_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_npc_ai_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM _npc_ai_require_admin();
  RETURN jsonb_build_object(
    'settings', jsonb_build_object(
      'enabled', _npc_ai_setting('npc_ai_enabled', 'false') = 'true',
      'mode', _npc_ai_setting('npc_ai_mode', 'shadow'),
      'interval_min', _npc_ai_setting('npc_ai_interval_min', '15')::int,
      'max_actions_per_cycle', _npc_ai_setting('npc_ai_max_actions_per_cycle', '5')::int,
      'max_actions_per_hour', _npc_ai_setting('npc_ai_max_actions_per_hour', '60')::int,
      'allow_attacks', _npc_ai_setting('npc_ai_allow_attacks', 'false') = 'true',
      'pro_enabled', _npc_ai_setting('autopilot_pro_enabled', 'true') = 'true',
      'pro_allow_raids', _npc_ai_setting('autopilot_pro_allow_raids', 'true') = 'true',
      'brain', 'rules'),
    'runtime', (SELECT jsonb_build_object('stats', r.stats, 'updated_at', r.updated_at,
                                          'online', r.updated_at > now() - interval '2 minutes')
                FROM npc_ai_runtime r WHERE r.id = 1),
    'activity', jsonb_build_object(
      'decisions_1h', (SELECT count(*) FROM npc_ai_decisions WHERE created_at > now() - interval '1 hour'),
      'actions_ok_1h', (SELECT count(*) FROM npc_ai_actions WHERE success AND created_at > now() - interval '1 hour'),
      'actions_fail_1h', (SELECT count(*) FROM npc_ai_actions WHERE NOT success AND created_at > now() - interval '1 hour')),
    'pro', jsonb_build_object(
      'licenses', (SELECT count(*) FROM user_officers uo JOIN officer_types ot ON ot.id = uo.officer_type_id
                   WHERE ot.code = 'android_pro' AND uo.expires_at > now()),
      'playing', (SELECT count(*) FROM npc_ai_bots WHERE kind = 'pro' AND enabled),
      'actions_ok_24h', (SELECT count(*) FROM npc_ai_actions a JOIN npc_ai_bots b ON b.bot_id = a.bot_id
                         WHERE b.kind = 'pro' AND a.success AND a.created_at > now() - interval '24 hours'),
      'accounts', (SELECT COALESCE(jsonb_agg(jsonb_build_object(
                     'user_id', p.id, 'username', p.username, 'points', COALESCE(p.points_total, 0),
                     'expires_at', uo.expires_at, 'autopilot_on', COALESCE(p.autopilot_active, false),
                     'playing', COALESCE(b.enabled, false), 'last_run_at', b.last_run_at, 'memory', b.memory)
                     ORDER BY uo.expires_at DESC), '[]'::jsonb)
                   FROM user_officers uo
                   JOIN officer_types ot ON ot.id = uo.officer_type_id AND ot.code = 'android_pro'
                   JOIN profiles p ON p.id = uo.user_id
                   LEFT JOIN npc_ai_bots b ON b.bot_id = p.id AND b.kind = 'pro'
                   WHERE uo.expires_at > now())),
    'bots', (SELECT COALESCE(jsonb_agg(jsonb_build_object(
                'bot_id', p.id, 'username', p.username, 'points', COALESCE(p.points_total, 0),
                'enrolled', b.bot_id IS NOT NULL, 'enabled', COALESCE(b.enabled, false),
                'mode', COALESCE(b.mode, 'shadow'), 'personality', COALESCE(b.personality, 'balanced'),
                'planets', (SELECT count(*) FROM planets pl WHERE pl.user_id = p.id AND pl.planet_type = 'planet' AND NOT pl.is_destroyed),
                'memory', b.memory, 'last_run_at', b.last_run_at, 'next_run_at', b.next_run_at,
                'decisions_24h', (SELECT count(*) FROM npc_ai_decisions d WHERE d.bot_id = p.id AND d.created_at > now() - interval '24 hours'),
                'actions_ok_24h', (SELECT count(*) FROM npc_ai_actions a WHERE a.bot_id = p.id AND a.success AND a.created_at > now() - interval '24 hours'))
              ORDER BY p.points_total DESC NULLS LAST), '[]'::jsonb)
             FROM profiles p LEFT JOIN npc_ai_bots b ON b.bot_id = p.id
             WHERE p.is_bot));
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_npc_ai_set_bot(p_bot uuid, p_enrolled boolean, p_mode text, p_personality text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM _npc_ai_require_admin();
  IF NOT EXISTS (SELECT 1 FROM profiles WHERE id = p_bot AND is_bot) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Solo cuentas NPC (bot)');
  END IF;
  IF p_enrolled THEN
    INSERT INTO npc_ai_bots(bot_id, enabled, mode, personality)
    VALUES (p_bot, true,
            CASE WHEN p_mode IN ('shadow', 'live') THEN p_mode ELSE 'shadow' END,
            CASE WHEN p_personality IN ('balanced','miner','military','research','defensive','raider') THEN p_personality ELSE 'balanced' END)
    ON CONFLICT (bot_id) DO UPDATE SET enabled = true,
      mode = CASE WHEN p_mode IN ('shadow', 'live') THEN p_mode ELSE npc_ai_bots.mode END,
      personality = CASE WHEN p_personality IN ('balanced','miner','military','research','defensive','raider') THEN p_personality ELSE npc_ai_bots.personality END,
      updated_at = now();
  ELSE
    UPDATE npc_ai_bots SET enabled = false, updated_at = now() WHERE bot_id = p_bot;
  END IF;
  PERFORM _npc_ai_sync_autopilot(p_bot);
  RETURN jsonb_build_object('success', true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_npc_ai_update_settings(p_settings jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_bot uuid;
BEGIN
  PERFORM _npc_ai_require_admin();
  IF p_settings ? 'enabled' THEN
    UPDATE game_settings SET value = CASE WHEN (p_settings->>'enabled')::boolean THEN 'true' ELSE 'false' END WHERE key = 'npc_ai_enabled';
  END IF;
  IF p_settings ? 'mode' AND p_settings->>'mode' IN ('shadow', 'live') THEN
    UPDATE game_settings SET value = p_settings->>'mode' WHERE key = 'npc_ai_mode';
  END IF;
  IF p_settings ? 'interval_min' THEN
    UPDATE game_settings SET value = LEAST(GREATEST((p_settings->>'interval_min')::int, 5), 240)::text WHERE key = 'npc_ai_interval_min';
  END IF;
  IF p_settings ? 'max_actions_per_cycle' THEN
    UPDATE game_settings SET value = LEAST(GREATEST((p_settings->>'max_actions_per_cycle')::int, 1), 10)::text WHERE key = 'npc_ai_max_actions_per_cycle';
  END IF;
  IF p_settings ? 'max_actions_per_hour' THEN
    UPDATE game_settings SET value = LEAST(GREATEST((p_settings->>'max_actions_per_hour')::int, 1), 120)::text WHERE key = 'npc_ai_max_actions_per_hour';
  END IF;
  UPDATE game_settings SET value = 'rules' WHERE key = 'npc_ai_brain' AND value IS DISTINCT FROM 'rules';
  IF p_settings ? 'allow_attacks' THEN
    UPDATE game_settings SET value = CASE WHEN (p_settings->>'allow_attacks')::boolean THEN 'true' ELSE 'false' END WHERE key = 'npc_ai_allow_attacks';
  END IF;
  IF p_settings ? 'pro_enabled' THEN
    UPDATE game_settings SET value = CASE WHEN (p_settings->>'pro_enabled')::boolean THEN 'true' ELSE 'false' END WHERE key = 'autopilot_pro_enabled';
  END IF;
  IF p_settings ? 'pro_allow_raids' THEN
    UPDATE game_settings SET value = CASE WHEN (p_settings->>'pro_allow_raids')::boolean THEN 'true' ELSE 'false' END WHERE key = 'autopilot_pro_allow_raids';
  END IF;
  FOR v_bot IN SELECT bot_id FROM npc_ai_bots WHERE kind = 'npc' LOOP
    PERFORM _npc_ai_sync_autopilot(v_bot);
  END LOOP;
  RETURN jsonb_build_object('success', true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_set_autopilot_pro(p_user_id uuid, p_days integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_type uuid;
  v_exp timestamptz;
  v_forever constant timestamptz := '2099-12-31 23:59:59+00';
BEGIN
  PERFORM _npc_ai_require_admin();
  IF NOT EXISTS (SELECT 1 FROM profiles WHERE id = p_user_id AND NOT COALESCE(is_bot, false)) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Cuenta no encontrada (o es un NPC)');
  END IF;
  SELECT id INTO v_type FROM officer_types WHERE code = 'android_pro';
  IF v_type IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Dios supremo no configurado');
  END IF;
  IF p_days = -1 THEN
    INSERT INTO user_officers(user_id, officer_type_id, expires_at)
    VALUES (p_user_id, v_type, v_forever)
    ON CONFLICT (user_id, officer_type_id) DO UPDATE SET expires_at = v_forever
    RETURNING expires_at INTO v_exp;
    UPDATE profiles SET autopilot_active = true WHERE id = p_user_id;
    RETURN jsonb_build_object('success', true, 'expires_at', v_exp, 'permanent', true);
  END IF;
  IF COALESCE(p_days, 0) <= 0 THEN
    DELETE FROM user_officers WHERE user_id = p_user_id AND officer_type_id = v_type;
    UPDATE npc_ai_bots SET enabled = false, updated_at = now() WHERE bot_id = p_user_id AND kind = 'pro';
    RETURN jsonb_build_object('success', true, 'removed', true);
  END IF;
  IF p_days > 365 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Maximo 365 dias');
  END IF;
  INSERT INTO user_officers(user_id, officer_type_id, expires_at)
  VALUES (p_user_id, v_type, now() + make_interval(days => p_days))
  ON CONFLICT (user_id, officer_type_id) DO UPDATE
    SET expires_at = LEAST(v_forever, GREATEST(user_officers.expires_at, now()) + make_interval(days => p_days))
  RETURNING expires_at INTO v_exp;
  -- Encender el piloto para que empiece a jugar ya (el jugador puede apagarlo cuando quiera).
  UPDATE profiles SET autopilot_active = true WHERE id = p_user_id;
  RETURN jsonb_build_object('success', true, 'expires_at', v_exp);
END;
$function$;

CREATE OR REPLACE FUNCTION public.npc_ai_agent_state()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_bots jsonb;
  v_npc_on boolean := _npc_ai_setting('npc_ai_enabled', 'false') = 'true';
  v_npc_live boolean := _npc_ai_setting('npc_ai_mode', 'shadow') = 'live';
  v_npc_attacks boolean := _npc_ai_setting('npc_ai_allow_attacks', 'false') = 'true';
  v_pro_on boolean := _npc_ai_setting('autopilot_pro_enabled', 'true') = 'true';
  v_pro_raids boolean := _npc_ai_setting('autopilot_pro_allow_raids', 'true') = 'true';
BEGIN
  -- 1) Cuentas Pro+: alta automática al tener el oficial vigente y el piloto encendido; baja al perderlo.
  INSERT INTO npc_ai_bots(bot_id, enabled, mode, personality, kind)
  SELECT p.id, true, 'live',
         CASE (SELECT pl.autopilot_role FROM planets pl WHERE pl.user_id = p.id AND pl.is_main_planet AND NOT pl.is_destroyed LIMIT 1)
           WHEN 'miner' THEN 'miner' WHEN 'military' THEN 'military' WHEN 'research' THEN 'research' ELSE 'balanced' END,
         'pro'
  FROM user_officers uo
  JOIN officer_types ot ON ot.id = uo.officer_type_id AND ot.code = 'android_pro'
  JOIN profiles p ON p.id = uo.user_id
  WHERE uo.expires_at > now() AND NOT COALESCE(p.is_bot, false) AND COALESCE(p.autopilot_active, false)
    AND NOT COALESCE(p.is_banned, false) AND NOT COALESCE(p.vacation_mode, false)
  ON CONFLICT (bot_id) DO UPDATE SET enabled = true, personality = EXCLUDED.personality, updated_at = now()
  WHERE npc_ai_bots.kind = 'pro' AND (NOT npc_ai_bots.enabled OR npc_ai_bots.personality <> EXCLUDED.personality);

  UPDATE npc_ai_bots b SET enabled = false, updated_at = now()
  WHERE b.kind = 'pro' AND b.enabled AND _npc_ai_kind(b.bot_id) IS DISTINCT FROM 'pro';

  -- 2) Despertar por eventos (como mucho una vez cada 30 s por cuenta).
  UPDATE npc_ai_bots b SET next_run_at = now()
  WHERE b.enabled AND b.next_run_at > now()
    AND COALESCE(b.last_run_at, '-infinity') < now() - interval '30 seconds'
    AND ((b.kind = 'npc' AND v_npc_on) OR (b.kind = 'pro' AND v_pro_on))
    AND (
      -- Algo cambió: cola terminada/vacía, investigación, flota que volvió, ataque nuevo, planeta nuevo.
      b.last_fp IS DISTINCT FROM _npc_ai_fp(b.bot_id)
      OR EXISTS (SELECT 1 FROM building_queue bq JOIN planets pl ON pl.id = bq.planet_id
                 WHERE pl.user_id = b.bot_id AND bq.end_time <= now())
      OR EXISTS (SELECT 1 FROM user_technologies ut
                 WHERE ut.user_id = b.bot_id AND ut.is_researching AND ut.research_end_time <= now())
      -- Aviso final: ataque llega en <= 6 min (máx. cada 2 min).
      OR (COALESCE(b.last_run_at, '-infinity') < now() - interval '2 minutes'
          AND EXISTS (SELECT 1 FROM planets pl JOIN fleets f
                        ON f.target_galaxy = pl.galaxy AND f.target_system = pl.solar_system AND f.target_position = pl.position
                       AND f.target_type = 'planet'
                      WHERE pl.user_id = b.bot_id AND NOT pl.is_destroyed AND f.user_id <> b.bot_id
                        AND f.mission_type = 'attack' AND NOT f.is_completed AND NOT f.is_returning
                        AND f.arrival_time BETWEEN now() AND now() + interval '6 minutes'))
    );

  -- 3) Pendientes. Pro+ respeta la pausa de 5 min cuando el jugador juega manual (salvo VIP boost).
  SELECT COALESCE(jsonb_agg(x ORDER BY (x->>'urgent')::boolean DESC, x->>'kind' DESC, x->>'next'), '[]'::jsonb)
    INTO v_bots
  FROM (
    SELECT jsonb_build_object(
             'bot_id', b.bot_id, 'username', p.username, 'kind', b.kind,
             'mode', CASE WHEN b.kind = 'pro' THEN 'live' WHEN v_npc_live AND b.mode = 'live' THEN 'live' ELSE 'shadow' END,
             'allow_attacks', CASE WHEN b.kind = 'pro' THEN v_pro_raids ELSE v_npc_attacks END,
             'personality', b.personality, 'memory', b.memory, 'next', b.next_run_at,
             'urgent', EXISTS (SELECT 1 FROM planets pl JOIN fleets f
                                 ON f.target_galaxy = pl.galaxy AND f.target_system = pl.solar_system AND f.target_position = pl.position
                                AND f.target_type = 'planet'
                               WHERE pl.user_id = b.bot_id AND NOT pl.is_destroyed AND f.user_id <> b.bot_id
                                 AND f.mission_type = 'attack' AND NOT f.is_completed AND NOT f.is_returning
                                 AND f.arrival_time BETWEEN now() AND now() + interval '60 minutes')) AS x
    FROM npc_ai_bots b JOIN profiles p ON p.id = b.bot_id
    WHERE b.enabled AND b.next_run_at <= now() AND NOT COALESCE(p.is_banned, false)
      AND ((b.kind = 'npc' AND v_npc_on AND COALESCE(p.is_bot, false))
        OR (b.kind = 'pro' AND v_pro_on AND NOT COALESCE(p.is_bot, false)
            AND (p.last_manual_action IS NULL OR p.last_manual_action < now() - interval '5 minutes'
                 OR (COALESCE(p.autopilot_vip_boost, false)
                     AND (p.autopilot_vip_boost_expires_at IS NULL OR p.autopilot_vip_boost_expires_at > now())))))
    ORDER BY b.next_run_at
    LIMIT 200) s;

  RETURN jsonb_build_object(
    'enabled', v_npc_on OR v_pro_on,
    'mode', CASE WHEN v_npc_live THEN 'live' ELSE 'shadow' END,
    'interval_min', LEAST(240, GREATEST(5, _npc_ai_setting('npc_ai_interval_min', '15')::int)),
    'max_actions_per_cycle', LEAST(10, GREATEST(1, _npc_ai_setting('npc_ai_max_actions_per_cycle', '5')::int)),
    'allow_attacks', v_npc_attacks,
    'brain', 'rules',
    'due_bots', v_bots);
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
    -- [NPCMOON1] Solo de un planeta propio a su propia luna (recursos para avanzar la luna).
    IF v_planet_row.planet_type <> 'planet'
       OR NOT EXISTS (SELECT 1 FROM planets x WHERE x.user_id = p_bot AND x.galaxy = v_g AND x.solar_system = v_s
                        AND x.position = v_p AND x.planet_type = 'moon' AND NOT x.is_destroyed) THEN
      v_res := jsonb_build_object('success', false, 'error', 'destino no es una luna propia');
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
        v_res := secure_send_fleet(v_planet, v_g, v_s, v_p, 'transport', v_ships, v_cm, v_cc, v_cd, 100, 'moon', NULL);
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
                  WHEN 'colonize' THEN 'colonization_sent' WHEN 'deploy' THEN 'fleet_save' ELSE v_type END,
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

CREATE OR REPLACE FUNCTION public.npc_ai_heartbeat(p_stats jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_clean jsonb := '{}'::jsonb;
  v_key text;
BEGIN
  IF p_stats IS NULL OR jsonb_typeof(p_stats) <> 'object' OR length(p_stats::text) > 4000 THEN
    RETURN;
  END IF;
  -- Solo campos conocidos y escalares.
  FOREACH v_key IN ARRAY ARRAY['load1','load5','cpus','agent_cpu_pct','rss_mb','throttle','bots_due','bots_run',
                               'bots_skipped','decisions_tick','avg_ms','version','redis'] LOOP
    IF p_stats ? v_key AND jsonb_typeof(p_stats->v_key) IN ('number', 'string', 'boolean') THEN
      v_clean := v_clean || jsonb_build_object(v_key, CASE WHEN jsonb_typeof(p_stats->v_key) = 'string'
                                                           THEN to_jsonb(left(p_stats->>v_key, 40)) ELSE p_stats->v_key END);
    END IF;
  END LOOP;
  INSERT INTO npc_ai_runtime(id, stats, updated_at) VALUES (1, v_clean, now())
  ON CONFLICT (id) DO UPDATE SET stats = EXCLUDED.stats, updated_at = now();
END;
$function$;

CREATE OR REPLACE FUNCTION public.npc_ai_record_decision(p_bot uuid, p_mode text, p_reasoning text, p_actions jsonb, p_results jsonb, p_memory text, p_tokens_in integer, p_tokens_out integer, p_error text, p_next_minutes integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM npc_ai_bots WHERE bot_id = p_bot) THEN RETURN; END IF;
  INSERT INTO npc_ai_decisions(bot_id, mode, reasoning, actions, results, tokens_in, tokens_out, error)
  VALUES (p_bot, left(COALESCE(p_mode, ''), 10), left(p_reasoning, 2000), COALESCE(p_actions, '[]'::jsonb),
          COALESCE(p_results, '[]'::jsonb), 0, 0, left(p_error, 1000));
  UPDATE npc_ai_bots SET
    memory = CASE WHEN p_memory IS NULL THEN memory ELSE left(p_memory, 800) END,
    last_run_at = now(),
    last_fp = _npc_ai_fp(p_bot),
    next_run_at = now() + make_interval(mins => LEAST(GREATEST(COALESCE(p_next_minutes, 15), 1), 240)),
    updated_at = now()
  WHERE bot_id = p_bot;
  PERFORM _npc_ai_sync_autopilot(p_bot);  -- solo afecta a cuentas bot
  DELETE FROM npc_ai_decisions WHERE bot_id = p_bot AND created_at < now() - interval '30 days';
  DELETE FROM npc_ai_actions WHERE bot_id = p_bot AND created_at < now() - interval '30 days';
END;
$function$;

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

-- Escudo de Paz por dias desde el admin (mismas reglas que comprarlo)
-- [PSADMIN1] Admin > Gestion de Usuarios: dar Escudo de Paz sin cobro, con las mismas reglas que regalar un escudo
-- (maximo 15 dias acumulados, no durante combates ni en la espera por haber atacado). Solo administradores.
CREATE OR REPLACE FUNCTION public.admin_grant_peace_shield(p_user_id uuid, p_days integer)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_name text;
  v_until timestamptz;
  v_cd timestamptz;
  v_new timestamptz;
  v_left integer;
BEGIN
  IF auth.uid() IS NULL OR NOT COALESCE(is_current_user_admin(), false) THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;
  IF p_days IS NULL OR p_days < 1 OR p_days > 15 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Escribe de 1 a 15 días');
  END IF;

  SELECT username INTO v_name FROM profiles WHERE id = p_user_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Jugador no encontrado');
  END IF;

  SELECT until, cooldown_until INTO v_until, v_cd FROM peace_shields WHERE user_id = p_user_id FOR UPDATE;

  IF COALESCE(v_cd > now(), false) THEN
    RETURN jsonb_build_object('success', false, 'error',
      v_name || ' perdió su escudo por atacar. Podrá recibir otro a partir del ' || to_char(v_cd AT TIME ZONE 'UTC', 'DD/MM HH24:MI') || ' UTC.');
  END IF;

  IF EXISTS (SELECT 1 FROM check_incoming_hostile_fleets(p_user_id) h WHERE h.mission_type IN ('attack','destroy'))
     OR EXISTS (SELECT 1 FROM fleets f WHERE f.user_id = p_user_id AND f.mission_type IN ('attack','destroy')
                  AND f.is_completed = false AND f.is_returning = false) THEN
    RETURN jsonb_build_object('success', false, 'error', v_name || ' tiene combates en curso. Prueba cuando terminen.');
  END IF;

  v_new := GREATEST(COALESCE(v_until, now()), now()) + make_interval(hours => p_days * 24);
  IF v_new > now() + interval '360 hours' THEN
    v_left := GREATEST(FLOOR(EXTRACT(EPOCH FROM (now() + interval '360 hours' - v_until)) / 86400), 0)::integer;
    RETURN jsonb_build_object('success', false, 'error',
      'Máximo 15 días acumulados. A ' || v_name || ' solo se le pueden sumar ' || v_left || ' días más.');
  END IF;

  INSERT INTO peace_shields (user_id, until, started_at, broken_at, cooldown_until, updated_at)
  VALUES (p_user_id, v_new, now(), NULL, NULL, now())
  ON CONFLICT (user_id) DO UPDATE SET
    until = EXCLUDED.until,
    started_at = CASE WHEN peace_shields.until > now() THEN peace_shields.started_at ELSE now() END,
    cooldown_until = NULL,
    updated_at = now();

  RETURN jsonb_build_object('success', true, 'username', v_name, 'until', v_new);
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_peace_shield_status(p_user_ids uuid[])
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT COALESCE(is_current_user_admin(), false) THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;
  RETURN COALESCE((SELECT jsonb_object_agg(user_id, until) FROM peace_shields WHERE user_id = ANY(p_user_ids) AND until > now()), '{}'::jsonb);
END;
$function$;


DO $rol$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'imperium_ai_agent') THEN
    CREATE ROLE imperium_ai_agent NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 6;
  END IF;
END $rol$;
ALTER ROLE imperium_ai_agent SET statement_timeout = '30s';
GRANT USAGE ON SCHEMA public TO imperium_ai_agent;
REVOKE ALL ON FUNCTION public._autopilot_pro_active(uuid),
  public._npc_ai_allowed(text),
  public._npc_ai_as_bot(uuid, text),
  public._npc_ai_clear_session(),
  public._npc_ai_fp(uuid),
  public._npc_ai_jsonb(text),
  public._npc_ai_kind(uuid),
  public._npc_ai_learn(uuid),
  public._npc_ai_missing(jsonb),
  public._npc_ai_require_admin(),
  public._npc_ai_setting(text, text),
  public._npc_ai_sync_autopilot(uuid),
  public.admin_autopilot_pro_status(uuid[]),
  public.admin_npc_ai_decisions(uuid, integer),
  public.admin_npc_ai_overview(),
  public.admin_npc_ai_set_bot(uuid, boolean, text, text),
  public.admin_npc_ai_update_settings(jsonb),
  public.admin_set_autopilot_pro(uuid, integer),
  public.npc_ai_agent_state(),
  public.npc_ai_exec(uuid, jsonb),
  public.npc_ai_heartbeat(jsonb),
  public.npc_ai_record_decision(uuid, text, text, jsonb, jsonb, text, integer, integer, text, integer),
  public.npc_ai_snapshot(uuid),
  public.admin_grant_peace_shield(uuid, integer), public.admin_peace_shield_status(uuid[])
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.npc_ai_agent_state(),
  public.npc_ai_exec(uuid, jsonb),
  public.npc_ai_heartbeat(jsonb),
  public.npc_ai_record_decision(uuid, text, text, jsonb, jsonb, text, integer, integer, text, integer),
  public.npc_ai_snapshot(uuid)
  TO imperium_ai_agent;
GRANT EXECUTE ON FUNCTION public.admin_autopilot_pro_status(uuid[]),
  public.admin_npc_ai_decisions(uuid, integer),
  public.admin_npc_ai_overview(),
  public.admin_npc_ai_set_bot(uuid, boolean, text, text),
  public.admin_npc_ai_update_settings(jsonb),
  public.admin_set_autopilot_pro(uuid, integer),
  public.admin_grant_peace_shield(uuid, integer), public.admin_peace_shield_status(uuid[])
  TO authenticated; -- cada una comprueba que sea administrador

INSERT INTO public.officer_types (code, name, description, bonus_type, bonus_value, dark_matter_cost_7d, dark_matter_cost_30d, dark_matter_cost_90d,
  icon, sort_order, fxu_cost_7d, fxu_cost_30d, fxu_cost_90d, image_url, usdt_cost_7d, usdt_cost_30d, usdt_cost_90d)
SELECT 'android_pro', 'Sol Invictus',
  'El dios supremo del Imperio: una IA que gobierna por ti las 24 horas como un maestro. Mantiene las obras siempre en marcha, elige la mina mas rentable, investiga con metas, levanta defensas segun quien te ataque, pone a salvo tus tropas y funda colonias. Se pausa 5 minutos cuando juegas tu.',
  'autopilot_pro', 1, 10000, 30000, 80000, 'bot', -1, 10000, 60000, 160000, '/Imagenes/Dioses/Sol%20Invictus.webp', 7, 20, 50
WHERE NOT EXISTS (SELECT 1 FROM public.officer_types WHERE code = 'android_pro');

INSERT INTO public.game_settings (key, value)
SELECT k, v FROM (VALUES ('npc_ai_enabled','false'),('npc_ai_mode','shadow'),('npc_ai_allow_attacks','false'),('npc_ai_brain','rules'),
  ('npc_ai_interval_min','15'),('npc_ai_max_actions_per_cycle','5'),('npc_ai_max_actions_per_hour','60'),
  ('autopilot_pro_enabled','true'),('autopilot_pro_allow_raids','true')) s(k, v)
WHERE NOT EXISTS (SELECT 1 FROM public.game_settings g WHERE g.key = s.k);

-- La cuenta con IA suprema la juega el agente: el piloto simple (Jupiter) la salta para no chocar
DO $mig$ DECLARE d text := pg_get_functiondef('public.bot_ai_tick()'::regprocedure); BEGIN
  IF position('android_pro' IN d) + position('_autopilot_pro_active' IN d) + position('IASUP1' IN d) = 0 THEN
    IF position('has_autopilot_access(id) AND ((autopilot_vip_boost' IN d) = 0 THEN RAISE EXCEPTION 'bot_ai_tick: texto no encontrado'; END IF;
    EXECUTE replace(d, 'has_autopilot_access(id) AND ((autopilot_vip_boost', 'has_autopilot_access(id) AND NOT public._autopilot_pro_active(id) AND ((autopilot_vip_boost');
  END IF;
END $mig$;

DO $mig$ DECLARE d text := pg_get_functiondef('public.has_autopilot_access(uuid)'::regprocedure); BEGIN
  IF position('android_pro' IN d) + position('_autopilot_pro_active' IN d) + position('IASUP1' IN d) = 0 THEN
    IF position('OR has_active_officer(v_uid, ''android'');' IN d) = 0 THEN RAISE EXCEPTION 'has_autopilot_access: texto no encontrado'; END IF;
    EXECUTE replace(d, 'OR has_active_officer(v_uid, ''android'');', 'OR has_active_officer(v_uid, ''android'')
      OR has_active_officer(v_uid, ''android_pro'');');
  END IF;
END $mig$;

DO $mig$ DECLARE d text := pg_get_functiondef('public.toggle_autopilot(boolean)'::regprocedure); BEGIN
  IF position('android_pro' IN d) + position('_autopilot_pro_active' IN d) + position('IASUP1' IN d) = 0 THEN
    IF position('OR public.has_active_officer(v_uid, ''android'')) THEN' IN d) = 0 THEN RAISE EXCEPTION 'toggle_autopilot: texto no encontrado'; END IF;
    EXECUTE replace(d, 'OR public.has_active_officer(v_uid, ''android'')) THEN', 'OR public.has_active_officer(v_uid, ''android'')
          OR public.has_active_officer(v_uid, ''android_pro'')) THEN');
  END IF;
END $mig$;

-- Rifa: cada premio trae su codigo y la imagen que el juego ya usa (solo lectura)
DO $mig$ DECLARE d text := pg_get_functiondef('public.get_active_raffle()'::regprocedure); n text; BEGIN
  IF position('IASUP1' IN d) = 0 THEN
    n := replace(d, '''quantity'', rp.quantity, ''label'', rp.label) ORDER BY rp.position)',
      '''quantity'', rp.quantity, ''label'', rp.label, ''ref_code'', rp.ref_code, ''image'', /* IASUP1 */ CASE rp.prize_type'
      || ' WHEN ''ship'' THEN (SELECT s.image_url FROM ship_types s WHERE s.code = rp.ref_code LIMIT 1)'
      || ' WHEN ''blueprint'' THEN (SELECT COALESCE(b.image_url, s.image_url) FROM ship_blueprints b LEFT JOIN ship_types s ON s.id = b.ship_type_id WHERE b.code = rp.ref_code LIMIT 1) END) ORDER BY rp.position)');
    IF n = d THEN RAISE EXCEPTION 'get_active_raffle: texto no encontrado'; END IF;
    EXECUTE n;
  END IF;
END $mig$;
