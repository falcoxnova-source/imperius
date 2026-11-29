// [SECPROF1] Columnas de `profiles` que cualquier jugador puede leer de OTROS jugadores.
// La base de datos solo concede SELECT sobre estas columnas; pedir cualquier otra
// (email, saldos, KYC, 2FA, referidos...) de la tabla `profiles` devuelve error 42501.
// - Perfil propio completo: usar la vista `my_profile`.
// - Panel de admin (datos privados de todos): usar la vista `admin_profiles`.
// Si se cambia esta lista, cambiar tambien el GRANT en la base de datos.
export const PUBLIC_PROFILE_COLUMNS =
  'id, username, avatar_url, ' +
  'points_total, points_buildings, points_research, points_fleet, points_defense, points_expedition, ' +
  'rank_position, rank_buildings, rank_research, rank_fleet, rank_defense, rank_expedition, ' +
  'battles_won, battles_draw, battles_lost, units_destroyed, units_lost, ' +
  'debris_metal_total, debris_crystal_total, ' +
  'is_admin, is_hidden, vacation_mode, created_at, hide_records, ' +
  'active_title, active_title_icon, active_badge, active_planet_effect, active_hero_skin';
