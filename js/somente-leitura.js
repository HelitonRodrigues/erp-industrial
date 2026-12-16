/* (14/12/2026) Modo CONSULTA (portaria.html, portaria-dsm.html, portaria-filito.html, programacao-cargas.html).
   Módulo e RPCs de leitura vêm da tag: <script src="js/somente-leitura.js" data-mod="programacao_cargas" data-rpc="prog_planos,..."></script>
   (sem data-mod = portaria).
   Perfil que só VÊ o módulo (ex.: LGP — Logística): nada grava no banco, mesmo que algum botão
   escape das travas da tela. Bloqueia insert/update/delete/upsert, RPCs que gravam e upload no Storage.
   Liberado: leituras, auditoria (log de acesso) e fila de impressão (imprimir é consulta).
   Incluir DEPOIS de js/supabase.js e js/utils.js.
   (15/12) data-mod="*" = CONSULTA GERAL: o js/utils.js carrega este arquivo em TODAS as telas; só liga para
   usuário que não tem NENHUMA permissão de gravar no ERP inteiro (perfil CNS — Consulta, ex.: João Lucas).
   Quem grava qualquer coisa em qualquer módulo não é afetado. */
(function () {
  if (typeof checkPerm !== 'function' || typeof _supabase === 'undefined') return;
  if (window.__somenteLeitura) return;   // já ligado por outra tag nesta tela
  const tag = document.currentScript || {}, ds = tag.dataset || {};
  const MOD = ds.mod || 'portaria';
  const GRAVA = ['create', 'edit', 'delete', 'aprovar', 'assinar', 'cancelar', 'finalizar'];
  if (MOD === '*') {
    const u = (typeof getUser === 'function' && getUser()) || null;
    if (!u || (typeof PERFIS_ADMIN !== 'undefined' && PERFIS_ADMIN.includes(u.perfil))) return;
    const P = u.permissoes || {};
    if (!Object.keys(P).length) return;
    const grava = Object.values(P).some(m => m && (GRAVA.some(a => m[a]) || Object.values(m.abas || {}).some(t => t && GRAVA.some(a => t[a]))));
    if (grava) return;
  } else {
    if (!checkPerm(MOD, 'view')) return;
    if (['create', 'edit', 'delete'].some(a => checkPerm(MOD, a))) return;   // quem grava alguma coisa: tela normal
  }
  window.__somenteLeitura = true;

  const LIVRES = ['auditoria', 'impressao_fila'];
  // RPCs que só LEEM (liberadas). Qualquer outra RPC é bloqueada no modo consulta.
  const RPC_LEITURA = ['portaria_clientes', 'estacoes_status', 'prog_planos', 'prog_publico', 'prog_tg_status', 'branding_publico', 'turnos_publico',
    'rep_contas_listar', 'felis_resumo', 'painel_tv_dados', 'painel_tv_config_ler', 'email_do_login', 'backup_info', 'backup_arquivos', 'backup_ler',
    'backup_estrutura', 'backup_banco_vazio', 'totem_pallet_por_rotulo', 'reclamacao_consultar', 'manifestacao_consultar', 'rastreio_por_ordem',
    'rastreio_por_data_numero', 'rastreio_por_codigo', 'mp_saldos', 'mp_lotes_status', 'mp_extrato', 'funcionarios_custo_hora', 'carregamento_por_ordem',
    'bpf_pessoas_pop', 'bpf_integracao_info', 'lab_rotulo_pallet', 'epi_qr', 'dos_lote', 'dos_busca', 'dos_recall_simulado', 'dos_pessoa', 'dos_periodo',
    'dos_mp', 'dos_lote_extra', 'dos_equipamento', 'dos_cliente_extra', 'dos_cliente', 'dos_carga_docs', 'dos_carga'].concat(String(ds.rpc || '').split(',').map(x => x.trim()).filter(Boolean));
  let _ultAviso = 0, _ultToque = 0;
  // aviso só quando o bloqueio vem de um clique/tecla da pessoa (gravações automáticas ao abrir a tela ficam caladas)
  ['pointerdown', 'keydown'].forEach(ev => document.addEventListener(ev, () => { _ultToque = Date.now(); }, true));
  const aviso = () => { if (Date.now() - _ultToque > 3000) return; if (Date.now() - _ultAviso < 4000) return; _ultAviso = Date.now(); try { toast('Usuário de consulta: só visualizar — não pode incluir, editar nem excluir.', 'warning'); } catch (e) {} };
  const ERRO = { data: null, error: { message: 'Usuário de consulta (somente visualizar).', code: 'SOMENTE_LEITURA' }, count: null, status: 403 };
  // resposta falsa encadeável: .eq().select().single()… e no fim devolve o erro
  const negado = () => new Proxy(function () {}, {
    get(t, p) {
      if (p === 'then') return (ok, ko) => Promise.resolve(ERRO).then(ok, ko);
      if (p === 'catch') return (ko) => Promise.resolve(ERRO);
      if (p === 'finally') return (f) => Promise.resolve(ERRO).finally(f);
      return negado();
    },
    apply() { return negado(); },
  });

  const from0 = _supabase.from.bind(_supabase);
  _supabase.from = function (tabela) {
    const q = from0(tabela);
    if (LIVRES.includes(tabela)) return q;
    ['insert', 'update', 'delete', 'upsert'].forEach(m => { q[m] = function () { aviso(); return negado(); }; });
    return q;
  };
  const rpc0 = _supabase.rpc.bind(_supabase);
  _supabase.rpc = function (fn) {
    if (RPC_LEITURA.includes(fn)) return rpc0.apply(null, arguments);
    aviso(); return negado();
  };
  if (_supabase.storage && _supabase.storage.from) {
    const st0 = _supabase.storage.from.bind(_supabase.storage);
    _supabase.storage.from = function (b) {
      const s = st0(b);
      ['upload', 'update', 'remove', 'move', 'copy'].forEach(m => { s[m] = async function () { aviso(); return ERRO; }; });
      return s;
    };
  }

  // some com os botões de gravar e mostra a faixa "consulta"
  const css = document.createElement('style');
  css.textContent = '[data-perm$=":create"],[data-perm$=":edit"],[data-perm$=":delete"],.del,[title="Excluir"],[title="Editar"],[title^="Excluir"]{display:none!important}'
    + '#ro-faixa{position:sticky;top:0;z-index:50;background:#ede9fe;color:#5b21b6;border-bottom:1px solid #c4b5fd;font:700 13px "Plus Jakarta Sans",Arial,sans-serif;padding:7px 14px;text-align:center}';
  document.head.appendChild(css);
  const faixa = () => { if (document.getElementById('ro-faixa') || !document.body) return;
    const d = document.createElement('div'); d.id = 'ro-faixa'; d.textContent = '👁️ Modo consulta — você pode ver e imprimir; incluir, editar e excluir estão bloqueados.';
    (document.querySelector('.main-content, main, .content') || document.body).prepend(d); };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', faixa); else faixa();
})();
