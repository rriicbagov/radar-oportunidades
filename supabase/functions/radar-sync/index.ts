// radar-sync: lee data/oportunidades.json del repo público y lo carga en
// public.radar_oportunidades. La llama el GitHub Action "Cargar radar en Supabase".
// No recibe datos: solo lee del repo, así que puede quedar sin JWT.
import { createClient } from "npm:@supabase/supabase-js@2";

const REPO = "rriicbagov/radar-oportunidades";
const RUTA = "data/oportunidades.json";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

// Commit de main: el que manda el Action si coincide con la punta de main; si no, "main".
async function commitDeMain(pedido: string | null): Promise<string> {
  try {
    const r = await fetch(`https://api.github.com/repos/${REPO}/commits/main`, {
      headers: { Accept: "application/vnd.github.sha", "User-Agent": "radar-sync" },
    });
    if (r.ok) return (await r.text()).trim();
  } catch (_) { /* sigue abajo */ }
  return pedido && /^[0-9a-f]{40}$/.test(pedido) ? pedido : "main";
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ ok: false, error: "usar POST" }, 405);
  let pedido: string | null = null;
  try { pedido = (await req.json())?.commit ?? null; } catch (_) { /* cuerpo vacío */ }

  const ref = await commitDeMain(pedido);
  const r = await fetch(`https://raw.githubusercontent.com/${REPO}/${ref}/${RUTA}`, { cache: "no-store" });
  if (!r.ok) return json({ ok: false, error: `GitHub respondió ${r.status}` }, 502);

  let data: unknown;
  try { data = await r.json(); } catch (_) { return json({ ok: false, error: "JSON inválido" }, 422); }
  if (!Array.isArray(data) || data.length < 10 ||
      data.some((x) => !x || typeof x !== "object" || typeof (x as { id?: unknown }).id !== "string")) {
    return json({ ok: false, error: "JSON con forma inesperada (se esperan al menos 10 registros con id)" }, 422);
  }

  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const { data: res, error } = await sb.rpc("radar_cargar", { payload: data, commit_sha: ref });
  if (error) return json({ ok: false, error: error.message }, 500);
  return json({ ok: true, commit: ref, ...res });
});
