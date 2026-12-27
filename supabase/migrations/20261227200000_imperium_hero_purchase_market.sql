-- [HEROBUY1] El Heroe Imperial se recluta con TUNG (precio en USD editable), se puede vender en el mercado a quien
-- no tenga uno (mismas comisiones que los recursos) y suma puntos al ranking segun nivel y atributos.

INSERT INTO public.game_settings (key, value, description)
SELECT v.k, v.v, v.d FROM (VALUES
  ('hero_price_usd', '10', 'Precio en USD (cobrado en TUNG) de reclutar al Heroe Imperial'),
  ('hero_points_per_level', '10', 'Puntos de ranking por nivel del Heroe'),
  ('hero_points_per_attribute', '1', 'Puntos de ranking por punto de atributo asignado')) v(k, v, d)
WHERE NOT EXISTS (SELECT 1 FROM public.game_settings g WHERE g.key = v.k);

ALTER TABLE public.market_listings DROP CONSTRAINT market_listings_listing_type_check;
ALTER TABLE public.market_listings ADD CONSTRAINT market_listings_listing_type_check
  CHECK (listing_type = ANY (ARRAY['resource','ship','dark_matter','blueprint','colony','hero']));
CREATE UNIQUE INDEX IF NOT EXISTS market_listings_one_active_hero ON public.market_listings (seller_id) WHERE listing_type = 'hero' AND status = 'active';

