// [IMPSEC4] Codigos de 6 digitos por correo (retiro y 2 pasos). TIPO lo fija cada funcion.
import { createClient } from "npm:@supabase/supabase-js@2";
import { SMTPClient } from "npm:emailjs@4.0.3";
const TIPO: "withdrawal" | "login" | "verify" = "withdrawal";
const TTL = 10;
const H = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Methods": "POST, OPTIONS", "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey", "Content-Type": "application/json" };
const J = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: H });
const esc = (s: string) => s.replace(/[&<>"']/g, (c) => "&#" + c.charCodeAt(0) + ";");
const codigo = () => { const a = new Uint32Array(1); do crypto.getRandomValues(a); while (a[0] >= 4294000000); return String(a[0] % 1000000).padStart(6, "0"); };

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: H });
  if (req.method !== "POST") return J({ success: false, error: "Metodo no permitido" }, 405);
  try {
    const URL_ = Deno.env.get("SUPABASE_URL")!, ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
    const auth = req.headers.get("Authorization") || "";
    if (!auth.startsWith("Bearer ")) return J({ success: false, error: "No autenticado" }, 401);
    const ur = await fetch(`${URL_}/auth/v1/user`, { headers: { apikey: ANON, Authorization: auth } });
    const user = ur.ok ? await ur.json() : null;
    if (!user?.id || !user?.email) return J({ success: false, error: "Sesion no valida. Inicia sesion de nuevo." }, 401);
    const body = await req.json().catch(() => ({})) as Record<string, unknown>;

    if (TIPO === "verify") {
      const r = await fetch(`${URL_}/rest/v1/rpc/verify_login_2fa_code`, { method: "POST", headers: { apikey: ANON, Authorization: auth, "Content-Type": "application/json" }, body: JSON.stringify({ p_code: String(body.code ?? "").trim().slice(0, 12) }) });
      const d = await r.json().catch(() => null);
      return d?.success ? J({ success: true }) : J({ success: false, error: r.ok && d?.error ? d.error : "Codigo incorrecto o expirado" }, 400);
    }

    const db = createClient(URL_, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { data: p } = await db.from("profiles").select("username,is_banned").eq("id", user.id).maybeSingle();
    if (!p || p.is_banned) return J({ success: false, error: "Cuenta no disponible" }, 403);

    let payload: Record<string, unknown> = {};
    if (TIPO === "withdrawal") {
      const amount = Number(body.amount), wallet = String(body.wallet_address ?? "").trim(), token = String(body.tokenType ?? "TUNG").toUpperCase();
      if (!["TUNG", "USDT"].includes(token)) return J({ success: false, error: "Tipo de token no soportado" }, 400);
      if (!Number.isFinite(amount) || amount <= 0) return J({ success: false, error: "Monto invalido" }, 400);
      if (!/^0x[0-9a-fA-F]{40}$/.test(wallet)) return J({ success: false, error: "Direccion de wallet invalida" }, 400);
      const { data: w } = await db.from("wallet_config").select("is_withdrawals_enabled,is_usdt_withdrawals_enabled").eq("id", 1).single();
      if (!(token === "USDT" ? w?.is_usdt_withdrawals_enabled : w?.is_withdrawals_enabled)) return J({ success: false, error: "Los retiros estan deshabilitados temporalmente" }, 400);
      payload = { amount, wallet_address: wallet, token_type: token };
    }

    const { data: prev } = await db.from("email_2fa_codes").select("code,created_at,expires_at,attempts").eq("user_id", user.id).eq("purpose", TIPO).is("used_at", null).order("created_at", { ascending: false }).limit(1);
    const last = prev?.[0], edad = last ? Date.now() - Date.parse(last.created_at) : 1e12;
    let code = "";
    if (TIPO === "login" && last && last.attempts < 5 && Date.parse(last.expires_at) > Date.now() + 120000) {
      if (edad < 20000) return J({ success: true, message: "Codigo enviado a tu correo" });
      code = last.code;
    } else if (edad < 30000) return J({ success: false, error: "Espera 30 segundos antes de pedir otro codigo" }, 429);

    const { data: smtp } = await db.from("admin_smtp_settings").select("*").single();
    if (!smtp?.is_enabled) return J({ success: false, error: "El envio de correos no esta activo" }, 500);
    if (!code) {
      code = codigo();
      await db.from("email_2fa_codes").delete().eq("user_id", user.id).eq("purpose", TIPO);
      const { error } = await db.from("email_2fa_codes").insert({ user_id: user.id, purpose: TIPO, code, payload, expires_at: new Date(Date.now() + TTL * 60000).toISOString() });
      if (error) { console.error("codigo:", error.message); return J({ success: false, error: "No se pudo generar el codigo" }, 500); }
    }

    const retiro = TIPO === "withdrawal", wal = String(payload.wallet_address ?? "");
    const titulo = retiro ? "Confirma tu retiro" : "Codigo de inicio de sesion";
    const intro = retiro ? `para confirmar tu retiro de ${payload.amount} ${payload.token_type} a ${wal.slice(0, 8)}...${wal.slice(-6)} usa este codigo:` : "usa este codigo para completar el inicio de sesion:";
    const pie = retiro ? "Si no pediste este retiro, no compartas el codigo y escribe a soporte." : "Si no fuiste tu, puedes ignorar este mensaje.";
    const mail = new SMTPClient({ user: smtp.smtp_user, password: smtp.smtp_password, host: smtp.smtp_host, port: smtp.smtp_port || 587, ssl: smtp.smtp_port === 465, tls: smtp.smtp_port !== 465, timeout: 30000 });
    // deno-lint-ignore no-explicit-any
    await mail.sendAsync({
      from: `${smtp.smtp_from_name || "Imperium"} <${smtp.smtp_from_email || smtp.smtp_user}>`, to: user.email, subject: `${code} es tu codigo de ${retiro ? "retiro" : "acceso"} - Imperium`, "X-Entity-Ref-ID": crypto.randomUUID(),
      text: `Tu codigo de Imperium es: ${code} (expira en ${TTL} minutos)\n\nHola ${p.username}, ${intro} ${code}\n\n${pie}`,
      attachment: [{ alternative: true, data: `<!DOCTYPE html><html><head><meta charset="utf-8"></head><body style="margin:0;padding:24px;background:#f4efe4;font-family:Arial,sans-serif"><div style="max-width:520px;margin:0 auto;background-color:#1c140d;border:1px solid #b8860b;border-radius:12px;padding:28px;text-align:center"><h1 style="color:#e8c15a;margin:0 0 6px;font-size:26px">IMPERIUM</h1><p style="color:#cbb98f;margin:0 0 18px">${titulo}</p><p style="color:#efe6d2;font-size:16px;line-height:1.5">Hola <b>${esc(p.username)}</b>, ${esc(intro)}</p><p style="font-size:36px;letter-spacing:8px;font-weight:bold;color:#e8c15a;background-color:#0f0a06;border:2px dashed #b8860b;border-radius:10px;padding:16px;margin:18px 0">${code}</p><p style="color:#f0a94b;font-size:13px">Expira en ${TTL} minutos.</p><p style="color:#a89a7c;font-size:12px">${esc(pie)}</p></div></body></html>` }],
    } as any);
    return J({ success: true, message: "Codigo enviado a tu correo" });
  } catch (e) {
    console.error("codigo por correo:", e instanceof Error ? e.message : String(e));
    return J({ success: false, error: "No se pudo enviar el codigo. Intentalo de nuevo." }, 500);
  }
});
