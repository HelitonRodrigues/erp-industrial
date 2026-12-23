// Leitura de fichas por foto (Gemini). Chave em secret GEMINI_API_KEY.
// body: {prompt, imagens?:[dataURL], urls?:[https...], json?:true, modelo?}  |  {ping:true}
// dez/2026: cada modelo tem limite de 45 s e o total fica abaixo do limite da função (150 s);
// pensamento mínimo (leitura de ficha não precisa raciocinar) e log de cada tentativa.
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const J = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
const BASE = 'https://generativelanguage.googleapis.com/v1beta';
const FILA = ['gemini-3.5-flash', 'gemini-3.7-flash', 'gemini-flash-latest', 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite'];
const LIMITE_MODELO = 45000, LIMITE_TOTAL = 125000;

function b64(buf: ArrayBuffer) {
  const u = new Uint8Array(buf); let s = '';
  for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode(...u.subarray(i, i + 0x8000));
  return btoa(s);
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  const t0 = Date.now();
  const key = Deno.env.get('GEMINI_API_KEY');
  if (!key) return J({ ok: false, erro: 'GEMINI_API_KEY ausente' }, 500);
  const H = { 'x-goog-api-key': key, 'Content-Type': 'application/json' };
  let body: any = {};
  try { body = await req.json(); } catch (_) {}

  if (body.ping) {
    const r = await fetch(`${BASE}/models?pageSize=200`, { headers: H });
    const t = await r.text();
    let nomes: string[] = [];
    try { nomes = (JSON.parse(t).models || []).map((m: any) => m.name).filter((n: string) => /gemini/.test(n)); } catch (_) {}
    return J({ ok: r.ok, status: r.status, modelos: nomes, erro: r.ok ? null : t.slice(0, 500) });
  }

  const parts: any[] = [{ text: body.prompt || 'Descreva a imagem.' }];
  for (const img of (body.imagens || [])) {
    const m = String(img).match(/^data:([^;]+);base64,(.*)$/);
    parts.push({ inline_data: { mime_type: m ? m[1] : 'image/jpeg', data: m ? m[2] : img } });
  }
  for (const u of (body.urls || [])) {
    try {
      const r = await fetch(u, { signal: AbortSignal.timeout(20000) });
      if (!r.ok) return J({ ok: false, erro: 'Não consegui abrir a foto (' + r.status + ')' }, 400);
      parts.push({ inline_data: { mime_type: r.headers.get('content-type') || 'image/jpeg', data: b64(await r.arrayBuffer()) } });
    } catch (e) { return J({ ok: false, erro: 'Não consegui abrir a foto: ' + String(e) }, 400); }
  }
  if (parts.length < 2) return J({ ok: false, erro: 'Nenhuma foto recebida' }, 400);

  const env = Deno.env.get('GEMINI_MODEL');
  const pri = body.modelo || env;
  const fila = pri ? [pri, ...FILA.filter((x) => x !== pri)] : FILA;
  const tentativas: any[] = [];
  for (const modelo of fila) {
    const resta = LIMITE_TOTAL - (Date.now() - t0);
    if (resta < 8000) break;
    const gen: any = { temperature: 0 };
    if (body.json !== false) gen.responseMimeType = 'application/json';
    if (/2\.5-flash/.test(modelo)) gen.thinkingConfig = { thinkingBudget: 0 };
    else if (/^gemini-3/.test(modelo)) gen.thinkingConfig = { thinkingLevel: 'low' };
    const ini = Date.now();
    try {
      let r = await fetch(`${BASE}/models/${modelo}:generateContent`, { method: 'POST', headers: H, signal: AbortSignal.timeout(Math.min(LIMITE_MODELO, resta - 3000)),
        body: JSON.stringify({ contents: [{ role: 'user', parts }], generationConfig: gen }) });
      let d = await r.json().catch(() => ({}));
      if (r.status === 400 && gen.thinkingConfig && /thinking/i.test(JSON.stringify(d))) {
        delete gen.thinkingConfig;
        r = await fetch(`${BASE}/models/${modelo}:generateContent`, { method: 'POST', headers: H, signal: AbortSignal.timeout(Math.min(LIMITE_MODELO, LIMITE_TOTAL - (Date.now() - t0) - 3000)),
          body: JSON.stringify({ contents: [{ role: 'user', parts }], generationConfig: gen }) });
        d = await r.json().catch(() => ({}));
      }
      const ms = Date.now() - ini;
      if (r.ok) {
        const texto = (d.candidates?.[0]?.content?.parts || []).filter((p: any) => !p.thought).map((p: any) => p.text || '').join('');
        let dados: any = null;
        try { dados = JSON.parse(texto.replace(/^```json\s*|```\s*$/g, '')); } catch (_) {}
        console.log(JSON.stringify({ ok: true, modelo, ms, tentativas }));
        return J({ ok: true, modelo, texto, dados, uso: d.usageMetadata || null, tentativas });
      }
      tentativas.push({ modelo, status: r.status, ms, erro: String(d?.error?.message || '').slice(0, 160) });
    } catch (e) {
      tentativas.push({ modelo, status: 'tempo', ms: Date.now() - ini, erro: String(e).slice(0, 120) });
    }
  }
  console.log(JSON.stringify({ ok: false, tentativas }));
  return J({ ok: false, erro: 'Leitor não respondeu a tempo. Tente de novo ou digite os valores.', tentativas }, 503);
});
