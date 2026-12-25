-- [IMPFEE1] Guardar las comisiones de retiro desde el panel (solo admin). Antes el panel escribia directo en la tabla y se perdia.
CREATE OR REPLACE FUNCTION public.admin_set_withdrawal_fees(p_tung_usd numeric, p_usdt numeric, p_mode text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
  IF NOT COALESCE((SELECT is_admin FROM profiles WHERE id = auth.uid()), false) THEN
    RETURN jsonb_build_object('success', false, 'error', 'Solo administradores');
  END IF;
  IF p_mode IS NULL OR p_mode NOT IN ('flat', 'percent') THEN
    RETURN jsonb_build_object('success', false, 'error', 'Modo de comision no valido');
  END IF;
  IF p_tung_usd IS NULL OR p_usdt IS NULL OR NOT (p_tung_usd BETWEEN 0 AND 1000) OR NOT (p_usdt BETWEEN 0 AND 1000) THEN
    RETURN jsonb_build_object('success', false, 'error', 'La comision debe estar entre 0 y 1000 USD');
  END IF;
  INSERT INTO game_settings(key, value) VALUES
    ('withdrawal_fee_usd', p_tung_usd::text), ('usdt_withdrawal_fee_flat', p_usdt::text), ('withdrawal_fee_mode', p_mode)
  ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now();
  RETURN jsonb_build_object('success', true);
END $$;
REVOKE ALL ON FUNCTION public.admin_set_withdrawal_fees(numeric, numeric, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_withdrawal_fees(numeric, numeric, text) TO authenticated;