DO $c$ DECLARE d text; BEGIN
  SELECT pg_get_constraintdef(oid) INTO d FROM pg_constraint WHERE conrelid = 'public.admin_revenue'::regclass AND conname = 'admin_revenue_revenue_type_check';
  IF position('hero_purchase' IN d) = 0 THEN
    ALTER TABLE public.admin_revenue DROP CONSTRAINT admin_revenue_revenue_type_check;
    EXECUTE 'ALTER TABLE public.admin_revenue ADD CONSTRAINT admin_revenue_revenue_type_check ' || replace(d, '''hero_respec''::text', '''hero_respec''::text, ''hero_purchase''::text');
  END IF;
END $c$;

CREATE OR REPLACE FUNCTION public._hero_points(p_user_id uuid) RETURNS integer
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $f$
  SELECT COALESCE((SELECT (GREATEST(h.level, 1) * COALESCE((SELECT value::numeric FROM game_settings WHERE key = 'hero_points_per_level'), 10)
      + (COALESCE(h.attack_points,0) + COALESCE(h.defense_points,0) + COALESCE(h.shield_points,0) + COALESCE(h.speed_points,0))
        * COALESCE((SELECT value::numeric FROM game_settings WHERE key = 'hero_points_per_attribute'), 1))::integer
    FROM user_hero_ships h WHERE h.user_id = p_user_id), 0);
$f$;

CREATE OR REPLACE FUNCTION public._hero_price_tung() RETURNS numeric
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $f$
DECLARE v_usd numeric; v_price numeric;
BEGIN
  SELECT NULLIF(value, '')::numeric INTO v_usd FROM game_settings WHERE key = 'hero_price_usd';
  v_price := get_live_tung_price_usd();
  IF COALESCE(v_usd, 0) <= 0 OR COALESCE(v_price, 0) <= 0 THEN RETURN NULL; END IF;
  RETURN GREATEST(1, CEIL(v_usd / v_price));
END $f$;

-- Por que no se puede usar el Heroe ahora (NULL = se puede)
CREATE OR REPLACE FUNCTION public._hero_block_reason(p_user_id uuid) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $f$
  SELECT CASE
    WHEN NOT EXISTS (SELECT 1 FROM user_hero_ships WHERE user_id = p_user_id) THEN 'Todavía no tienes Héroe. Reclútalo en la sección Héroe o cómpralo en el mercado.'
    WHEN EXISTS (SELECT 1 FROM market_listings WHERE seller_id = p_user_id AND listing_type = 'hero' AND status = 'active') THEN 'Tu Héroe está en venta en el mercado. Cancela la venta para volver a usarlo.'
  END;
$f$;

-- Por que no se puede vender/traspasar ahora
CREATE OR REPLACE FUNCTION public._hero_sale_busy(p_user_id uuid) RETURNS text
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $f$
BEGIN
  IF public._hero_in_army(p_user_id) THEN RETURN 'está con el ejército'; END IF;
  IF public._hero_casino_state(p_user_id) <> 'hangar' THEN RETURN 'está de viaje'; END IF;
  IF EXISTS (SELECT 1 FROM hero_ship_active_expedition WHERE user_id = p_user_id AND claimed = false) THEN RETURN 'está en una expedición'; END IF;
  IF EXISTS (SELECT 1 FROM hero_duels WHERE (creator_id = p_user_id OR opponent_id = p_user_id) AND status IN ('waiting', 'accepted')) THEN RETURN 'tiene un duelo activo'; END IF;
  IF EXISTS (SELECT 1 FROM user_hero_ships WHERE user_id = p_user_id AND repair_until > now()) THEN RETURN 'se está curando'; END IF;
  RETURN NULL;
END $f$;

CREATE OR REPLACE FUNCTION public._hero_card(p_user_id uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $f$
  SELECT jsonb_build_object('level', h.level, 'hp_max', h.hp_max, 'attack', h.attack_points, 'defense', h.defense_points,
    'shield', h.shield_points, 'speed', h.speed_points,
    'free', GREATEST(0, (h.level - 1) * 10 - h.attack_points - h.defense_points - h.shield_points - h.speed_points),
    'points', public._hero_points(h.user_id))
  FROM user_hero_ships h WHERE h.user_id = p_user_id;
$f$;

CREATE OR REPLACE FUNCTION public._hero_offer_info(p_user_id uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $f$
  SELECT jsonb_build_object('locked', true,
    'price_usd', (SELECT NULLIF(value, '')::numeric FROM game_settings WHERE key = 'hero_price_usd'),
    'price_tung', public._hero_price_tung(),
    'balance', (SELECT COALESCE(fxu_balance, 0) FROM profiles WHERE id = p_user_id),
    'market_offers', (SELECT count(*) FROM market_listings WHERE listing_type = 'hero' AND status = 'active' AND seller_id <> p_user_id));
$f$;

-- Ya no se regala: solo se obtiene con buy_hero o en el mercado
CREATE OR REPLACE FUNCTION public.create_hero_ship(p_user_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
BEGIN
  RETURN; -- [HEROBUY1]
END $f$;

CREATE OR REPLACE FUNCTION public.buy_hero() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
DECLARE v_uid uuid := auth.uid(); v_cost numeric; v_bal numeric;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('success', false, 'error', 'No autenticado'); END IF;
  IF NOT public._hero_has_access(v_uid) THEN RETURN jsonb_build_object('success', false, 'error', 'El Héroe aún no está disponible para tu cuenta'); END IF;
  SELECT fxu_balance INTO v_bal FROM profiles WHERE id = v_uid FOR UPDATE;
  IF EXISTS (SELECT 1 FROM user_hero_ships WHERE user_id = v_uid) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Ya tienes un Héroe. Solo puedes tener uno.');
  END IF;
  v_cost := public._hero_price_tung();
  IF v_cost IS NULL THEN RETURN jsonb_build_object('success', false, 'error', 'Precio de TUNG no disponible, inténtalo en unos minutos'); END IF;
  IF COALESCE(v_bal, 0) < v_cost THEN
    RETURN jsonb_build_object('success', false, 'error', 'Fondos insuficientes. Necesitas ' || v_cost || ' TUNG para reclutar al Héroe.');
  END IF;
  PERFORM _internal_set_fxu_context();
  UPDATE profiles SET fxu_balance = fxu_balance - v_cost WHERE id = v_uid;
  INSERT INTO user_hero_ships (user_id, level, xp, xp_to_next, hp, hp_max) VALUES (v_uid, 1, 0, 100, 100, 100);
  PERFORM distribute_spend_fee(v_cost, 'hero_purchase', 'hero_purchase', v_uid, 'Reclutar Héroe Imperial', NULL);
  RETURN jsonb_build_object('success', true, 'message', '¡El Héroe Imperial se une a tus filas!', 'tung_spent', v_cost);
END $f$;

CREATE OR REPLACE FUNCTION public.create_hero_listing(p_price numeric) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
DECLARE v_uid uuid := auth.uid(); v_price numeric; v_hero user_hero_ships%ROWTYPE; v_busy text; v_id uuid;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('success', false, 'error', 'No autenticado'); END IF;
  IF EXISTS (SELECT 1 FROM profiles WHERE id = v_uid AND vacation_mode = true) THEN
    RETURN jsonb_build_object('success', false, 'error', 'No puedes usar el mercado en modo vacaciones. Desactiva el modo vacaciones primero.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM telegram_links WHERE user_id = v_uid AND telegram_id IS NOT NULL) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Debes vincular tu cuenta de Telegram para usar el mercado. Ve a la seccion de Tareas para vincular tu cuenta.', 'requires_telegram', true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM telegram_task_rewards WHERE user_id = v_uid AND task_type = 'join_group' AND is_member) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Debes ser miembro del grupo de Telegram para usar el mercado. Unete al grupo desde la seccion de Tareas.', 'requires_telegram', true);
  END IF;
  v_price := round(p_price, 2);
  IF v_price IS NULL OR v_price <= 0 OR v_price > 1000000000000 THEN RETURN jsonb_build_object('success', false, 'error', 'Precio invalido'); END IF;
  SELECT * INTO v_hero FROM user_hero_ships WHERE user_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('success', false, 'error', 'No tienes Héroe para vender'); END IF;
  IF EXISTS (SELECT 1 FROM market_listings WHERE seller_id = v_uid AND listing_type = 'hero' AND status = 'active') THEN
    RETURN jsonb_build_object('success', false, 'error', 'Tu Héroe ya está en venta');
  END IF;
  IF (SELECT count(*) FROM market_listings WHERE seller_id = v_uid AND status = 'active') >= 15 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Maximo 15 ofertas activas permitidas. Cancela o espera que se vendan algunas.');
  END IF;
  v_busy := public._hero_sale_busy(v_uid);
  IF v_busy IS NOT NULL THEN RETURN jsonb_build_object('success', false, 'error', 'No puedes vender a tu Héroe: ' || v_busy || '.'); END IF;
  INSERT INTO market_listings (seller_id, listing_type, item_code, quantity, price_per_unit, total_price, planet_id, status)
  VALUES (v_uid, 'hero', 'Héroe Imperial (nivel ' || v_hero.level || ')', 1, v_price, v_price, NULL, 'active') RETURNING id INTO v_id;
  RETURN jsonb_build_object('success', true, 'listing_id', v_id, 'message', 'Tu Héroe está en el mercado. No podrás usarlo hasta que se venda o canceles la venta.');
EXCEPTION WHEN unique_violation THEN
  RETURN jsonb_build_object('success', false, 'error', 'Tu Héroe ya está en venta');
END $f$;

-- Interna: solo la llama purchase_market_listing (que ya valida sesion, vacaciones y Telegram)
CREATE OR REPLACE FUNCTION public.purchase_hero_listing(p_listing_id uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
DECLARE
  v_buyer uuid := auth.uid(); v_listing market_listings%ROWTYPE; v_hero user_hero_ships%ROWTYPE; v_busy text;
  v_total numeric; v_bal numeric; v_pct numeric; v_fee numeric; v_seller_amount numeric; v_jackpot numeric; v_referral numeric := 0; v_admin_fee numeric;
  v_referrer uuid; v_admin_id uuid; v_tx uuid; r record;
BEGIN
  IF v_buyer IS NULL THEN RETURN jsonb_build_object('success', false, 'error', 'No autenticado'); END IF;
  IF NOT public._hero_has_access(v_buyer) THEN RETURN jsonb_build_object('success', false, 'error', 'El Héroe aún no está disponible para tu cuenta'); END IF;
  SELECT * INTO v_listing FROM market_listings WHERE id = p_listing_id AND status = 'active' AND listing_type = 'hero' FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('success', false, 'error', 'Oferta no encontrada o ya no esta activa'); END IF;
  IF v_listing.purchasable_at > now() THEN
    RETURN jsonb_build_object('success', false, 'error', 'Esta oferta aun no esta disponible para compra.', 'cooldown_remaining', EXTRACT(EPOCH FROM (v_listing.purchasable_at - now()))::integer);
  END IF;
  IF v_listing.seller_id = v_buyer THEN RETURN jsonb_build_object('success', false, 'error', 'No puedes comprar tu propia oferta'); END IF;

  SELECT * INTO v_hero FROM user_hero_ships WHERE user_id = v_listing.seller_id FOR UPDATE;
  IF NOT FOUND THEN
    UPDATE market_listings SET status = 'cancelled', updated_at = now() WHERE id = p_listing_id AND status = 'active';
    RETURN jsonb_build_object('success', false, 'error', 'El vendedor ya no tiene este Héroe (oferta cancelada)');
  END IF;
  v_busy := public._hero_sale_busy(v_listing.seller_id);
  IF v_busy IS NOT NULL THEN RETURN jsonb_build_object('success', false, 'error', 'El Héroe no se puede entregar ahora: ' || v_busy || '. Inténtalo más tarde.'); END IF;

  v_total := v_listing.total_price;
  SELECT fxu_balance INTO v_bal FROM profiles WHERE id = v_buyer FOR UPDATE;
  IF EXISTS (SELECT 1 FROM user_hero_ships WHERE user_id = v_buyer) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Ya tienes un Héroe. Solo puedes tener uno.');
  END IF;
  IF COALESCE(v_bal, 0) < v_total THEN RETURN jsonb_build_object('success', false, 'error', 'Saldo TUNG insuficiente'); END IF;

  -- Comision: mismo reparto que la venta de recursos (pools 50% / empresa y accionistas / referido 20% de la empresa)
  v_pct := get_market_fee_for_user(v_listing.seller_id);
  v_fee := v_total * (v_pct / 100);
  v_seller_amount := v_total - v_fee;
  v_jackpot := floor(v_fee * 50 / 100);
  SELECT referred_by INTO v_referrer FROM profiles WHERE id = v_listing.seller_id;
  IF v_referrer IS NOT NULL THEN v_referral := floor((v_fee - v_jackpot) * 20 / 100); END IF;
  v_admin_fee := v_fee - v_jackpot - v_referral;

  PERFORM _internal_set_fxu_context();
  UPDATE profiles SET fxu_balance = fxu_balance - v_total WHERE id = v_buyer;
  UPDATE profiles SET fxu_balance = fxu_balance + v_seller_amount WHERE id = v_listing.seller_id;
  SELECT id INTO v_admin_id FROM profiles WHERE is_admin = true ORDER BY created_at ASC LIMIT 1;
  IF v_admin_id IS NOT NULL AND v_admin_fee > 0 THEN
    UPDATE profiles SET fxu_balance = fxu_balance + v_admin_fee WHERE id = v_admin_id;
    PERFORM record_admin_revenue('market_fee', v_admin_fee, 'Venta: ' || v_listing.item_code || ' (fee ' || v_pct || '%)', v_listing.seller_id, p_listing_id);
  END IF;
  IF v_jackpot > 0 THEN PERFORM contribute_to_jackpot(v_jackpot, 'market_fee', v_listing.seller_id); END IF;

  INSERT INTO market_transactions (listing_id, buyer_id, seller_id, item_type, item_code, quantity, total_price)
  VALUES (p_listing_id, v_buyer, v_listing.seller_id, 'hero', v_listing.item_code, 1, v_total) RETURNING id INTO v_tx;
  IF v_referrer IS NOT NULL AND v_referral >= 1 THEN
    PERFORM _internal_set_fxu_context();
    UPDATE profiles SET fxu_balance = COALESCE(fxu_balance, 0) + v_referral WHERE id = v_referrer;
    INSERT INTO referral_commissions (referrer_id, seller_id, transaction_id, commission_type, resource_type, amount, fxu_amount)
    VALUES (v_referrer, v_listing.seller_id, v_tx, 'market_referral', 'fxu', v_referral, v_referral);
    INSERT INTO messages (recipient_id, sender_id, subject, body, message_type)
    VALUES (v_referrer, v_listing.seller_id, 'Comision de referido por venta en mercado', 'Has recibido ' || ROUND(v_referral, 2) || ' TUNG como comision por la venta de tu referido en el mercado.', 'system');
  END IF;

  -- El equipo puesto se queda con el vendedor (vuelve a su inventario)
  FOR r IN SELECT x.item, x.lvl FROM (VALUES (v_hero.weapon_slot, v_hero.weapon_item_level), (v_hero.shield_slot, v_hero.shield_item_level),
             (v_hero.module_slot, v_hero.module_item_level), (v_hero.reactor_slot, v_hero.reactor_item_level)) x(item, lvl) WHERE x.item IS NOT NULL LOOP
    INSERT INTO user_hero_ship_inventory (user_id, item_id, item_level, quantity) VALUES (v_listing.seller_id, r.item, COALESCE(r.lvl, 1), 1)
    ON CONFLICT (user_id, item_id, item_level) DO UPDATE SET quantity = user_hero_ship_inventory.quantity + 1;
  END LOOP;

  UPDATE market_listings SET status = 'sold', updated_at = now() WHERE id = p_listing_id;
  UPDATE user_hero_ships SET user_id = v_buyer, weapon_slot = NULL, shield_slot = NULL, module_slot = NULL, reactor_slot = NULL,
    weapon_item_level = 1, shield_item_level = 1, module_item_level = 1, reactor_item_level = 1, fleet_id = NULL, updated_at = now()
  WHERE id = v_hero.id;

  INSERT INTO messages (recipient_id, sender_id, subject, body, message_type) VALUES
    (v_buyer, v_buyer, 'Héroe comprado', 'Un Héroe Imperial de nivel ' || v_hero.level || ' se une a tus filas por ' || ROUND(v_total, 2) || ' TUNG. Conserva su nivel y sus atributos; llega sin equipo.', 'system'),
    (v_listing.seller_id, v_listing.seller_id, 'Héroe vendido', 'Tu Héroe Imperial de nivel ' || v_hero.level || ' se vendió por ' || ROUND(v_total, 2) || ' TUNG. Recibiste ' || ROUND(v_seller_amount, 2) || ' TUNG (fee ' || v_pct || '%). Su equipo volvió a tu inventario.', 'system');
  RETURN jsonb_build_object('success', true, 'hero', true, 'quantity', 1, 'total_price', v_total, 'jackpot_contribution', v_jackpot, 'fee_percent', v_pct,
    'message', '¡El Héroe Imperial de nivel ' || v_hero.level || ' ya es tuyo!');
END $f$;

CREATE OR REPLACE FUNCTION public.admin_update_hero_price_usd(p_usd numeric) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
BEGIN
  IF NOT COALESCE((SELECT is_admin FROM profiles WHERE id = auth.uid()), false) THEN RETURN jsonb_build_object('success', false, 'error', 'Not authorized'); END IF;
  IF p_usd IS NULL OR p_usd <= 0 OR p_usd > 10000 THEN RETURN jsonb_build_object('success', false, 'error', 'Monto USD invalido'); END IF;
  UPDATE game_settings SET value = p_usd::text WHERE key = 'hero_price_usd';
  RETURN jsonb_build_object('success', true, 'usd', p_usd, 'tung', public._hero_price_tung());
END $f$;

CREATE OR REPLACE FUNCTION public._trg_hero_points() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $f$
BEGIN
  INSERT INTO points_update_queue (user_id)
  SELECT id FROM profiles WHERE id IN (CASE WHEN TG_OP <> 'DELETE' THEN NEW.user_id END, CASE WHEN TG_OP <> 'INSERT' THEN OLD.user_id END)
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NULL;
END $f$;
DROP TRIGGER IF EXISTS trg_hero_points ON public.user_hero_ships;
CREATE TRIGGER trg_hero_points AFTER INSERT OR DELETE OR UPDATE OF user_id, level, attack_points, defense_points, shield_points, speed_points
  ON public.user_hero_ships FOR EACH ROW EXECUTE FUNCTION public._trg_hero_points();

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.start_hero_expedition(uuid,uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'start_hero_expedition: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(p_user_id) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(p_user_id));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.send_fleet_with_hero(uuid,integer,integer,integer,text,jsonb,bigint,bigint,bigint,integer,text)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(v_uid) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'send_fleet_with_hero: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(v_uid) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(v_uid) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(v_uid) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(v_uid));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.accept_hero_duel(uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(v_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'accept_hero_duel: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(v_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(v_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(v_user_id) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(v_user_id));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.assign_hero_points(uuid,integer,integer,integer,integer)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'assign_hero_points: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(p_user_id) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(p_user_id));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.create_hero_duel(integer)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(v_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'create_hero_duel: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(v_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(v_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(v_user_id) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(v_user_id));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.equip_hero_item(uuid,uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'equip_hero_item: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(p_user_id) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(p_user_id));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.repair_hero_ship_in_hangar(uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'repair_hero_ship_in_hangar: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(p_user_id) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(p_user_id));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.respec_hero_ship(uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'respec_hero_ship: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(p_user_id) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(p_user_id));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.unequip_hero_item(uuid,text)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;' IN d) = 0 THEN RAISE EXCEPTION 'unequip_hero_item: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;', '  IF NOT public._hero_has_access(p_user_id) THEN
    RETURN jsonb_build_object(''success'', false, ''error'', ''El Héroe aún no está disponible para tu cuenta'');
  END IF;
  IF public._hero_block_reason(p_user_id) IS NOT NULL THEN -- [HEROBUY1]
    RETURN jsonb_build_object(''success'', false, ''error'', public._hero_block_reason(p_user_id));
  END IF;');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public._hero_defender_unit(uuid,uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(p_user_id) THEN RETURN NULL; END IF;' IN d) = 0 THEN RAISE EXCEPTION '_hero_defender_unit: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(p_user_id) THEN RETURN NULL; END IF;', '  IF NOT public._hero_has_access(p_user_id) THEN RETURN NULL; END IF;
  IF public._hero_block_reason(p_user_id) IS NOT NULL THEN RETURN NULL; END IF; -- [HEROBUY1]');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public._oasis_hero_busy_reason(uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF NOT public._hero_has_access(p_user_id) THEN RETURN ''El Héroe aún no está disponible para tu cuenta''; END IF;' IN d) = 0 THEN RAISE EXCEPTION '_oasis_hero_busy_reason: texto no encontrado'; END IF;
  d := replace(d, '  IF NOT public._hero_has_access(p_user_id) THEN RETURN ''El Héroe aún no está disponible para tu cuenta''; END IF;', '  IF NOT public._hero_has_access(p_user_id) THEN RETURN ''El Héroe aún no está disponible para tu cuenta''; END IF;
  IF public._hero_block_reason(p_user_id) IS NOT NULL THEN RETURN public._hero_block_reason(p_user_id); END IF; -- [HEROBUY1]');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.add_hero_xp(uuid,integer)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  SELECT * INTO v_ship FROM user_hero_ships WHERE user_id = p_user_id FOR UPDATE;' IN d) = 0 THEN RAISE EXCEPTION 'add_hero_xp: texto no encontrado'; END IF;
  d := replace(d, '  SELECT * INTO v_ship FROM user_hero_ships WHERE user_id = p_user_id FOR UPDATE;', '  SELECT * INTO v_ship FROM user_hero_ships WHERE user_id = p_user_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object(''success'', false, ''error'', ''Sin Héroe''); END IF; -- [HEROBUY1]');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.get_hero_ship(uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  PERFORM create_hero_ship(p_user_id);
' IN d) = 0 THEN RAISE EXCEPTION 'get_hero_ship: texto no encontrado'; END IF;
  d := replace(d, '  PERFORM create_hero_ship(p_user_id);
', '  IF NOT EXISTS (SELECT 1 FROM user_hero_ships WHERE user_id = p_user_id) THEN -- [HEROBUY1]
    RETURN public._hero_offer_info(p_user_id);
  END IF;
');
  IF position('    ''regen_full_hours'',' IN d) = 0 THEN RAISE EXCEPTION 'get_hero_ship: texto no encontrado'; END IF;
  d := replace(d, '    ''regen_full_hours'',', '    ''ranking_points'', public._hero_points(p_user_id),
    ''for_sale'', (SELECT jsonb_build_object(''listing_id'', l.id, ''price'', l.total_price) FROM market_listings l WHERE l.seller_id = p_user_id AND l.listing_type = ''hero'' AND l.status = ''active'' LIMIT 1),
    ''regen_full_hours'',');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.purchase_market_listing(uuid,integer,uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('  IF (SELECT listing_type FROM market_listings WHERE id = p_listing_id) = ''blueprint'' THEN
' IN d) = 0 THEN RAISE EXCEPTION 'purchase_market_listing: texto no encontrado'; END IF;
  d := replace(d, '  IF (SELECT listing_type FROM market_listings WHERE id = p_listing_id) = ''blueprint'' THEN
', '  IF (SELECT listing_type FROM market_listings WHERE id = p_listing_id) = ''hero'' THEN -- [HEROBUY1]
    RETURN public.purchase_hero_listing(p_listing_id);
  END IF;

  IF (SELECT listing_type FROM market_listings WHERE id = p_listing_id) = ''blueprint'' THEN
');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.get_market_listings_public(text)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('             CASE WHEN l.listing_type = ''colony'' THEN l.planet_id END AS planet_id,
' IN d) = 0 THEN RAISE EXCEPTION 'get_market_listings_public: texto no encontrado'; END IF;
  d := replace(d, '             CASE WHEN l.listing_type = ''colony'' THEN l.planet_id END AS planet_id,
', '             CASE WHEN l.listing_type = ''colony'' THEN l.planet_id END AS planet_id,
             CASE WHEN l.listing_type = ''hero'' THEN public._hero_card(l.seller_id) END AS hero, -- [HEROBUY1]
');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.update_player_points(uuid)'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('points_total = v_buildings + v_research + v_fleet + v_defense' IN d) = 0 THEN RAISE EXCEPTION 'update_player_points: texto no encontrado'; END IF;
  d := replace(d, 'points_total = v_buildings + v_research + v_fleet + v_defense', 'points_total = v_buildings + v_research + v_fleet + v_defense + public._hero_points(p_user_id) /* HEROBUY1 */');
  EXECUTE d;
END $mig$;

DO $mig$ DECLARE d text := replace(pg_get_functiondef('public.batch_update_player_points()'::regprocedure), E'\r\n', E'\n'); BEGIN
  IF position('HEROBUY1' IN d) > 0 THEN RETURN; END IF;
  IF position('points_total = v_buildings + v_research + v_fleet + v_defense' IN d) = 0 THEN RAISE EXCEPTION 'batch_update_player_points: texto no encontrado'; END IF;
  d := replace(d, 'points_total = v_buildings + v_research + v_fleet + v_defense', 'points_total = v_buildings + v_research + v_fleet + v_defense + public._hero_points(v_user_id) /* HEROBUY1 */');
  EXECUTE d;
END $mig$;

REVOKE ALL ON FUNCTION public._hero_points(uuid), public._hero_price_tung(), public._hero_block_reason(uuid), public._hero_sale_busy(uuid), public._hero_card(uuid),
  public._hero_offer_info(uuid), public.create_hero_ship(uuid), public.buy_hero(), public.create_hero_listing(numeric), public.purchase_hero_listing(uuid),
  public.admin_update_hero_price_usd(numeric), public._trg_hero_points() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.buy_hero(), public.create_hero_listing(numeric), public.admin_update_hero_price_usd(numeric) TO authenticated;

-- Heroes que se crearon gratis y nunca se usaron (nivel 1, sin experiencia, atributos ni equipo): copia y retirada
CREATE TABLE IF NOT EXISTS public._bak_hero_free_20261227 AS SELECT * FROM public.user_hero_ships WHERE false;
ALTER TABLE public._bak_hero_free_20261227 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public._bak_hero_free_20261227 FROM PUBLIC, anon, authenticated;
WITH x AS (DELETE FROM public.user_hero_ships WHERE level = 1 AND xp = 0 AND attack_points + defense_points + shield_points + speed_points = 0
  AND weapon_slot IS NULL AND shield_slot IS NULL AND module_slot IS NULL AND reactor_slot IS NULL AND fleet_id IS NULL
  AND NOT EXISTS (SELECT 1 FROM public.hero_ship_active_expedition e WHERE e.user_id = user_hero_ships.user_id) RETURNING *)
INSERT INTO public._bak_hero_free_20261227 SELECT * FROM x;
