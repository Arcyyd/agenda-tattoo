// Envoie les notifications de rappel. Deux appelants :
// - la tâche planifiée de la base (en-tête x-cron), qui envoie les rappels dus ;
// - un utilisateur connecté, qui s'envoie une notification d'essai.
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = {
  "Access-Control-Allow-Origin": "https://arcyyd.github.io",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const reply = (body: unknown, status = 200) => Response.json(body, { status, headers: cors });
const TYPES: Record<string, string> = { tatouage: "Tatouage", retouche: "Retouche", devis: "Devis" };

async function config() {
  const { data, error } = await db.from("push_config").select("*").single();
  if (error) throw error;
  if (!data.public_key) {
    // Premier appel : on crée la paire de clés ; la clé privée ne quitte pas la base.
    const k = webpush.generateVAPIDKeys();
    await db.from("push_config").update({ public_key: k.publicKey, private_key: k.privateKey }).eq("id", 1).is("public_key", null);
    return config();
  }
  webpush.setVapidDetails("https://arcyyd.github.io/agenda-tattoo/", data.public_key, data.private_key);
  return data;
}

async function send(userId: string, message: { title: string; body: string }) {
  const { data, error } = await db.from("push_subs").select("endpoint,sub").eq("user_id", userId);
  if (error) throw error;
  let sent = 0;
  for (const s of data) {
    try {
      await webpush.sendNotification(s.sub, JSON.stringify(message), { TTL: 3600, urgency: "high" });
      sent++;
    } catch (e) {
      const code = (e as { statusCode?: number }).statusCode;
      console.error("envoi impossible", code);
      if (code === 404 || code === 410) await db.from("push_subs").delete().eq("endpoint", s.endpoint);
    }
  }
  return sent;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const cfg = await config();
    if (req.headers.get("x-cron") === cfg.cron_secret) {
      const { data, error } = await db.rpc("claim_reminders");
      if (error) throw error;
      let sent = 0;
      for (const r of data) {
        const d = r.data;
        const when = new Date(r.starts_at).toLocaleString("fr-FR", { timeZone: "Europe/Paris", weekday: "long", day: "numeric", month: "long", hour: "2-digit", minute: "2-digit" });
        const who = [d.prenom, d.nom].filter(Boolean).join(" ") || "Sans nom";
        sent += await send(r.user_id, {
          title: (r.kind === "veille" ? "Demain : " : "Bientôt : ") + (TYPES[d.type] ?? "Rendez-vous") + " · " + who,
          body: when + (d.lieu ? " · " + d.lieu : ""),
        });
      }
      return reply({ due: data.length, sent });
    }
    const token = (req.headers.get("authorization") ?? "").replace("Bearer ", "");
    const { data: { user } } = await db.auth.getUser(token);
    if (!user) return reply({ error: "non autorisé" }, 401);
    return reply({ sent: await send(user.id, { title: "Mon agenda", body: "Les notifications fonctionnent." }) });
  } catch (e) {
    console.error(e);
    return reply({ error: "erreur" }, 500);
  }
});
