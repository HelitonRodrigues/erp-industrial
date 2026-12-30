# ERP Industrial Silicate — estado e plano de trabalho

> Contexto de domínio (regras de pallet, aditivo, sobra, dívidas técnicas):
> ver `.claude/skills/erp-silicate/SKILL.md`. Leia antes de calcular qualquer coisa.

## Situação atual

**Pré-produção.** Heliton (gerente de produção) está alimentando cadastros e
testando módulo a módulo.

Isso define a prioridade: **fazer primeiro o que fica mais caro depois.**
Enquanto não há usuários, errar RLS ou schema custa quase nada. Depois do
go-live, custa parada de linha.

## Estado do plano

```
[x] C    Sidebar colapsa a 0px + persiste em localStorage        CONCLUÍDO
[x] 0    BACKUP  Pro✓ + dump noturno✓ + restore validado (load ao vivo)✓
[ ] 0.5  Projeto Supabase de staging permanente (opcional, custa compute)
[x] 1    Auth Supabase✓ + anon key✓ + RLS baseline✓ + 1c por perfil nas sensíveis✓
[~] 2    TODOS os fallbacks apagados✓ (silenciosos + schema-strip) — só falta 001_baseline (opcional)
[x] 2.5  Helper db() + espalhado em ~20 módulos (todos os fluxos de dado)✓
[~] 3    js/regras.js✓ — TONELAGEM✓ + PALLET✓ + EFICIÊNCIA✓ (núcleo fechado); falta snippet 95 (Heliton) + aposentar colunas de peso antigas
[x] 4    limit/filtro queries abertas — relatorios page-load 100% (compras/qualidade/epi/carreg/gerencial/bpf/RH)✓; RPC de agregado deferida (baixo valor em pré-prod, justificado)
[~] 4.5  Fotos base64 → Storage (+ incluir Storage no backup) — EM ANDAMENTO (investigando código)
[ ] 5    Deep-links entre módulos (?equip=&aba=)
[ ] 6    Tokens de design + Lucide + varrer os 10.431 style=
[ ] 7    Quebrar bpf/manutencao/laboratorio/compras (opcional)
[ ] 8    Offline-first (IndexedDB) nos 4 fluxos de campo
```

**Ao concluir um item, marque `[x]` aqui e faça commit.** Este arquivo é a
memória do projeto entre sessões.

## Item 1 — Auth + RLS ✅ núcleo fechado (sessão 2026-08-05)

**No ar e testado:**
- **A** — 5 users no Supabase Auth; `usuarios.auth_id` linkado.
- **B** — RLS nas **124 tabelas** + policy `baseline_authenticated_all`
  (`authenticated` pode tudo, anon nada). As 6 policies `{public}` antigas removidas.
- **C** — `doLogin()` → `signInWithPassword`; backdoor `sadm@fabrica.com` e
  `senha_hash` no cliente removidos; `doLogout()` faz `signOut`. Contrato
  `erp_user` mantido (40 módulos intactos). Commit `d8c5b9c`.
- **D** — `service_role` → **anon key** nos 3 clients (`js/supabase.js`,
  `epi-qr.html`, `importar-romaneio.js`). Páginas públicas + import de romaneio
  via RPC SECURITY DEFINER: `branding_publico`, `rastreio_por_codigo`,
  `rastreio_por_data_numero`, `rastreio_por_ordem`, `carregamento_por_ordem`,
  `epi_qr`, `turnos_publico`, `importar_romaneio`. Commits `bac031c`+`f4c2cf6`.
  **Provado:** deslogado, `funcionarios.select('*')` → `[]` (RLS bloqueia anon).
  Login + dashboard + módulos OK como `authenticated`.

**Falta (refino, não bloqueia):**
- ✅ **1c FEITO (escopo sensível):** helper `auth_perfil()` + `usuarios` self-read
  (protege `senha_hash`; testado ALM vê 1, SADM vê 5). Helper dinâmico
  `auth_pode_modulo(mod)` que lê `perfis.permissoes` → `planejamentos_custo` e
  `folhas_pagamento` travados ao módulo `custo_precificacao` (segue o `perfis.html`:
  muda lá, o banco acompanha). Testado: ALM bloqueado (`data:[]`), SADM/SGR acessam.
  Resto operacional fica na baseline (ok p/ 5 users de confiança); espalhar quando quiser.
  ⚠️ Dívida: `perfis` tem 2 formatos (novo por-id nos 5 users reais; antigo
  capitalizado nos perfis sem user). Normalizar no item 2.
- Limpezas: dropar `senha_hash` (morto), onboarding `criarSADM` p/ Auth, rehidratar sessão nova aba.
- ✅ Bug frota **400 RESOLVIDO**: `frota_veiculos` estava sem colunas (drift) —
  `ADD COLUMN IF NOT EXISTS` alinhado ao schema do `frota.html`.
- ✅ Landmines **RESOLVIDAS**: os 3 setup scripts com `DISABLE ROW LEVEL SECURITY`
  (frota_veiculos, planejamentos_custo, folhas_pagamento) → `ENABLE` + policy base (`376b113`).
- ⚠️ `custo-precificacao.html` era mantido **pelo DONO** (regra antiga: não editar, passar
  snippet). **MUDOU na sessão 2026-08-07:** o Heliton pediu pra eu **editar direto no GitHub**
  (ele baixa de volta como base). Editei muito a aba **planejado x realizado** — ver memória
  `custo-precificacao-aba-planejado-realizado` (o que foi feito + o que falta) e
  `testar-custo-precificacao-local` (como testar contornando login, com os dados reais dele).
  Funcional pronto e testado; **falta:** preenchimento do realizado da planilha (só o Heliton
  salva — sem meu acesso ao Supabase; dados espalhados em log diário + CUSTO REAL de MAIO
  desatualizada) e o layout ⑤ (agrupar aditivo/pallet). Sempre `git pull` no início.
Ponto de retorno: tag `antes-item-1`.

## Item 2 — fallbacks silenciosos (feito, sessão 2026-08-06)

- **7 fallbacks silenciosos removidos** → trocados por `db()` (surge o erro):
  `producao.html` ×2 + `aferidor.html` ×2 (`producao_pallets`, tiravam codigo/equipe),
  `compras.html` ×1 (`_saveResiliente`, tirava historico/obs),
  `almoxarifado.html` ×2 (save de produto, tirava estoque_maximo/codigo_especificacao).
  Bônus: writes de estoque (`estoque_atual`) e de OP blindados com `db()`.
- **Detectores inertes** (`carregamento.html`, `desgaste.html`): mostram banner de
  migração, não corrompem; ficam como rede de segurança.
- **Schema alinhado (ADD COLUMN IF NOT EXISTS)** p/ os fallbacks virarem código morto:
  `producao_pallets.equipe`; `frota_veiculos` (17 colunas do setup); `compras_cotacoes/
  pedidos/recebimentos` → `historico jsonb`, `obs text`; `barracoes.layout jsonb`;
  `almoxarifado` → `estoque_maximo numeric`, `codigo_especificacao text`.
- Helper **`db(promise, ctx)`** em `utils.js` — retorna o mesmo `{data,error}`, só loga+toasta erro.
- **db() espalhado em ~20 módulos** (saves/deletes/writes silenciosos → visíveis):
  producao, almoxarifado, expedicao, carregamento, laboratorio, manutencao, portaria,
  solicitacoes, epi, aferidor, produtos, funcionarios, linhas, turnos, rh, escala,
  equip-gerais, equip-linhas, motivos, planejamento. Tail menor (abastecimento níveis
  de bomba, terceiros status, bpf, custos) fica gradual.
- **Fallbacks de schema REMOVIDOS** ✅ — colunas confirmadas/adicionadas no banco,
  depois trocados por `db()`: funcionarios(certificacoes/custos), abastecimento_entradas
  (valor_danfe/valor_litro), terceiros_remessas(itens/autorizado_por_id/assinatura_autorizador)
  + terceiros_servicos(anexos), frota_veiculos(dadosExtras), manutencao(extrasNovos:
  +tempo_previsto), escala(turno2). **Zero fallback de schema silencioso no sistema.**
  Órfão inofensivo: `_strip` (def sem uso) em terceiros.html:541 — limpar algum dia.
- **Falta:** `001_baseline.sql` (dump do schema como fonte única) + disciplina de migrations.

## Item 3 — js/regras.js (em andamento, sessão 2026-08-06)

Fonte única de cálculo. Estratégia acordada com o Heliton: **um cálculo de cada vez,
com piloto, ele confere o número, só então espalha.** Primeiro cálculo: **TONELAGEM.**

- **Passo 1 — modelo do peso (commit `2b56eb5`).** Faltava peso do produto como
  campo: estava embutido no nome ("...10kg"), então ninguém convertia certo.
  Novo campo **`produtos.peso_unidade_kg`** (numeric, opcional) + input no
  `produtos.html` (salvar/editar/limpar/detalhe). SQL rodado pelo Heliton:
  `alter table produtos add column if not exists peso_unidade_kg numeric;`
  Heliton preencheu todos: saco 10/20/25 → 10/20/25; Concentrado → 10; Big Bag → 1000;
  Granel (contado por tonelada) → 1000. Modelo universal:
  **`toneladas = quantidade × peso_unidade_kg ÷ 1000`** (granel c/ peso 1000 se auto-corrige).
- **Passo 2 — `js/regras.js` + piloto (commit `bb36989`).** Criado `js/regras.js`
  (funções PURAS, sem DOM/banco, sem valor chutado): `Regras.toneladas(qtd,pesoKg)`,
  `Regras.normalizarNome(s)`, `Regras.pesoUnidadeKg(nome,produtos)` (match por nome
  normalizado; **retorna null se falta peso — nunca chuta**). Testado no node (10/20/25,
  Big Bag, granel, entrada inválida, lookup). Piloto no **`custos.html`**: as 2 contas de
  custo/ton (`renderCustoTon` + `renderCustoProduto`) **deixaram de assumir 10 kg/saco**
  (bug `pesoSaco=0.01`) e usam `peso_unidade_kg`. Produto sem peso ou nome divergente
  **não entra na tonelagem** → banner amarelo + "⚠️ sem peso" por linha (protocolo #7,
  nada de número errado silencioso). Heliton validou o número ("no meu ponto de vista está ok").
- **Passo 3 — espalhar (commit `29db10b`).** Descoberto: peso estava **fragmentado em 4
  nomes** — `peso_unidade_kg` (já era convenção no `insumos.html`), `peso_saco`
  (só `expedicao`), `peso`/`peso_embalagem` (só `almoxarifado`, com extração-do-nome).
  Nenhum código **escreve** os 3 últimos → estavam vazios. Unificado tudo em
  **`peso_unidade_kg`**: `expedicao.html` (peso por item + rótulo) e `almoxarifado.html`
  (ficha técnica MP = peso × sacos) passam a lê-lo, com nomes antigos + extração só como
  retrocompatibilidade. `dashboard.html` fora (tonelada vem de custo/custo-por-ton).

- **Passo 4 — PALLET (commit `482ae91`).** Segundo cálculo. `regras.js` ganhou
  `sacosDePallets(itens)`, `totalSacos(itens,sobra)`, `palletsCheios(itens)`,
  `palletsFisicos(itens,sobra,sobraOcupa)` (puras, testadas no node — inclui 3300 sacos
  = 18 cheios + 60 sobra → 19 pallets). No `producao.html`: helper `_lerItensPallet(div)`
  (única leitura de DOM) + os **5 sites** duplicados (calcProdOP, calcTotaisOP,
  calcEficienciaOP, validação, SAVE) passam a chamar `regras.js`. Estrutura do array
  `pallets` persistido preservada byte a byte. Heliton validou ("está ok").
- **Passo 5 — EFICIÊNCIA DE PRODUÇÃO (commit `e2d1fef`).** Terceiro cálculo.
  `regras.js`: `metaSacos(capHora,horas)` + `eficienciaProducao(sacos,meta)`. Comentário
  fixo de que **NÃO** é o fator de planejamento do `planejamento.html` (`perda = brutos ×
  (100−efic)/100` — entrada de planejamento, não medição; não unificar — alerta da skill).
  No `producao.html`: os 3 pontos que faziam `capHora×h` e `sacos/meta×100` (save,
  calcEficienciaOP, performance do OEE) passam a chamar `regras.js`. Número idêntico.
- **Bug de lógica achado pelo Heliton no piloto (commit `331b2fd`, validado).** A meta
  de produção usava horas **TRABALHADAS** (`capHora × htProduto`) → trabalhar mais
  inflava a meta e nunca batia. Correto: meta fixa = `capHora × horas DISPONÍVEIS
  planejadas` (`getHorasDispDia`, ex: 6,23h). Ex.: 500 sc/h × 6,23h = **3.115** (antes
  7,10h × 500 = 3.550). Corrigido na tela (`calcEficienciaOP`, rateando as horas
  disponíveis por produto pelo tempo gasto) e no valor salvo (`eficiencia`, fallback p/
  horas trabalhadas se sem planejamento). **OEE performance NÃO muda** de propósito:
  usa tempo de máquina rodando (definição correta de OEE; a disponibilidade do OEE já
  cobre planejado×real — mudar as duas contaria em dobro).

- **Passo 6 — DISPONIBILIDADE (commit `58ad629`).** `Regras.disponibilidade(ht,hp)` =
  `(HT−HP)/HT×100`, consolidando 3 cópias no `producao.html` (KPI do dia, resumo do dia,
  tabela por linha). Número idêntico (refactor puro). NÃO é a disponibilidade do OEE
  (base horas brutas do planejamento) — essa fica separada de propósito.

**Bug `sacosPorPallet:95` — RESOLVIDO (verificado 2026-08-07).** Conferido o
`custo-precificacao.html`: CAULIM25 já está `sacosPorPallet: 77` (linha 287), L20=91,
CONC=180. Não há mais nenhum `95` de pallet (os `95` restantes são largura CSS, preset
de eficiência 95% e valor de folha — não relacionados). O Heliton corrigiu numa edição
manual anterior. Nada a fazer. (Obs.: a SKILL ainda cita o `95` como bug aberto —
desatualizada nesse ponto.)

**Bug GRANEL no custos.html — CORRIGIDO (sessão 2026-10-06).** `renderCustoTon` e
`renderCustoProduto` pesavam o apontamento da OP direto (`toneladas(qtd, 1000)`), mas o
granel é apontado em **kg** → 1000× a mais (set/2026: 1.563.899 t na tela; real 7.256,9 t,
sendo 1.558,2 t de granel). Agora convertem antes por `Regras.qtdNaUnidadeDoProduto` pela
unidade do cadastro (mesma regra do `producao.html`); coluna "Sacos" mostra "t" e Custo/Saco
fica "—" para produto em massa. `carregamento.html` não tem o bug (granel fora do estoque
físico). ⚠️ Mesmo bug em `almoxarifado.html:montarFichaTecnica` (tela legada de saída por
produção; também usa aditivo `sacos/9` para todo produto) — não corrigido, confirmar se ainda é usada.

**Falta no item 3 (único, não bloqueia):** **aposentar** `peso_saco`/`peso`/`peso_embalagem`
(migração aditiva: dropar as colunas mortas semanas depois, já sem uso real).

## Item 4 — limit/filtro nas queries abertas (em andamento, sessão 2026-08-07)

Escolha do Heliton: **passe completo e caprichado** (janela server-side por tela),
não trava de segurança genérica. Disciplina de piloto (Heliton confere cada tela).

**Mapa (agente Explore):** ~140 "queries abertas" reportadas, MAS o scanner tem
**falsos positivos** — queries "builder" (`let q=…; if(x) q=q.eq(…)`) que filtram
nas linhas seguintes (ex.: `insumos.html:2069` já filtra por data/OP). Escopo real
menor. `relatorios.html` **já filtra a maioria por período** (`.gte/.lte data`,
recarrega no botão "🔍 Filtrar" via `carregarAba()`); só as exceções precisam.

**REGRA CENTRAL — cada tela tem uma janela diferente; errar esconde dado (protocolo #7):**
- **Período** (relatórios) → filtrar por `data` do seletor `f-ini/f-fim`. Maioria já faz.
- **Estado atual** (férias, pedidos em aberto) → filtrar por status/vigência, NÃO por data.
- **Contagem** (KPI "total de X") → usar `select('*',{count:'exact',head:true})`, sem trazer linhas.
- **Recente-N** (tabela que mostra `.slice(0,60)`) → `.order(data desc).limit(N)` com N>exibido.
- **Histórico por entidade** (ficha de EPI do funcionário) → paginar por entidade.
- **Saldo/agregado** (estoque, ABC) → NÃO dá filtro simples; precisa **RPC/view** (0 hoje) — sub-projeto.

**Feito:** `relatorios.html` aba RH (commits `089abaa`+`6939d94`) — `rh_ferias`
→ `.order(data_inicio desc).limit(200)` (tabela mostra 60, KPIs pegam atuais/futuras
do topo; não some nada); `rh_escala` → query de **contagem** (era só `escalas.length`).
⚠️ Lição: o 1º piloto filtrou férias por status e escondia as "concluídas" da tabela/
export — corrigido. **Ler TODOS os usos de uma query antes de limitar.**

**Feito 2 (sessão 2026-08-10) — exceções do relatorios + helper `safeCount`:**
Novo `safeCount` (traz `r.count` sem baixar linhas) ao lado do `safe`.
- `abaCompras` (`bba20ac`): total→count; em-aberto/atrasado/valor→`.in('status',abertos)`
  (estado atual, qualquer idade); tabela+export→`.order(created_at desc).limit(500)`;
  solicitações por status→`.select('status')`. KPIs idênticos (atrasados ⊂ abertos).
  Export passou a cobrir 500 recentes (era "tudo") — teto `REC_MAX` documentado.
- `abaQualidade` (`573ff4c`): `caulim_analises_externas`→`.eq('status','vigente')`
  (vencida = vigente c/ validade passada; demais status não usados). Mesmos números.
- `abaEpi` (`b67b27f`): total/vencidos/a-vencer→count (`.lt/.gte/.lte` batem com o
  compare do cliente em date E timestamp — sem risco de borda); tabela (mostrava TODAS,
  sem slice) + export→`.limit(500)`.
Smoke test de cada aba local (login fake, RLS bloqueia anon → renderiza 0 sem quebrar,
0 erro JS). **Números reais o Heliton confere autenticado na produção** (RLS me bloqueia).

**Feito 3 (sessão 2026-08-10) — família "logs":** `abaPortaria` e `abaAbastecimento`
já eram por período (nada a fazer); `abaExpedicao` idem (KPIs somam o período, NÃO
podem levar `.limit` sem quebrar o total — total só via RPC/sum, subprojeto). Único
furo real: `abaCarregamento` `romaneios` (`e81bb32`) — "pendentes" é estado atual mas
vinha por recência (`limit 500`), escondendo romaneio antigo pendente → trocado por
`.or('status.in.(recebido,em_carregamento),status.is.null')` (URL PostgREST conferida).

**Feito 4 (sessão 2026-08-10) — últimas queries abertas de page-load (`ced9b92`):**
`abaGerencial` — `epi_entregas` (pull de tudo p/ contadores vencidos/a-vencer) → count
no Promise.all; `epiEntregas` removido do `_dadosGerencial` (não era lido). `abaBpf` —
`bpf_ncs` era `select('*')` sem janela → total→contagem, abertas (estado atual)→
`.or('status.neq.encerrado,status.is.null')`, tabela+export→limit(500). URLs conferidas,
smoke limpo. **Varredura final:** todas as demais `select('*')` de page-load do relatorios
já têm janela (período/status/limit) ou são catálogo pequeno (frota, bombas, naturezas/
centros, equipamentos, prestadores). **Passada de CORREÇÃO de page-load do relatorios: COMPLETA.**

**Resta (otimização, não correção — NÃO bloqueia; precisa de mim escrevendo SQL + o Heliton rodando):**
1. **Subprojeto RPC/view** (0 RPCs hoje): agregados que hoje baixam linhas p/ somar no
   cliente — almoxarifado (alertas de estoque: `estoque_atual < estoque_minimo`, comparação
   coluna×coluna que PostgREST não faz sem view/RPC), ABC, e os totais de período do
   `abaGerencial`/expedição/carregamento (count/sum server-side). Precisa backup fresco.
2. **Exports sob demanda** (`pdfEpi`/`pdfGerencial`/`csvEpi`/`csvExpedicao`/…): puxam
   `select('*')` completo — mas rodam SÓ no clique e export quer dado completo; deixar
   como está (janelar perderia dado). Só virar paginado se algum dia um export estourar.
3. Fora do relatorios: revisar "queries abertas" reais dos outros módulos (scanner tinha
   falso-positivo — ver mapa acima).

## Item 4.5 — Fotos base64 → Storage (em andamento, sessão 2026-08-10)

**Mapa (agente Explore) — onde há base64 no banco:**
| tabela.coluna | módulo | tipo | comprimido? |
|---|---|---|---|
| `linhas_producao.foto` | linhas.html | 1 img | ❌ RAW → era a anomalia de 17MB |
| `frota_veiculos.foto` | frota.html | 1 img | ✅ maxD1000 jpeg0.82 |
| `frota_veiculos.componentes[].foto_componente` | frota.html | array | ✅ maxD800 jpeg0.75 |
| `frota_veiculos.documentos[].data` | frota.html | array | ❌ RAW (aceita PDF/office cru!) |
| `manutencao.fotos_servico` / `assinaturas_servico` / `assinatura` | manutencao+frota | array+png | ✅ fotos jpeg0.75; assinatura png canvas |
| `manutencao_docs.url` | manutencao.html | base64 OU link | ❌ (opcional) |
| `terceiros_remessas.assinatura(_autorizador)` + `.itens[].fotos[]` | terceiros.html | png + array | assinatura png; fotos jpeg0.78 |
| `terceiros_servicos.anexos[]` | terceiros.html | array | ✅ jpeg0.80 |

Anomalia 17MB **resolvida**: era `linhas_producao.foto` cru (NÃO `barracoes.layout`, que
é só `{ordem,rotulos}` pequeno). `_supabase.storage` só é usado no **`bpf.html:9160-9214`**
(bucket **`documentos`**, modelo híbrido `url`/`path_storage`/`conteudo_base64`) — TEMPLATE
a seguir. **`backup.yml` só faz `pg_dump`, NÃO cobre Storage** (o "+Storage no backup" do 4.5 é step novo).

**Fase 1 FEITA (`50222a1`, no ar):** compressão canvas no `linhas.html:previewFotoLinha`
(maxD 1000, jpeg 0.82, = frota). Teste e2e: PNG 5.6MB → JPEG 109KB (−98,1%). Fotos
existentes encolhem quando o Heliton reenviar. Code-only, sem tocar no banco.

**Fase 2 — frota.documentos: FEITA no branch `feat/frota-docs-storage` (`0592e4a`, NÃO na main/prod).**
`uploadDocVeiculo` virou híbrido (≤4MB base64, >4MB → bucket `documentos`, fallback base64
se o Storage falhar); `renderDocsVeiculo` lê `data||url` (retrocompatível). Testado local:
≤4MB→base64, 5MB sob anon→fallback (sem crash), render dos dois formatos, 0 erro. **PENDENTE
p/ mergear:** o DONO testar o upload REAL autenticado (subir doc >4MB num veículo e ver ir
pro Storage), confirmar RLS/visibilidade do bucket `documentos`. Só então merge→main.

**Fase 2 (resto — sub-projeto, precisa BACKUP FRESCO + Heliton):** demais módulos reusando
o helper do bpf. Ordem por ganho: linhas.foto → frota.documentos (PDF/office crus) →
frota.foto/componentes → manutencao.fotos_servico → terceiros fotos/anexos. Assinaturas
(png canvas pequenas) por último/nem migra. Backfill dos base64 existentes (script único).
Migração ADITIVA em 3 deploys por módulo (protocolo #3). Adicionar step de backup do bucket
no `backup.yml`. Sites de escrita a mudar: `linhas.html:231/234/235`, `frota.html:2813-2827/
2250` e `:2154/2167/2248/2229/2257/2259`, `manutencao.html:3553/3544`, `terceiros.html:534-540/
548/544` e `:711-714/718/717`.

## Item 0 — Backup (estado)

1. [x] Supabase **Pro** (backups diários, 7 dias)
2. [~] Dump manual offsite — coberto pelo Actions; cópia local é extra opcional
3. [x] **GitHub Actions com dump noturno** — `.github/workflows/backup.yml`,
   03:00 BRT, artifact `erp-backup` (retenção 14 dias). Testado verde (run #3).
   - Region: `sa-east-1`. Host real do pooler: **`aws-1`**-sa-east-1 (não aws-0).
   - Secret `SUPABASE_DB_URL` = URI do **Session Pooler** (IPv4). Só o Heliton edita.
   - Pegadinha resolvida: o runner resolve `pg_dump` pro 16 → version mismatch
     com o servidor 17.6. Fixado chamando `/usr/lib/postgresql/17/bin/pg_dump`.
   - Senha do banco foi resetada p/ alfanumérica (evita URL-encode). NÃO quebra
     o app: ele autentica via API key (JWT), não via senha do Postgres.
4. [x] **Restore validado — incl. load ao vivo.** Dump de 32.79 MB (run #3).
   `pg_restore --list` + restore a seco OK, e **load ao vivo** num cluster PG18
   descartável (`initdb` trust, porta 5433). Só funciona com o dump **COMPLETO**
   (não `--schema=public`), pra trazer os schemas `auth`/`extensions`/`storage`
   de que as tabelas do app dependem. Resultado: 124 tabelas public criadas e
   populadas, **0 erro em tabela do app**; `producao_pallets=292` (bate com o
   snapshot pré-backfill das 11:44). Únicos erros: extensão `supabase_vault` e
   role `authenticated` — ruído interno do Supabase. **Backup provado restaurável.**
   - Um projeto Supabase de staging *permanente* (0.5) fica opcional (custa
     compute); só vale quando for testar migrations/RLS de verdade (item 2).
5. PITR só no go-live — em pré-produção, backup diário basta.

## Diagnóstico — RESOLVIDO (sessão 2026-08-05)

1. **Rastreabilidade — corrigido.** `producao_pallets` tinha `codigo` mas **não
   tinha `equipe`**. O fallback disparava em todo insert e, ao remover `equipe`,
   levava o `codigo` junto → **292/292 pallets sem código** (mas 0 expedidos —
   tudo pré-produção, nenhum dano de campo). Fix aplicado:
   `alter table producao_pallets add column equipe text` + backfill
   determinístico do `codigo` (`LINHA-DATA-OP-Pnnn`). Validado com pallet novo;
   `sem_codigo = 0`.
   ⚠️ Os fallbacks em `producao.html:1600-1607` **continuam no código** — agora
   inertes, mas mascarariam drift futuro. Remover no item 2.
2. **Base64 — baixa urgência.** `frota_veiculos` 2.4 MB + `terceiros_remessas`
   824 kB + `manutencao` 744 kB ≈ 4 MB. Item 4.5 pode esperar.
   Anomalia p/ investigar: `linhas_producao` com **17 MB** (config não deveria
   pesar isso — provável JSON/base64 escondido).
3. **Aditivo — sem vazamento.** Aplicado só em `L20` (20 kg) e `CONC` (=10 kg);
   **zero** em 25 kg / Big Bag / Granel. `CONC` no custo **É o 10 kg** (rótulo
   "Concentrado" é só cosmético — renomear algum dia). A checagem 3:1 ainda não
   foi fechada: a dosagem g/saco não está no modelo (reforça o item 3 —
   `js/regras.js` como fonte única da dosagem).
4. **`sacosPorPallet` do 25 kg — corrigido.** 95 → **77** (commit `b066971`).

## Módulo Ensacadeiras (sessão 2026-10-08)

Pesagem saco a saco da **Linha 3** (2 bicos). Sem Node-RED.
- **Coletor** (`coletor-ensacadeira/`, fica FORA do repo — o `config.json` tem o token):
  Node.js puro (sem npm), tarefa do Windows "Silicate - Coletor Ensacadeira" que liga
  com o PC (SYSTEM, AtStartup, reinicia se cair). Lê Modbus TCP 192.168.0.7, unit 1/2,
  HR 80–85 a cada 100 ms. Captura no **SP1** (borda): 1º peso estável após 150 ms, ou
  mediana das 5 últimas em 1 s; rearme < 1 kg. Fila persistente `fila.json` + CSV mensal.
- **Banco** (migração 047): `ensacadeira_sacos` (1 linha/saco, `evento_id` único →
  reenvio não duplica), `ensacadeira_status` (upsert por linha+bico), `ensacadeira_tolerancias`,
  `ensacadeira_coletores` (só hash do token, sem policy). Coletor grava SÓ pela RPC
  `ensacadeira_enviar(p_token,…)` SECURITY DEFINER; anon não lê nem grava tabela nenhuma.
- **Tela** `ensacadeiras.html` (grupo Produção, abas aovivo/historico/config). Peso ao vivo
  por **Realtime broadcast** (canal `ens-<linha_id>`, coletor manda via REST
  `/realtime/v1/api/broadcast` ~5x/s; saco também vai pelo canal na hora). Cliente separado
  só para isso — o `_supabase` do ERP tem realtime desligado. Banco a cada 2 s como reserva.
- **v1.1 (mesmo dia)** — 1º teste real: unit 2 sem resposta travava o laço único → bico 1 lido
  ~1x/s → SP1 (pulso curto) perdido, 30 sacos e só 1 gravado. Corrigido: um laço e uma conexão
  por bico, bico mudo cai para 1 leitura/s, TID não exigido (casar pelo unit), e rede de
  segurança `sem_sp1` (grava na retirada o último peso estável). Tolerância padrão 10 kg −150/+200 g,
  20 kg −200/+300 g, 25 kg −250/+350 g — chute inicial, o Heliton ajusta na aba Configuração.
- **v1.2.0 — regra de captura do Heliton (09/10):** SP1 é o peso programado que fecha o pistão (ex.: 10,30).
  Grava a **1ª leitura com SP1=1** (`metodo='sp1'`), sem esperar estável — o estável do indicador sobe
  depois (10,80) e não é o peso real (balança de chão dá 10,10–10,20). Só conta saco que **começou do zero**
  (armou abaixo de `rearme_kg`) e chegou no SP1; pistão fechado antes do SP1 (entupimento) **não grava**.
  Rede de segurança `sem_sp1` e captura por estável/mediana **removidas**. `tempo_ms` = tempo de enchimento
  (saiu do zero → SP1). Tolerância acima do 10 kg subiu p/ 0,50 (leitura no SP1 ≈ 10,30–10,40).
- **Acompanhamento (048)** — topo da aba Ao vivo: turno **automático** (hora atual × `turnos.calendario`,
  só turnos da escala ativa; sobreposição → vale o que começou por último), encarregado e equipe da
  linha **automáticos** (blocos turno/turno2/turno3 da `escalas` ativa), produto escolhido e **fixado**
  (`ensacadeira_acompanhamento`, 1 aberto por linha), "Limpar tudo" fecha e abre outro. Tabela por bico
  (sacos, t, pallets = sacos ÷ `capacidades` do produto, médio, leves, sobrepeso, ritmo, eficiência vs
  `linhas_producao.produtos[].capHora` casado pela família `produtos.linhas`) + produção por hora.
  A RPC grava `produto` e `acompanhamento_id` em cada saco novo.
  **Toda a aba Ao vivo** (cards dos bicos, KPIs, gráficos, últimos sacos) conta a partir de `inicioVivo()`
  (início do acompanhamento → senão do turno → senão do dia): "Limpar tudo" zera a tela inteira.
  Histórico continua por data, sem relação com o acompanhamento.
  Modal do Limpar tudo tem 2 modos: "só zerar a tela" (padrão) ou "zerar e APAGAR o Histórico" — DELETE de
  `ensacadeira_sacos` da linha com `capturado_em < agora`; exige `ensacadeiras.historico:delete` + digitar APAGAR; vai pro addLog.
- **v1.3.0 + migração 049 (10/10):** coletor numa conexão só (fila serializada, timeout 300 ms, leitura
  prioritária do bico perto do SP1). **Nada abaixo de 10 kg vira saco** (coletor `captura.min_valido_kg` e
  a RPC também barra: só 10–100 kg). **Amostra:** subida do zero ao pico em < 1 s = amostra do bico →
  `ensacadeira_amostras` (não conta saco; canal `amostra`). **Níveis:** coletor lê os níveis programados
  (registrador em `config.json > niveis`, descoberto com `procurar-nivel.bat`) → `ensacadeira_status.sp1_prog..sp3_prog`;
  mudança vira linha em `ensacadeira_niveis_hist`. Tela: abas novas **Turnos** (cada turno do dia montado pelos
  sacos: 1º/último saco, sem movimento no início/fim, paradas > 5 min, status "pendente de ajuste" — só
  visualização, ajuste/fechamento a definir; **não grava nada em producao.html**), **Amostras**, **Níveis**.
  Ao vivo: bicos no topo; "Ritmo agora" = sacos dos últimos 10 min × 6; "Ritmo médio" = só tempo produzindo
  (intervalo > 5 min = parada); produção por hora só dentro do horário do turno. Histórico com coluna/filtro turno.
- ⚠️ Policies provisórias `ens_*` (da 1ª versão) ficaram restritas a `authenticated`;
  podem ser apagadas (a baseline cobre).

## Protocolo de trabalho

1. **Nunca duas camadas no mesmo commit.** Cálculo e layout separados — se o
   número sair errado, tem que dar para saber qual dos dois causou.
2. **Módulo piloto antes de espalhar.** Padrão: `producao.html`.
3. **Migração sempre aditiva, em 3 deploys:** adiciona coluna → código escreve
   nas duas e lê da nova → remove a antiga semanas depois. Nunca `DROP` ou
   `RENAME` numa passada.
4. **`git tag antes-item-N` + dump fresco** antes de cada item.
5. Itens que mexem em dado (1, 2, 3, 4.5) exigem **backup testado antes**.
6. `css/style.css` e `js/utils.js` afetam os 37 módulos de uma vez. Mais
   cuidado que em qualquer `.html` isolado.
7. **Não esconder falha.** Nada de `.filter(Boolean)` ou `try/catch` vazio para
   silenciar elemento ausente ou erro de query. Se falhou, tem que aparecer.
8. Nunca digitar ou manipular senha e credencial do Heliton — pedir a ele.
9. **Modal sempre abre na frente (regra do Heliton, 24/12/2026).** Qualquer modal/janela aberto a partir de outro
   (ocorrência, confirmação, detalhe, “abrir ordem”…) fica SEMPRE por cima do que já está aberto — nunca atrás.
   Implementação: contador global de z-index (`frente(id)` → `style.zIndex=++ZTOP`) chamado em toda abertura;
   navegação em camadas dentro do mesmo modal (Produto › Pedido › Ordem) com trilha clicável e “← Voltar”.
   Vale para telas novas e para qualquer modal mexido daqui para frente.

## Escopo — o que NÃO construir

Nada fiscal ou contábil: NF-e, CT-e, SPED, EFD-Reinf, eSocial, apuração de
ICMS/ST, folha. Trabalho infinito, sem valor competitivo, e errar dá multa.
O ERP é o **sistema de operação**; integra com emissor fiscal ou exporta para
o contador.

A vantagem real deste sistema sobre Protheus/SAP é ser feito para **uma**
fábrica específica. Não generalizar.

## Portaria × Carregamento (sessão 2026-10-10, migração 050)

- **portaria.html** reescrita, abas: Fila · Ordens de carregamento · Motoristas · Histórico.
- **Ordem em PDF**: arrasta/escolhe o PDF ou cola print (Ctrl+V). PDF com texto → pdf.js 3.11.174
  (cdnjs, carregado só quando usa); imagem ou PDF escaneado → Tesseract.js 5.1.1 ('por', jsdelivr).
  `lerOrdemDeTexto(pecas)` lê pela POSIÇÃO do texto (rótulo → valor abaixo; colunas pela linha de
  cabeçalho #/CLIENTE/PRODUTO/QTD./FRETE/UNIDADES; "Cidade/UF · PEDIDO"; mapa do baú "6º"+pedido).
  Testado com o modelo "ORDEM DE EMBARQUE E CARREGAMENTO RC-xxxxxx". Sempre abre **conferência
  editável** antes de salvar. PDF vai para Storage `documentos/portaria/ordens/`.
- **Banco (050)**: tabela `motoristas` (cadastro de carga; ≠ `lenha_motoristas`); `romaneios` + caminhao,
  paletes, bags, sacos, mapa (jsonb), arquivo_path, portaria_id, liberado_em/por; `romaneio_itens` + frete,
  unidades, ordem_entrega; `portaria` + romaneio_id, motorista_id, placa2, cpf, observacao, registrado_por,
  inicio_carregamento, iniciado_por, fura_fila_motivo, finalizado_por.
- **Fila**: ordem de chegada. Próximo da vez = 1º com ordem vinculada. Iniciar outro antes pede motivo
  (`fura_fila_motivo`, vai pro histórico/log). Sem ordem não perde a posição.
- **Status**: portaria `sem_ordem → aguardando → carregando → finalizado`; romaneio
  `recebido → em_carregamento (portaria liberou) → carregado (carregamento.html salvou) → finalizado (pesou saída)`.
- **carregamento.html**: lista padrão = "Liberadas pela portaria" (em_carregamento/carregado); modo pátio
  só mostra em_carregamento (ou carga já começada). `vigiarOrdensPortaria()` confere `romaneios` a cada 20 s
  (não roda com carga aberta) e avisa "Portaria liberou a ordem X".

## Certificado de análise na carga (sessão 2026-10-10, migração 051)

- Laudo continua por **OP** (laboratorio.html → aba Laudo; caulim saco, bag e granel — `_lauUnidade`: bag/granel = t).
- Ao **finalizar**, `_lauGravarArquivo()` grava a folha (`docCertificado`) em Storage `documentos/laudos/<numero>.html`
  → `lab_laudos.arquivo_path`. Laudo finalizado antes disso grava ao ser aberto. Link direto:
  `laboratorio.html?laudo=<id>&imprimir=1`.
- **js/certificados.js** (Carregamento e Portaria): `certVincularCarga()` ao salvar a carga — pallet → `producao_pallets.lancamento_id`
  (OP) → laudo finalizado → `lab_laudo_carregamentos` (origem 'carregamento', qtd/unidade/kg/cliente/ordem/placa). Granel (sem pallet)
  usa o laudo finalizado mais recente do produto, `sugerido=true`. OP sem laudo/rascunho → aviso "avise o Laboratório".
  `certDaCarga/certDaOrdem/certImprimir/certHtml` para listar e imprimir.
- Carregamento abre a carga salva com o bloco "📜 Certificado de análise" (botão "Buscar de novo"). Portaria mostra na pesagem de
  saída ("entregar ao motorista") e cita os números no romaneio de saída.
- Portaria: lixeira em ordens (qualquer situação sem pallet carregado; caminhão vinculado volta a "sem ordem"), fila,
  carregando (sem pallet) e histórico.
- **Iniciar carregamento (052)**: modal em 3 passos — confere caminhão/ordem (clientes e produtos), **tara obrigatória**
  (dica: última tara da placa) e **unidade de carregamento** (barracões: Unidade 01/02/03, multi). Botão só libera com tudo
  preenchido. Grava `portaria.peso_tara/tara_em/tara_por/unidade_carregamento` e `romaneios.unidade_carregamento`;
  carregamento.html mostra "🏭 Carregar na Unidade X" no card da ordem e no modo pátio.
- **Certificado POR LOTE (certificados.js)**: cada item da carga vai para o laudo do SEU lote (OP do pallet → lote bipado →
  granel sem lote = mais recente do produto). 13 bags 261002B + 13 bags 261003B = 2 linhas em `lab_laudo_carregamentos`
  (unidade 'bag'/'sc'/'t'). `certImprimir(laudoId, linkId)` injeta o quadro "Fornecimento (esta remessa)" (cliente,
  quantidade do lote, data, ordem, placa) na folha do Storage antes de "Identificação do produto".
- **Saída sem pallet (053)**: líquido da balança − nº pallets × `empresa_config.peso_pallet_kg` (28 kg; editar na saída
  vira padrão) = `peso_produto`. Nº de pallets = itens com pallet de produto em saco (bag e granel não contam), contado
  de `carregamentos.itens`. `peso_esperado` = sacos × `produtos.peso_unidade_kg` + bags + granel; tela mostra a diferença.
- **Fila (v5)**: uma lista só em grade — carregando (verde; verde-escuro = carregado, pesar) em cima, depois a fila por chegada.
  Quadro "Unidades" no topo (barracões) com a placa e o tempo de quem está carregando em cada uma. Sem coluna lateral.
- **Fechamento do dia (054)**: aba com KPIs do dia (caminhões, t de produto, sacos, bags, granel, pallets, tempos), tabela por
  caminhão (produtos do Carregamento; sem carga salva, da ordem) e resumo por grupo (`produtos.linhas[0]`) e por unidade
  (SC/UN/T). "Fechar o dia" grava `portaria_fechamentos` (1 por data, snapshot) e imprime A4 paisagem.
- **Produto da ordem × produtos.html (054)**: `casarProduto()` — apelido conferido (`produto_aliases`) → nome igual → parecido
  por palavras com peso/medida/tipo batendo (seguro só com folga; senão "⚠ confira"). Conferência da ordem tem a coluna
  "Produto no ERP"; salvar grava `romaneio_itens.produto_id/produto_erp` e o apelido. carregamento.html usa `produto_erp`.

### Portaria v6 (fila compacta, carga bipada, documentos da saída)
- Fila em linhas compactas (`.frow`): carregando no topo (verde), depois fila por `hora_chegada` com desempate `created_at`/`id` (`ordemChegada`). Editar chegada sem mexer na hora mantém a hora exata. "↩ Voltar para a fila" mantém a posição.
- Produto: ordem sem número de variação ("CAULIM BIG BAG – BRANCO") casa com a variação 01; com "02" no texto vale a 02.
- Motoristas: 👁️ visualizar (somente leitura, botão Editar), ✏️ editar, 🗑️ excluir.
- `cargaDaOrdem(numero)` lê `carregamentos.itens` (QR bipados) → grupos produto+lote. Aparece na pesagem de saída e em "Ver ordem". Na saída re-liga os lotes ao laudo (`certVincularCarga`).
- Ao confirmar saída abre `#m-docs`: romaneio de saída (bruto da portaria, pallets, carga conferida com certificado por lote, entregas, termo, 4 assinaturas) + 1 certificado por lote. Reimpressão pelo Histórico (🖨️).
- Certificado só existe se o Laboratório finalizou o laudo do lote; granel sem lote usa o último laudo finalizado do produto.

### Carregamento × Portaria (abas para encarregados)
- **📄 Ordens da portaria**: romaneios `recebido` (portaria ainda não clicou "Iniciar"). Mostra se o caminhão já está na fila (posição), pallets a separar, estoque liberado e onde está (barracão). Estoque é dividido na ordem da fila (`ordensEsperando` → `analisarItemOrdem(l,usado)`): a ordem do 1º caminhão usa primeiro.
- **🚪 Fila da portaria**: só leitura, lê `portaria` (sem_ordem/aguardando/carregando) com a mesma ordem da portaria.html (`_ordemChegada`). Atualiza a cada 20 s junto com `vigiarOrdensPortaria`.
- **Modo pátio**: 3 abas grandes (CARREGAR / ORDENS / FILA) — `_patioAba`, `patioOrdensHtml`, `patioFilaHtml`. Só CARREGAR abre câmera/carga.
  Tocar no card abre a ordem em tela cheia (`patioVerOrdem` → `#pt-ordem`, produtos + entregas + PDF), FECHAR volta para a mesma aba.
  ORDENS/FILA mostram só o que está na ordem (texto da ordem, sem conta de estoque, sem toneladas). Total = itens em pallet
  Visual por cor (público com pouca leitura): VERDE = pode carregar · AZUL = só ver (⛔ ainda não carrega) · AMARELO = esperando na portaria.
  Botões separados: ▶ CARREGAR (verde) e 👁️ VER ORDEM (contorno azul); a ordem aberta tem ⬅ VOLTAR e só mostra ▶ CARREGAR AGORA se liberada.
  (`romaneio_itens.unidades` com "N plt"; sem essa coluna → item com produto do ERP que não é bag/granel). Outros itens aparecem, mas fora do total (`resumoOrdemPatio`).
- Abas novas não estão em `MODULO_FUNCIONALIDADES` (utils.js) → aba sem registro = liberada.

### Aferidor — etiqueta de pallet em MEIA FOLHA A4 (econômica)
- Linhas que não são 25kg/bag/granel: `rotuloLabelHTMLSimples` agora é a metade de BAIXO da folha A4 (210 × 148 mm, laser); a metade de cima sai em branco (`paginaMeiaA4`).
- Economia de toner: sem faixa preta no produto, nº do pallet vazado (só contorno, `-webkit-text-stroke`), rótulos em cinza, linhas de 0,25 mm, logo pequeno em cinza (empresa_config.logo). Rodapé QUALIDADE sai SEMPRE com [X] APROVADO marcado (impressão é antes da análise; reprovado risca à mão / QR mostra a situação real). Sem campo "Visto".
- QR: correção Q, 44 mm máx./36 mín., tamanho exato para laser (`qrSvgLocal(..., pontosPorMm=23.6)`; a térmica continua com 8 pontos/mm). Testado: lê a 300 e a 100 dpi com borrão.
- Rótulo completo (25kg/bag/granel) mantém o layout; só tirou fundos cinza, bordas grossas e o quadrado cheio do logo.
- Big bag não é pallet: `_ehBag(pp)` / `_unid(pp)` trocam "Pallet" por "Bag" nas duas etiquetas, no seletor do modal e no aviso; rastreio.html mostra "Código do Bag" quando o produto é big bag.

### Portaria v7 (QR bipados, tolerância, fechamento)
- "🔎 Ver os N bipados" (saída e Ver ordem) abre `#m-qr` (`abrirBipados`): por produto+lote, um cartão por pallet/bag em ordem do nº do código (`-P001` → 1). Bag aparece como BAG.
- Líquido do produto × produto carregado: tolerância `TOL_KG=200` (±). Dentro = verde, fora = vermelho (saída, fechamento e romaneio impresso).
- Fechamento do dia: por caminhão 👁️ visualizar romaneio (sem imprimir, `imprimirSaida(id,true)`), 🖨️ reimprimir, ↩ `voltarParaCarregamento` (portaria → carregando, limpa saída/bruto; romaneio → em_carregamento para corrigir no Carregamento; depois pesa de novo). `acharPassagem()` acha o registro também no dia carregado do Fechamento.
- ↩ **Devolver ao carregamento (antes da saída, 055)**: na Fila (caminhão "carregado") e no modal de saída, `devolverAoCarregamento` → romaneio `em_carregamento` + `devolvido_em/devolvido_por`; a carga salva continua. Carregamento mostra "A PORTARIA DEVOLVEU"; o encarregado abre (CONTINUAR), tira pelo código (pátio: **🗑️ TIRAR PALLET/BAG DO CAMINHÃO** → lista por nº → `patioTirarConfirma`; computador: ✕), bipa outro e salva — o RPC devolve ao estoque o que saiu (`p_devolver`) e a ordem volta a `carregado`.

### Login (index.html) — foto na tela toda + logo gigante atrás do cartão (056)
- Fundo: img/hero.avif em tela cheia com véu navy; símbolo da Silicate em SVG (verde-limão) gigante atrás do cartão; nome da empresa vazado embaixo; hora/turno no canto. Sem avatar, sem logo pequena.
- Entra com **e-mail OU nome de usuário** (`usuarios.login`). Sem @ → `rpc('email_do_login')` → e-mail → `signInWithPassword`.
- "Lembrar de mim": guarda {ident, nome} em localStorage (`erp_login_email`) → cartão "Entrando como Luciano Brito [Trocar]", só pede a senha.
- Senha só de números: no celular (`html.movel`) o campo abre teclado numérico (`inputmode=numeric`); botão "Minha senha tem letras" troca e fica guardado (`erp_login_senha_letras`) — para quem ainda tem senha antiga.
- usuarios.html: campo "Nome de usuário" (sugere pelo 1º nome, sem repetir), mostrado na tabela; senhas novas/redefinidas só números, 6 a 12 (`SENHA_OK`).
- carregamento.html abre direto no MODO PÁTIO em celular/tablet (`ehCelularOuTablet`), salvo se a pessoa tocou em SAIR.

### Aviso de mudança no Status das Linhas (sessão 2026-10-13, migração 057 + função `push-linhas`)
- **Fonte**: gatilho `lab_status_linha` em `laboratorio` (insert/update de status/linha/data/hora). Mantém `linhas_status_atual`
  (status da análise mais nova de cada linha; análise atrasada mais velha não muda nada) e, quando o status MUDA, grava
  `linhas_status_eventos` + `realtime.send` no canal público `linhas-status` (evento `mudou`, payload só linha/status/produto/turno)
  + `net.http_post` (pg_net) na função `push-linhas`. Falha do aviso não trava o laboratório: fica em `push_resultado.erro_gatilho`.
- **Telas (opção 5)**: `js/alerta-linhas.js` (`AlertaLinhas.iniciar({aoMudar, faixa})`) no dashboard e no aferidor. Som gerado no
  navegador por status (OK ding-dong · Ajuste bipe · Manutenção 3 toques · Parada sirene, repete a cada 10 s até "OK, VI", máx. 5 min),
  aviso grande na cor do status no topo. Canal ao vivo + banco a cada 15 s (`id > último`); evento > 15 min não toca. Botão 🔔
  fixo: navegador exige 1 toque para liberar som (botão vermelho pisca até isso); menu testar/desligar nesta tela (localStorage
  `erp_alerta_som`)/celular. Aferidor ganhou a faixa "Status das Linhas" (`#al-faixa`, lê `linhas_status_atual`). Dashboard recarrega
  (`init({silencioso:true})`) quando muda. TV/PC fixo: Chrome com `--autoplay-policy=no-user-gesture-required` dispensa o toque.
- **Celular (opção 1, Web Push)**: menu 🔔 → "Receber avisos neste aparelho" → escolhe status → permissão → `pushManager.subscribe`
  → `push_inscricoes` (upsert por endpoint) → teste. Funciona com o ERP fechado e sem login (login só para cadastrar). iPhone só
  com o ERP na Tela de Início. Som = padrão do aparelho; Parada/Manutenção vibram mais e ficam na tela (`requireInteraction`).
  `sw.js` ganhou `push` + `notificationclick` (abre o dashboard).
- **Função `push-linhas`** (verify_jwt=false, auth própria): `chave` (gera o par VAPID na 1ª vez em `push_config` — sem policy,
  só service_role; a privada nunca sai do servidor), `enviar` (pega eventos pendentes de forma atômica, últimos 30 min, filtra
  por `status_filtro`/`linhas_filtro`, 404/410 desliga a inscrição), `teste` (exige JWT do usuário). `npm:web-push@3.6.7`
  (criptografia conferida no Deno: payload decifrado com http_ece, JWT VAPID válido). Código em `supabase/functions/push-linhas/`.

### App Android "Avisos Silicate" (sessão 2026-10-13, migração 058)
- Por quê: Web Push com o ERP fechado só toca o som padrão do celular (1 por site). O app toca o som de CADA status no volume de
  ALARME (sobe ao máximo enquanto toca e volta), mesmo no silencioso. Parada repete a cada 10 s até "OK, VI" (máx. 5 min).
- Código em `app-android/` (Java puro, sem AndroidX; OkHttp 4.12; minSdk 26, target 34; tela feita em código, sem XML de layout).
  **No GitHub vai zipado em `.github/app-android.zip`** (subir 1 arquivo pelo celular); `.github/workflows/apk-avisos.yml`
  descompacta, monta com Gradle 8.7/AGP 8.5.2 e publica `AvisosSilicate.apk` em Releases (tag `avisos-vN`, versionCode = run number,
  então instala por cima). Chave fixa `app-android/app/silicate-avisos.jks` (senha no build.gradle) — sem ela cada build teria
  assinatura diferente. `.vercelignore` tira `.github`/`app-android`/`*.jks` do site.
- Serviço em primeiro plano `specialUse` + wake lock parcial + pedido de "não otimizar bateria"; liga no boot e após atualizar.
  Escuta o canal Realtime `linhas-status` (WebSocket Phoenix, anon, canal público): qualquer `broadcast` = "vá conferir";
  confere via RPC `linhas_status_publico(p_desde_id)` (SECURITY DEFINER, anon; só últimos 30 min) a cada 30 s de reserva.
  Ao ligar não toca o passado; evento > 15 min não toca. Tela: estado, linhas agora (`linhas_status_atual_publico()`), abrir ERP
  (Chrome — WebView não imprime), escolher status (SharedPreferences), testar sons. Sons em `res/raw` (mesmos do js/alerta-linhas.js).
- Sem SDK Android no ambiente do Claude: compilado só contra stubs da API (javac) — 1º build real é no Actions.
- **📺 Painel de Metas por DLNA (TvDlna.java, sessão 2026-10-14):** para TVs sem Chromecast (Samsung/LG…). Código da TV digitado
  no app (prefs `tv_codigo`) → WebView invisível 1920×1080 abre `painel-metas.html?tv=COD&largura=1600&captura=1` (página fixa a
  viewport em 1600 CSS px, esconde botões e marca `window.__painelPronto` / `__painelErro`) → foto JPEG → servidorzinho HTTP no
  celular (porta 8077, headers DLNA JPEG_LRG) → SSDP M-SEARCH (MediaRenderer/AVTransport, MulticastLock) acha as TVs, lê a descrição
  (friendlyName + controlURL do AVTransport) → SOAP Stop + SetAVTransportURI (DIDL imageItem.photo) + Play. Repete a cada 5 min,
  "Mandar de novo agora", "Parar"; roda no AvisoService (WifiLock), volta sozinho após reiniciar (`tv_ativa`).
  `usesCleartextTraffic=true` (TV é http) + ACCESS_WIFI_STATE/CHANGE_WIFI_MULTICAST_STATE. Fluxo SOAP+foto testado contra TV falsa
  (Python): Stop → SetAVTransportURI → TV buscou a foto (image/jpeg) → Play. Captura da WebView fora da tela: não testável aqui.

### Painel de Metas para TV (`painel-metas.html`, sessões 2026-10-13/14, migração 059)
- Módulo `painel_metas` (grupo Produção, "Painel de Metas (TV)"). **v2 (pedido do Heliton): tela CLARA e linguagem simples**
  (público com fundamental incompleto): "Fizemos X sacos · A meta era Y · Faltaram Z" / "Passou Z da meta 👏"; "Máquina rodando:
  Rodou 13 horas e 16 min · A meta era … · Faltou …". Cabeçalho do cartão = 👍 BATEU / 👎 NÃO BATEU (meta de PRODUÇÃO).
  Frase do dia ("1 de 4 linhas bateu a meta…"), turnos 👍/👎, últimos 6 dias ✓/✗ e 🔥 sequência. Sem %, sem jargão, sem nomes.
  Meta mostrada em número inteiro arredondado para CIMA (não existe 0,2 saco); toneladas com 1 casa.
- Dia: ONTEM (Brasília); sem OP ontem → último dia com OP. `?data=` força. Atualiza a cada 5 min e na virada do dia; Wake Lock.
- Cálculo em `Regras.metaDaOP` (js/regras.js) — mesmas metas da OP (conferido em node contra efic_disp/efic_prod gravados).
  Turno PARADO conta meta cheia com 0; produto sem média/h fica fora (aviso); fontes de média/h deduplicadas por nome.
- **TV sem espelhar (059):** `painel_tv` (1 linha, código de 8 letras/números sem 0/O/1/I/L, sem policy) +
  `painel_tv_codigo(p_novo)` (logado; gera/troca) + `painel_tv_dados(p_codigo,p_ini,p_fim)` (anon; ≤62 dias; só OP sem
  encarregado/equipe, seções do planejamento, média/h das linhas, unidade dos produtos). Página: logado → tabelas; senão com
  `?tv=CODIGO` (guardado em localStorage `painel_tv_codigo`) → RPC; senão tela "digite o código". `vercel.json` rewrite `/tv`.
  Botão **📺 Passar para a TV** (logado): `PresentationRequest([painel-metas.html?tv=COD]).start()` → lista de Chromecast/Google TV
  do Chrome (a TV recebe a página; não é espelhamento) + plano B: navegador da TV em `<host>/tv` + código. "Trocar código"
  desliga TVs antigas. Bluetooth/DLNA/Miracast não são possíveis a partir de página web (sem API) — por isso Cast + código.
- **⚙️ Dia e linhas (060):** `painel_tv.config` jsonb `{dia, dia_ate, linhas}` — vale para TODAS as TVs (e a foto DLNA).
  `painel_tv_config_ler(p_codigo)` (logado sem código; TV com código) e `painel_tv_config_salvar(p_config)` (logado). Dia fixo
  vale até o fim de `dia_ate` (checkbox "Amanhã volta sozinho para o automático", padrão marcado) e depois volta para ontem.
  `linhas` null = todas (linha nova entra sozinha). `?data=` da URL ainda tem prioridade.

### Laboratório — Status das Linhas (correção 2026-10-14)
- Bug: o cartão só aceitava análise da MESMA data+turno da OP mais nova da linha; como a OP é lançada depois do turno, durante o
  turno a OP mais nova é a de ontem e o cartão ficava "Sem análise" com teste lançado (dashboard funcionava porque usa a última
  análise). Agora `renderDashLinhas` usa a **análise mais nova da linha** (data+hora) + selo de idade ("há 2 h" / "⚠️ há 3 dias");
  `carregarOpsDash` (🔄) só recarrega as análises. Clicar no cartão **abre a última análise** (`verAnalise`); "📋 todas" filtra a lista.
- `laboratorio.html?analise=<id>` abre a análise direto. Dashboard: cartão "Como a linha está agora" abre a última análise num
  modal (`verAnaliseLinha`, reaproveita `#modal-dia`) com botão "Ver análise completa no Laboratório →" (antes ia direto para o lab).

### Produção — MODO PÁTIO (sessão 2026-10-15)
- `producao.html` ganhou o **modo pátio** (`#pz`, funções `pz*`): abre sozinho em celular/tablet (`pzMovel`), `?patio=1` força,
  botão "📱 MODO PÁTIO" no topo; "🖥️ SAIR" volta para a tela normal e fica guardado (localStorage `erp_prod_modo_patio`).
- Público com pouca leitura: **uma pergunta por tela**, botão grande, sem sigla (horímetro = "relógio da máquina").
  Início: botão LANÇAR PRODUÇÃO + "O que já foi lançado" hoje/ontem (✅ por linha × turno; cinza "falta" já abre o lançamento
  com linha/dia/turno; linha que a escala não põe no turno não aparece; turno de hoje que não começou = "depois").
  Passos: linha → dia (hoje/ontem/anteontem/outro) → turno (aviso grande se já lançado = duplicaria) → quem trabalhou (vem da
  **escala** da semana: encarregado + membros da linha naquele turno) → produto (os da família da linha, ⭐ mais feitos primeiro;
  "ver todos") → relógio: começou em (maior H.F da linha, igual `lBuscarHorimetro`; corrigível) e quanto marcava no fim (valida
  menor/ >24 h; "76.743" = milhar) → quantidade: − N + por capacidade de pallet (bag = "bags", granel = "cargas de 14.000 kg"),
  sobra (num pallet / solta) e saco vazio estragado → outro produto? (o H.I encadeia no H.F) → paradas (turno tem / rodou /
  ficou parada, "falta explicar X"; motivo em botões + hora parou/voltou) → conferir (com "mudar" em cada item, 👍/👎 meta pelo
  `Regras.metaDaOP`, "mais informações": lenha, lote MP, lote aditivo, recado) → SALVAR.
- **Sem conta própria:** `pzSalvar()` abre o `#modal-lanc` escondido, preenche (data, linha, turno, encarregado, equipe,
  `addProdutoOP(dados)`, `addParadaOP(dados)`, extras) e chama o MESMO `salvarLanc()` — que agora **retorna true/false**
  (`_salvou` logo após o insert). Lote, pallets do estoque, horímetro da linha, baixa de insumos e efic_disp/efic_prod iguais
  ao computador. Recado vai em `obs` com prefixo "[pátio]". Testado com Playwright (mock): concentrado 19×180+60 = 3.480,
  bag, granel 4×14.000+2.800, parada, troca de dia/turno pela conferência (escala recarrega), desktop não abre sozinho.
- Vários produtos no turno (sem limite; o mesmo produto pode repetir): H.I de cada um = H.F do anterior (0→10, 10→20…);
  "Teve outro produto?" lista numerada + TOTAL DO TURNO (`pzSomaTxt`, soma por unidade). Conferência: com 1 produto mostra
  "Fizemos/meta/faltaram"; com vários, UM veredito do turno (`metaDaOP.producao.bateu`) + uma linha por produto.
  Nº da OP é gerado sozinho no salvar (`gerarNumOP`, OP-LLL-AAAAMMDD-NNNN) e aparece na tela "PRODUÇÃO SALVA".
  Testado: 4 produtos na Emitec (2 h cada, Liga repetido) → produtos_op com HI/HF encadeados, 5.580 sacos, ht 8.

## Felisbina — Grade do mês e Resumos (10/2026)
- Aba **Grade do mês** (`tab-grade`, permissão `felisbina.grade`): dias × itens do setor, igual às abas da planilha (SILICATE/TOPDRY/PREPARADOR/TINTAS). A célula é o TOTAL do dia daquele tipo; grava via RPC `felis_ajustar_dia` (migração 061), que substitui os lançamentos não-ficha do dia/tipo e, na produção, refaz a baixa pela ficha. Consumo de insumo: a célula manda no total, a parte da ficha fica.
- Aba **Resumos**: visões por setor (Overview produção/carregamento) e **Compilado de insumos**. Liberado = final + carregado. Estoque de segurança = `felis_itens.estoque_minimo`.

## Escala 5x2 — 42h (sessão 2026-10-17, base: "Plano_Escala_5x2_Silicate_V4")
- **Turnos novos** (os antigos ficaram intactos): `1º - Manhã 5x2 (42h)` 07:20–16:44 (almoço 11–12), `2º - Tarde 5x2 (42h)`
  16:24–01:19:30 (janta 19–20), `3º - Madrugada 5x2 (42h) L2` 00:59:30–07:40 na máquina (lanche 03–04; jornada até 09:20:30 em apoio).
  Máquina roda Seg–Sáb; cada pessoa faz 5 jornadas (folga rotativa). Passagem de 20 min nas trocas.
- **calendario._regime** = escala da PESSOA `{escala, jornadas, noturna:'nao'|'22-5'|'turno', fim_jornada}`. O calendário continua
  sendo o horário da MÁQUINA (Produção/Custo leem só os dias). turnos.html: `jornadaComputadaSeg` (hora noturna 52min30s; '22-5' CLT,
  'turno' = acordo no turno inteiro) → 8h24 × 5 = 42h nos três (conferido com o PDF; etapa 40h também fecha 8h00).
  Horários com segundos: `calcMinutos` ignora os segundos (máquina T = 7h55, N = 5h41).
- **custo-precificacao**: CP-0012 "Novembro/2026 — Escala 5x2 (42h)" = cópia do CP-0011 (out) com os turnos trocados
  (Manhã→M 5x2, Noite→T 5x2, Madrugada→N 5x2), calendário de nov (feriados 2, 15, 20; domingos folga) e 2 produtos novos no mapa.
  Equipes iguais às de outubro (as 13 contratações do plano ainda não existem no cadastro).

## Programação de Cargas (sessão 2026-11-11, migração 118)
- Tela `programacao-cargas.html` (módulo `programacao_cargas`, grupo Logística). Calendário Semana/Mês + lateral Atrasadas/Sem data.
- Tabela `programacao_cargas` = 1 linha por **pedido** (chave única, ex.: A01MRV): planilha CARREGAMENTOS + Salescode juntos, nunca duplica.
  Data que vale: `data_manual` (arrastada na tela) > `data_planilha` > `data_salescode`. Soltar na data original limpa a manual.
- Capacidade do dia: planejamento ATIVO do mês em `planejamentos_custo` (mais recente) × `turnos.calendario` × eficiência da seção
  (mesma conta do `calcHorasSecao`); folga/feriado = 0. Produto → família pelo nome (Big Bag→Bag, 25 kg→Linha 25kg, 20 kg→Linha 20kg,
  concentrado/Liga/Sikal/Geoplus 10 kg→Concentrado 10kg, impermeabilizante, granel). Linha Original/revenda = "sem linha" (não conta).
  As cargas enchem as horas das linhas na ordem do dia; Linha 2 divide horas entre Bag e 25 kg. Financeiro (aval/aprovação/em aberto)
  aparece tracejado roxo e não conta capacidade nem atraso.
- Carregado: botão na tela (só `programacao_cargas:edit`), planilha (célula da Data Coleta verde ou Nota preenchida) ou pedido que
  SAIU da lista do Salescode (= faturado). Mexeu na mão → `carregado_manual=true` e os syncs não sobrescrevem.
- Sync: RPCs `sync_planilha(p_token,p_linhas)` e `sync_salescode(p_token,p_itens)` (SECURITY DEFINER; token em `integracao_tokens`
  sem policy; usuário logado não precisa de token). Lista curta (<5 / <3) não altera nada (proteção contra página que não carregou).
  Planilha: `docs/integracoes/planilha-carregamentos.gs` (Apps Script, a cada 10 min, sem PC). Salescode não tem API: lê os cartões da
  tela (`docs/integracoes/salescode-coletor.js`) — roda no navegador do PC do Heliton (tarefa agendada) ou como favorito.
  Botão "Importar planilha (.xlsx)" na tela faz o mesmo que o Apps Script.

### Programação de Cargas v2 — só Salescode + representante (migração 119/120)
- Planilha saiu do fluxo (Heliton decidiu): tela sem "Importar planilha"; os pedidos que vieram dela ficam como "fora do Salescode".
  Data que vale: `data_manual` (data da FÁBRICA, arrastada) > `data_salescode` (data do representante) > `data_planilha` (legado).
- 119: pedido normalizado no servidor (`^[A-Za-z0-9]+`, maiúsculo) — o Salescode mostra "A01MRV" e "A01MRV prog." em lanes
  diferentes e isso duplicava. 120 (inclui a 119): colunas `representante`, `comprador`, `detalhes` jsonb, `detalhes_em`;
  `sync_salescode` devolve `precisa_detalhe` (novos, status mudou ou >20 h) e `sync_salescode_detalhes(p_token,p_det)` grava.
- Extensão v1.1 (`docs/integracoes/salescode-extensao`): depois da lista, abre `/ret/pedido/view/<id>` (4 em paralelo, mesma
  sessão do Chrome) e lê pelos RÓTULOS (TreeWalker de nós de texto: REPRESENTANTE, COMPRADOR, ENTREGA PROGRAMADA, OBSERVAÇÕES E
  INFORMAÇÕES, TRANSPORTADORA, PLACA / MOTORISTA, CPF / CNPJ, NOME FANTASIA, CIDADE/UF da ENTREGA, condições, pagamento DDL).
  Guarda `detalhes._bruto` (até 400 textos da página) para ajustar a leitura sem precisar do PC. Parser testado só com página
  simulada a partir do PDF do pedido — conferir `_bruto` na 1ª leitura real.
- Tela: filtro por representante, 👤 no cartão, tag "Salescode dd/mm → Fábrica dd/mm", modal da carga com os detalhes,
  "＋ Carga manual" (pedido fora do Salescode; junta sozinho se o código aparecer depois) e
  "📄 Relatório por representante" (A4 paisagem, cabeçalho da empresa, uma página por representante: pedido, cliente, cidade,
  produto, qtd, data Salescode, data fábrica (⚠ quando diferente), situação, transportadora; período + atrasadas/sem data/financeiro).

### Programação de Cargas v3 — programação por linha + link do representante (migração 121)
- `js/programacao-motor.js` (`ProgMotor`): conta única usada pelo ERP e pelo link público — produto do Salescode → produto do
  produtos.html (apelido `produto_aliases` → nome igual → parecido, regra do `casarProduto` da portaria; "BRANCO 2" = "02"),
  família por `produtos.linhas[0]`, linha (Big Bag/25 kg = Linha 2; se a Linha 2 está parada no plano, vão para onde o plano ativou;
  resto = linhas com o produto ativo; `linha_manual` do pedido manda), capacidade do dia (plano ativo × turnos × eficiência),
  `encaixarDia` e `livre(iso,cargas,fam)`.
- Tela: mini-mês com ocupação por dia (clique na semana / no dia), abas por linha (Todas, Linha 2, Linha 3, Emitec, Longa Vida,
  Revenda), "O que produzir" (produto do ERP × dia, total da semana, ocupação/“faltam”/“cabem”), colunas da semana com cartões
  (pedido em destaque, produto do ERP colorido, ⚠ sem vínculo), lateral Atrasados / Sem data / Produtos sem vínculo (liga e grava
  em `produto_aliases`, vale também na Portaria). Modal do pedido troca data da fábrica e linha. PDF por representante continua.
- Link público `programacao-rep.html?c=CODIGO` (sem login): RPC `prog_publico(p_codigo)` (anon, SECURITY DEFINER) devolve os
  pedidos do representante + a carga de TODOS sem cliente/representante (só data, itens, linha, status) + planos (sem equipe) +
  turnos + produtos + apelidos; a página faz a mesma conta e mostra dias livres de Big Bag e 25 kg em 4 semanas (seg–sáb).
  Atualiza a cada 2 min. `prog_links` (1 código por representante; '*' = link geral do Heliton, todos os produtos e pedidos);
  `prog_link_gerar(p_rep,p_trocar)` (logado) gera/troca. Tela "🔗 Links dos representantes": gerar, copiar, WhatsApp, trocar.
- **📄 Ver pedido** (modal do pedido): espelho do pedido do Salescode montado de `detalhes._bruto` (`lerPedidoBruto` → cliente,
  condições, itens com valor, pagamento, endereços de cobrança/entrega, frete com itens), cabeçalho da empresa, imprimir/salvar PDF.
  Conferido com o texto real de A01MNN e A01MP7 ("Sem itens de frete."). Só aparece depois que a extensão leu a página do pedido.
- **✓ Carregado pede a data** (`#m-ck`, `salvarCarregado`): padrão hoje, atalhos Ontem/Anteontem/data programada; não aceita futuro.
  Hoje grava a hora de agora; outro dia grava 12:00 daquele dia. Já carregado: "✏️ Data do carregamento" no pedido e ✏️ em 📦 Carregadas.

### Programação de Cargas — baixa pela BALANÇA (migração 122, extensão v1.2)
- Portal de Relatórios da balança (`http://45.184.42.85:8007`, login do Heliton no Chrome): Consulta Ticket (POST com `inicio/fim/_csrf`)
  lista os tickets; a impressão `/relatorio/ticket/impressao/<ticket>` tem STATUS, placa, motorista, tabela de itens
  (Pedido · Cliente · Quantidade · Peso · Produto), Pesagem Final (Data/Hora, peso), PESO LÍQUIDO e ANOTAÇÃO (NF, lotes).
  Ticket de granel (CERAL/EMBRAMACO/INTERCEMENT) vem sem itens.
- Extensão v1.2: depois do Salescode, `coletor.js` manda `salescode_fim` → `fundo.js` abre a consulta com `#erp` → `balanca.js`
  (só roda com `#erp`) busca 7 dias, pergunta `balanca_novos(p_token, ids)` e só abre a impressão dos novos (portal é lento,
  ~1 s por ticket), manda `sync_balanca(p_token, p_tickets)` em lotes de 30.
- 122: `prog_balanca_tickets` (ticket pk, pesagem_final, liquido_kg, anotacao, pedidos jsonb) + `programacao_cargas.balanca` jsonb.
  Ticket sem pesagem final ou CANCELADO não grava (volta na próxima). Pedido do ticket: não carregado → carregado com
  `carregado_em` = pesagem final, origem `balanca`, por "Balança · ticket N"; carregado automático (salescode/planilha) → data
  corrigida para a pesagem; mexido na mão (`carregado_manual`) → só guarda o ticket. Pedido que não existe no ERP é ignorado.
- Tela: modal do pedido mostra "⚖️ Ticket da balança" (nº, hora da pesagem, placa, líquido, anotação); 📦 Carregadas: "⚖️ Balança (pesou)".
- **🔎 Busca de pedido** (topo da Programação, `buscar`/`situacaoPedido`/`irParaPedido`): pedido ou cliente → situação de cada um
  (✅ Carregado + ticket · 📅 Programado com data da fábrica e linha · ⚠️ Atrasado · Sem data · 💜 Financeiro). Procura também no
  banco (carregados há mais de 45 dias, fora da tela) e em `prog_balanca_tickets` (pedido só pesado, fora da Programação = "⚖️ Só na
  balança"). Clicar vai para a semana do pedido e abre o pedido; Enter abre o 1º; Esc limpa.

### Programação de Cargas — colunas do Salescode, prioridade, desfazer (migração 123, extensão v1.3)
- Quadro do Salescode (`.kanban-column[data-stp]`): programados=Programados · financeiro=Financeiro · 10=A contratar ·
  12=Ordem de Carga · 13=Ordem Cancelada. Um pedido aparece em mais de uma coluna (ex.: Programados + Financeiro).
  Extensão v1.3 manda `coluna` por cartão (uma linha por coluna) e **não envia nada se houver coluna escondida** (senão os
  pedidos dela "sairiam" = carregados). 123: `programacao_cargas.colunas_salescode text[]` (extensão antiga não apaga).
  Conferido em 12/11: 261 linhas · 163 pedidos, todos no ERP (backfill das colunas feito na mão nesse dia).
- `ProgMotor.coluna(c)` = a mais adiantada (Ordem de Carga > A contratar > Ordem Cancelada > Programados > Financeiro; sem colunas
  usa `status_salescode`), `prioridade(c)` = índice. Cartão e lateral mostram a etiqueta (🚚 📋 ✖ 🗓); Atrasados e Sem data
  ordenados por prioridade; dentro do dia `ordem_dia` → prioridade; filtro "Todas as colunas do Salescode".
- **Financeiro programado conta capacidade** (14/11: agora TODO financeiro com data conta — `contaCapacidade = !a_definir`): `contaCapacidade(c)` = não financeiro OU tem `data_manual` (o Heliton pôs o dia).
  Antes o pedido "Em Aberto" arrastado para um dia não ocupava hora ("cabem mais 89" com 90 programados). `prog_publico` manda
  `man`/`col` na carga para o link do representante fazer a mesma conta.
- **↶ Desfazer** (botão no topo + Ctrl+Z, fora de campos de texto): pilha da sessão (60) com o estado anterior de data_manual,
  ordem_dia, linha_manual e carregado_*; grava só o que mudou. Vale para mover, trocar linha, carregado e desfazer carregado.
- 12/11 09:26–09:38: o Heliton pediu para voltar 16 pedidos arrastados — data_manual zerada (A01M8H voltou a 11/11), registrado em auditoria.
- **🔗 Links dos representantes** separado em 2 grupos: "Caulim — Big Bag e ensacado 25 kg" (rep com pedido aberto de família
  Bag/Linha 25kg; mostra "N de Big Bag / 25 kg · M de outros") e "Demais representantes" (recolhido em `<details>`).
- **🆕 Pedidos novos (124)**: `visto_em` vazio = entrou no Salescode depois (todos os existentes em 12/11 marcados vistos).
  Cartão cinza-escuro "🆕 NOVO no Salescode" + "✓ Visto"; botão "🆕 N novos" no topo abre a lista (marcar todos / mostrar só os
  novos; filtro "🆕 Só os novos"). Arrastar marca visto. **Na conta de capacidade os novos ficam por último no dia** (`ordenar`
  começa por `_novo`): o que o Heliton já programou continua cabendo. O sync nunca mexe em `data_manual`.
- Filtro de representante virou campo de digitar (`#sel-rep` + `datalist`): acha por parte do nome ou pelo nº, sem acento
  (`doRep` com `M.norm`); a lista mostra quantos pedidos em aberto cada um tem.
- **Link do representante v2 (`programacao-rep.html`)**: cabeçalho com logo (`branding_publico().logo`, senão o símbolo SVG da
  Silicate), nome = 1ª palavra da razão social (o nome fantasia cadastrado é "FÁBRICA") + resto da razão social + cidade/UF;
  "Olá, <nome> 👋"; 4 números (em aberto, carregam esta semana, data mudada, atrasados ou financeiro); aviso amarelo de data
  mudada (data antiga riscada). Computador (> 900 px): tabela de pedidos agrupada por dia com filtros (Todos/Mudou/Atrasados/
  Financeiro/Sem data) + calendário de dias livres (seg–sáb, 4 semanas, botões por família, contorno = já tem pedido). Celular:
  abas "Meus pedidos | Dias livres" e cartões. Representante vê só os itens de Big Bag e Caulim 25 kg (pedido sem esses some).

### Programação de Cargas v4 (tela nova)
- Topo: busca, sync (Salescode + última leitura da balança), ↶, 🆕 novos, 📦 Carregadas, ＋ Carga manual, ⋯ Mais (links / PDF), 🔄 Atualizar. KPIs em 6 blocos, abas de linha com horas da semana, filtros (representante em lista própria agrupada CAULIM/DEMAIS, coluna, 💜 financeiro, 🆕).
- Card do quadro: pedido + qtd · cliente/cidade · produto curto · 👤 nº — nome do representante · chips (✓ cabe / ½ / ✗, coluna do Salescode, 💜 status, linha manual, atrasado) · faixa azul "Salescode dd/mm → Fábrica dd/mm" quando a data foi mudada. Dia passado sem pedido fica estreito.
- Modais com classe `.pcm`: Pedido (passos Financeiro→…→Carregado, data/linha/carregado no topo, cards Carga/Transporte/Comercial/Balança), Dia (abas por linha, "o que produzir", linhas arrastáveis para ordem), listas (Atrasados/Sem data/Financeiro/Novos) e Carregadas (período, busca, origem, KPIs com líquido 1× por ticket, imprimir, Excel CSV; período > 45 dias busca do banco).
- `<header class="topbar" id="topbar">`: o id é obrigatório para o » (toggleSidebar) funcionar.
- Quadro da semana: card só para pedidos com Big Bag ou 25 kg (`ehCard`); os outros produtos aparecem somados por produto no dia (`outrosHtml`), e o clique abre os pedidos (`abrirOutros`). A navegação de semana fica grande, logo acima do quadro.
- Modais abrem com `abrirM(id)`: o último aberto fica sempre por cima (z-index crescente).
- Bloco principal dos KPIs: só Linha 2, com bags e sacos de 25 kg um embaixo do outro. "Outros produtos" (`verOutros`) junta tudo o que não é Big Bag nem 25 kg: total em aberto por produto, e o clique no produto abre os pedidos (`abrirOutrosProd`). Esses pedidos não aparecem no quadro, em Atrasados nem em Sem data.
- Linhas da tela: só `LINHAS=['Linha 2','Linha 3']` (abas, "O que produzir", janela do dia, escolha de linha no pedido). A Linha 3 fica disponível para mandar 25 kg para lá.

### Representante com login (migração 125, função `prog-rep`, página `representante.html`) — 12/11/2026
- O representante **não é usuário do ERP** (não recebe JWT do Supabase Auth): nenhuma tabela ou módulo abre para ele (anon não lê nada).
  Conta própria em `prog_rep_contas` (senha bcrypt; 5 erradas = bloqueio de 15 min) → `rep_entrar` devolve um token (só o hash fica em
  `prog_rep_sessoes`, vale 7 dias e renova com o uso). Sair, trocar senha, desativar ou redefinir a senha expiram as sessões.
- Dados pela Edge Function **`prog-rep`** (verify_jwt=false, auth = token): `rep_sessao` (só service_role) → filtra **no servidor** por
  `representante = conta.representante` (igualdade exata + trava que recusa a resposta se vier pedido de outro). Os **dias livres são calculados
  no servidor** com o MESMO `js/programacao-motor.js`, lido do site (cache de 10 min); só o "cabem X" de cada dia vai para o celular (o link antigo
  mandava a carga anônima de todos). "Cabem" arredondado para baixo, no ERP e no representante.
- `representante.html`: login, pedidos (só Big Bag/25 kg), dias livres (4 semanas), carregados (30 dias, ticket/placa da balança), aviso de atraso,
  📣 "Lancei pedido novo" (`rep_avisar`: 1 por minuto → `prog_rep_avisos` + `notificacoes` + WhatsApp), 🔑 trocar senha, Sair. Sem sidebar, noindex.
- WhatsApp grátis via **CallMeBot** (`prog_whats_enviar` com pg_net; só service_role). Números em `prog_aviso_destinos` (só ADM/SADM).
- ERP (`programacao-cargas.html` → ⋯ Mais): **👤 Acessos dos representantes** (`rep_contas_listar/rep_conta_salvar/rep_conta_desconectar`, só ADM/SADM;
  criar acesso desativa o link sem senha), **📲 WhatsApp dos avisos** (número + apikey, teste com `prog_whats_testar`/`prog_whats_resposta`),
  **🔔 Avisos** (botão no topo pisca com aviso não lido; confere a cada 60 s), **⚠️ Informar atraso** (`prog_aplicar_atraso`: pedidos da linha a partir
  do dia andam N dias úteis do planejamento; `prog_desfazer_atraso` só volta quem continua na data que o atraso colocou). O representante vê o motivo.
- Testado contra o banco real (12/11): login anon, senha errada, bloqueio na 5ª, token falso 401, conta desativada 401, aviso + limite 1/min,
  anon sem acesso a tabelas/RPCs internas; A (308) recebeu 25 pedidos e B (275) 11, **0 de outro representante**; dias livres conferidos com a
  soma dos pedidos (17/11 39 → cabem 50; 18/11 14 → 75; 19/11 72 → 17; 28/11 80 → 9). Contas de teste `teste.claude.a/.b` ficaram desativadas.
- **Telegram (migração 126)**: o robô do CallMeBot lotou em 12/11. `prog_whats_enviar` agora manda por canal (`prog_aviso_destinos.canal`
  'whatsapp' | 'telegram' + `chat_id`). Token do robô (criado pelo Heliton no @BotFather) em `prog_aviso_config` (sem policy, nunca volta para a tela):
  `prog_tg_salvar_token` / `prog_tg_status` / `prog_tg_chamar('getMe'|'getUpdates')` / `prog_http_resposta` (só ADM/SADM). Tela ⋯ Mais →
  📲 Avisos no celular: salvar token → cada pessoa toca INICIAR no robô → "Procurar quem mandou /start" → "＋ Receber avisos" → "Enviar teste".

- **Celular (≤ 760 px)**: só CSS + `movel()`; computador não muda. Barra fixa embaixo (`.pc4-nav`: Resumo/Semana/Produzir/Pendentes/Buscar,
  `contMovel()` conta pendentes e filtros ativos), mês atrás de "📅 Calendário do mês" (`body.pc-vermes`), filtros atrás de "⚙️ Filtros"
  (`body.pc-verflt`), KPIs 3 colunas, "O que produzir" rola de lado, quadro mostra UM dia (`_diaMov`) com seletor de dias grudado no topo
  (`.pc4-dsel`, top 58 px = barra do ERP), botões ✓ Carregado/📄 Abrir sempre visíveis, modal em tela cheia. No celular não arrasta.

- **Capacidade travada no carregamento (13/11)**: `paraConta` inclui pedido JÁ CARREGADO no dia programado (`_data`) — carregar não devolve espaço ("cabem 9" continua 9); só arrastar/mudar a programação muda. Mesma regra na função `prog-rep` (carga = não carregados + carregados dos últimos 30 dias). Planejamento lido pela RPC `prog_planos()` (127; recorte sem custo).

### Custo & Precificação — dias parados (13/11/2026)
- `aplicarSimulacaoSecao` agora TIRA o dia parado do mês da seção ("Parado N dias" + período): Dias, Brutas, Perda, Líquidas e Disponíveis caem na proporção (antes só descontava de Disponíveis e o cartão do turno mostrava tudo cheio). `renderSecao` aplica a simulação no cartão. Lenha = m³/turno × `diasRodandoSecao` (dias − parados; desligado = 0).
- Planos CP-0016 (jan/27: Linha 3 parada 21 d, Emitec 4 d + 3º turno) e CP-0017 (fev/27: Emitec parada 17 d, Linha 3 com 3º turno 17 d). `paradaProgInicio/Fim` nas seções = datas da parada só para a Programação de Cargas (motor).

- **Pessoas do plano (aba Capacidade, 13/11)**: `renderPessoasPlano` substitui o cartão "Mão de obra". `state.grupos` [{id,nome,cor,regra:'tonelagem'|'fora'}] + `pessoaGrupo` {fid:gid} + `foraMotivo` (salvos no estado). Grupo "tonelagem" = antigo Administrativo (`equipeAdmin` continua sendo a lista do rateio — custo idêntico, testado antes/depois); "fora" não entra e sai de `naoAlocados`. `_pessoasNorm` sugere grupo pela função (operador/encarregado → Liderança; gerente/Felisbina → Estrutura; resto → Apoio). Turno ganhou `necessarias`/`necMin` (cobertura x/y). Férias de `rh_ferias` (`_feriasRH`, badge 🏖). `renderTotaisLinhas`: programado por linha (de `r.producao.detalhes`) + "e se parar X h" (só consulta, `_simParaH`).

- **📌 A Definir (migração 128, 14/11)**: `programacao_cargas.a_definir/a_definir_em`. Caixa na lateral abaixo de Produtos sem vínculo (`data-dia="__def"`): arrastar para lá ou botão no pedido (`marcarADefinir`). Sai de `abertos()` (quadro, Atrasados, Sem data, KPIs) e `ProgMotor.contaCapacidade` = false (ERP e `prog-rep`). Arrastar para um dia/Sem data tira de A Definir. Entra no ↶ Desfazer.

### Compras — 13/11/2026
- Perfil **SGR (Supervisor Geral — João Paulo)**: ganhou as abas novas do compras (fila, aprovacao com `aprovar`, pedidos, gastos,
  fornecedores, precos, regras). As permissões antigas tinham só ids velhos (nc, kanban, cotacoes…) → `podeAprovar()` dava falso.
- Mapa da cotação para o gerente: depois de "Assinar e enviar ao gerente" (e na compra direta) a tela pergunta se quer imprimir
  (`imprimirMapa` aceita o objeto da cotação); na Fila, linha "com o gerente" tem 🖨️.
- **Total do dia em "O que produzir" (14/11)**: linha `tr.tt` abaixo dos produtos de cada linha — soma por tipo (bag, 25kg, 20kg, conc. 10kg…; famílias diferentes não se somam), por dia e na coluna Semana.

### Carregamento — 🏷️ Rótulo antigo (sem QR) (migração 129, 14/11/2026)
- Até acabarem os rótulos sem QR: item avulso `motivo_avulso='rotulo_antigo'` com `pallets_sem_qr`, `soltos_sem_qr`, `lote` (opcional); `sacos` = pallets × tamanho do pallet do produto (`palPedido`/`palletPadraoDoProduto`; bag = 1) + soltos.
- Computador: botão "🏷️ Sem QR (rótulo antigo)" ao lado de "➕ Quantidade sem pallet" (`abrirSemQr/salvarSemQr`). Pátio: botão grande acima da câmera (`patioSemQr`, − / + pallets, sacos soltos, lote) e lista com ✕.
- NÃO mexe nos pallets com QR (não tem teto de estoque; `avulsosNaCarga` ignora sem QR). Aviso amarelo se o produto tem pallet com QR no estoque ("prefira bipar"). Conta na carga, pátio (pallets), `total_pallets` (RPC soma `pallets_sem_qr`), portaria (nº de pallets para desconto, peso esperado, romaneio "+ N sem QR") e certificado (lote digitado → laudo do lote; sem laudo/sem lote → último laudo finalizado do produto, `sugerido`).
- Chave `empresa_config.carga_sem_qr` (padrão true): aba Carregados → quadro "🏷️ Rótulo antigo (sem QR)" (últimos 10 dias: sem QR × com QR) + checkbox só ADM/SADM (`setSemQr`). Desligada: botões somem e o RPC recusa o item.

### Estoque acabado igual à planilha (migração 130, 14/11/2026)
- Estoque do produto = pallets com QR em estoque + **estoque sem QR** (view `estoque_sem_qr_saldo` = Σ `estoque_sem_qr.sacos` − Σ itens `rotulo_antigo` das cargas − Σ pallets "fora da contagem" carregados/abertos). Entra no "Disponível p/ carregar", total, tabela por produto ("+N sem QR", só em "Todas as unidades") e Movimento do dia. Granel: saldo em kg vira "acerto" no saldo de granel.
- Implantação 14/11: 8.289 pallets anteriores a 03/11 → `expedido` (ordem `IMPLANTACAO-20261114`, reversível pelo `fora_estoque_motivo`); cargas `PLANILHA-AAAAMMDD` de 03 a 13/11; saldo inicial por produto = planilha (EM ESTOQUE 14/11 + em análise) − QR. A partir daí: QR bipado baixa o pallet; 🏷️ sem QR baixa o saldo sem QR.
- **Granel = Portaria DSM**: view `granel_saidas_dsm` (status saiu, líquido = saída − entrada, dia = início/recepção) entra no carregado do saldo de granel (`granelDsmTon`) — baixa automática. Cargas PLANILHA-* sem itens de granel (a DSM bate dia a dia com a planilha).
- **Fora da contagem** (`producao_pallets.fora_estoque_em`): pallet não entra no estoque (`fisicos()` e dashboard filtram), mas o QR vale — bipado, carrega normal e baixa do saldo sem QR (toda carga baixa o estoque). Usado na implantação: 8.289 pallets antes de 03/11 + baixa do mais antigo nos produtos com saldo sem QR negativo (Liga 531, Sikal 100, bags…). `pallet_guarda_estado` tem escape só por SQL (`set local app.pallet_guarda_off='on'`).
- `capDoPallet`: pallet do totem com o produto em mais de um tamanho na OP → tamanho mais comum (antes dava 0 = "sem capacidade"; 238 pallets de Liga).
- **fechamento.html (15/11)**: CARREGADO agora é automático — `carregamentos.itens` (QR, sem QR, avulsos; granel em t → kg) + view `granel_saidas_dsm` (kg), por `data` da carga / dia de entrada do caminhão. O botão 🚚 só grava a **diferença** (carregado aparece só para leitura). Os 35 lançamentos manuais antigos viraram `motivo='carregamento_manual_antigo'` (não contam). Estoque inicial 13/11 (fim do dia) → do dia 14 em diante roda sozinho; diferenças de 10–13/11 da planilha lançadas. Dias antes de 14/11 seguem o estoque inicial de 31/10 (histórico, não bate 100% por causa da análise/produção da época).

### Carregamento — estoque simples e uma conta no banco (migração 131, 15/11/2026)
- **`producao_pallets.sacos_pallet`** = sacos do pallet calculado no banco (`pallet_sacos_calc`: cap da OP pelo nº → cap única do produto na OP →
  cap do nº → cap única do cadastro → cap mais comum na OP). Gatilho no pallet (insert / troca de produto, nº, OP) e na OP (`produtos_op` mudou).
  Backfill feito: 10.112/10.112 preenchidos. `capDoPallet` usa `sacos_pallet` primeiro; a conta local fica só para pallet recém-criado.
  "Informar sacos/pallet" grava `sacos_pallet` nos pallets do produto que estão sem quantidade (antes só no navegador).
- View **`estoque_atual_produto`** (liberado/análise/bloqueado em sc e pallets + sem QR + físico) para outros módulos. `norm_nome(text)` já existia.
- **Aba Estoque**: uma linha por produto — Estoque físico (pallets QR + sem QR) · Liberado · Em análise · Bloqueado · Carregado hoje · Carregado no mês
  (`carregadoPorProduto`), linha TOTAL; clique abre a lista de pallets. Saíram: chips de barracão, coluna "mais antigo", **layout do piso/FIFO**
  (`acc-piso`; 0 pallets tinham posição) e o "mover para barracão". A aba ⚙️ Barracões continua (nomes usados pela Portaria).
- **Carga do estoque**: só pallets em estoque (fora da contagem não) + produzidos nos últimos `JANELA_DIAS`=40 dias + granel (~1 mil em vez de 10 mil).
  Rótulo de dia fora da janela: `acharPallet` não chuta outro dia (`diaCarregado`) → `buscarPalletNovo` busca o código exato e o dia do rótulo
  (`_diasExtra`). Carga antiga reaberta/continuada: `garantirPalletsDaCarga` traz os pallets pelo id; ao abrir a tela, os pallets dos rascunhos do celular (`erp_carr_rascunhos`) também (`garantirPalletsIds`), senão o pallet antigo bipado sumia do apontamento. Movimento do dia limitado à janela.
- (16/11, migração 133) `pallet_sacos_calc_v2`: nº do pallet contado DENTRO do produto na OP (OP com 2 produtos dava o tamanho do 1º ao P001 do 2º). Gatilhos chamam a v2; 474 pallets recalculados (granel fora).
- (16/11) Planilha nova: carga `DIA-20261114` (rótulo antigo, 19.870 sc); cargas antigas `PLANILHA-*` renomeadas `DIA-*` e textos "planilha" tirados
  (cargas, `estoque_sem_qr.obs`, `pa_ajustes.responsavel`, motivo dos pallets fora). fechamento.html: estoque inicial passou para **13/11** (fim do dia 13) —
  assim produção/carga/diferença de 14/11 entram pela conta. Acertos em `estoque_sem_qr` com o motivo de cada um (Liga 14/11: 1.260 sc produzidos sem rótulo QR).
- **Contagem física** do Movimento do dia em `estoque_conferencia` (dia+produto, quem/quando); a contagem antiga do navegador sobe sozinha 1×.

### Perfil CAR — Encarregado de Carregamento (só pátio, 15/11/2026)
- `perfis` CAR = só `carregamento` (mesmas abas do ENC). Usuários: Luciano de Brito (era ENC — perdeu BPF/Qualidade), Narcizo, Henrique, Lucas Henrique
  (logins narcizo/henrique/lucas, e-mail login@silicate.com.br; **sem senha** — o Heliton cria pelo 🔑 em Usuários).
- carregamento.html `PERFIS_SO_PATIO=['CAR']` / `soPatio()`: abre sempre no pátio (ignora a preferência salva e o tamanho da tela); "✕ SAIR" vira ☰ (`patioMenu`):
  🟢 COMO ESTÃO AS LINHAS (`patioLinhas`: `linhas_status_atual`, cor por status, atualiza a cada 60 s) · 🚚 CARREGAR CAMINHÃO · 🔒 Sair do sistema (logout; rascunho fica).
  Tocar na linha (`patioLinhaDet`) mostra a última análise (`laboratorio`): umidade, granulometria (soma das peneiras) com BOM/RUIM pelas faixas do
  `Regras.labIndicadoresCard` (as mesmas do Laboratório: umidade ≤ 0,60 %, granulometria 20–25 %, Longa Vida ≥ 30 %), peneiras, separador, massa, recado.
- Entrada: com só `carregamento` nas permissões, o login já cai no carregamento.html; outras páginas devolvem para ele (requireAuth → 1º módulo permitido).
- (15/11) Linha sem teste HOJE fica cinza "⏳ SEM TESTE HOJE · esperando o laboratório" e o detalhe NÃO mostra números (pedido do Heliton); separador 0 não aparece.
  Som: carregamento.html carrega `js/alerta-linhas.js` e, só no perfil CAR, `AlertaLinhas.iniciar` (som por status + aviso grande; Parada repete até "OK, VI";
  o 1º toque na tela libera o som). 🔔 sobe para 96 px do rodapé no pátio (não cobre o TERMINEI).
- (15/11) ⌨️ DIGITAR no pátio: as OPs com pallet do produto da linha no estoque viram botões (`digOpsDoProduto`, até 8; a última usada `_digUltOp`
  vem marcada) → só digita o nº do pallet. "OUTRA" abre o campo da OP. Não achou na tela: procura no banco (`producao!inner`, op_numero termina com a OP).
- (15/11) DIGITAR também para rótulo do totem (LIN-AAAAMMDD-XXX-P000, sem OP no papel): botão = código amarelo XXX (`digGrupoDe`/`RE_CENTRAL`),
  vindo dos pallets em estoque + `rotulos_impressos` dos últimos 5 dias do produto; monta o código inteiro e segue igual ao bipar (`patioLeitura`).
- (15/11) 🏷️ Sem QR: **LOTE OBRIGATÓRIO só nos produtos com certificado** (caulim: Big Bag, 25 kg, 20 kg, granel — `exigeLote` = `certEhProduto`); concentrados (Liga, Sikal…) lote opcional. `lotesDoProduto` = lotes das OPs dos últimos 150 dias (`produtos_op[].lote`)
  + `lab_laudos` do produto → botões; `loteValido` recusa lote que não é do produto (sem internet aceita o digitado). certificados.js: rótulo antigo
  NÃO cai mais no último laudo do produto — lote sem laudo = "avise o Laboratório" (só granel sem lote usa o último laudo).
  🔔 some enquanto há janela aberta no pátio (`:has(#patio-flash:not(.hidden))`), para não cobrir botões.
- (16/11) **Pallet sem produção lançada** (sem OP → em análise): no pátio, só **Big Bag e Caulim 25 kg** (`podeLiberarEnc`), aparece
  "PRODUÇÃO AINDA NÃO LANÇADA" com **ENCARREGADO LIBERA** → motivo (botões ou escrito) → entra na carga. Gravado no item `liberado_encarregado`
  {motivo,por,em}; o Laboratório é avisado (`avisarLabPallet`); a trava BPF `unidade_nao_liberada` ignora esses pallets. Outros produtos continuam travados.
  Guardado no rascunho (`libEnc`) e volta ao reabrir a carga.
- (16/11) **Saiu menos que a ordem** (50 → 40 bags): não trava; pede o MOTIVO (Motorista quis levar menos / Faltou produto / Caminhão não comporta /
  outro) no pátio (`patioSalvar`) e no computador (select no "Carga incompleta"). Itens da linha gravam `pedido_qtd`, `carregado_qtd`, `motivo_menos`.
  O estoque baixa só o que foi carregado (pallets bipados / sem QR lançados). Granel fora (balança nunca fecha).
- (16/11) **Pátio: BIPAR TUDO JUNTO (ensacado igual ao bag)**: a carga abre numa tela só (`renderPatio`) com todos os produtos com QR
  (`patioQrLinhas`) e a câmera; não escolhe produto — `patioLeitura` põe o pallet no item da ordem com o mesmo produto (o que falta primeiro).
  Felisbina não aparece na bipagem: no TERMINEI pergunta "foi carregado?" com a qtd da ordem (`patioFelisResp`/`patioFelisTodos`, `l.felisNao`);
  SALVAR exige resposta. Granel tem botão próprio (`patioGranel`/`_ptGranel`). Pallet do caminhão = qtd ÷ "N plt" da ordem (`palOrdem`, só no pátio).
  Pallet do estoque menor que o do caminhão: os sacos a mais entram sozinhos (`_extra`, sem pergunta); no TERMINEI `doacaoAutomatica` escolhe de onde
  saíram (pallet já aberto → mais antigo), marcado em `_doaAuto` e desfeito ao voltar a bipar. "Pallet de quantos?" no pátio só se o sistema não
  souber a qtd (`sacosDoPallet`=0). Computador não mudou.
- (16/11) **🔄 Mudar a carga (portaria.html)**: botão 🔄 no caminhão carregando e "Mudar a carga" no detalhe da ordem (`mudarCarga` → `_troca`).
  A ordem nova (PDF) entra NO LUGAR da antiga (`salvarTroca`: update na MESMA linha de `romaneios`, troca os itens; ordem "carregado" volta a
  `em_carregamento` com `devolvido_em`; número novo → atualiza `portaria.numero_ordem` e `ordem_numero` em carregamentos/producao_pallets/
  carregamento_ao_vivo/lab_laudo_carregamentos; ordem nova já importada sozinha é apagada). carregamento.html: `vigiarOrdemAberta` (carga aberta)
  e `vigiarOrdensPortaria` (lista) percebem pelo `atualizado_em` + assinatura dos itens (`sigLinhas`) → `aplicarOrdemNova` refaz as linhas,
  mantém o bipado do mesmo produto e avisa o que saiu ("tire do caminhão"). Rascunho com número antigo é achado pelo `romId`.
- (16/11) **Conferência do produto ao subir ordem** (portaria.html): `salvarOrdem` sempre abre `#m-confprod` (PDF × ERP) antes de gravar
  (`gravarOrdem` / `salvarTroca`). Vermelho: número diferente no nome (`numerosDoNome`, ex. Branco 02 × 01) ou troca manual contra a ligação
  automática segura; amarelo: sem cadastro no ERP.
- (16/11) **Fechamento da portaria assinado** (portaria.html): "Fechar o dia" abre `#m-fe-ass` — o usuário logado assina (desenho) ou usa a
  última assinatura dele num fechamento; grava `portaria_fechamentos.assinatura_img/assinatura_nome` (migration 134). PDF só com a linha
  **Portaria — nome** (assinatura em cima); saíram Expedição e Gerência. Histórico: entra quem chegou OU saiu no período.
- (16/11) **Fechamento mostra tudo que saiu**: produtos da Felisbina reconhecidos (`ehFelisNome`/`felNome`, grupo "🏪 Felisbina", unidade
  `FL`, KPI próprio — nunca "sem cadastro") e caminhões da DSM (`dsm_caminhoes` com `saida_em` no dia) como linhas `dsm` com granel em t
  (`nf_peso_liquido` ou saída−entrada; produto da NF → ERP por `produtoDsm`). A aba DSM continua com o controle detalhado.
- (16/11) **Romaneio de saída** (`imprimirSaida`): entregas com **Pedido × Carregado** (soma dos itens da carga por pedido/cliente/produto,
  `carregadoDe`) e linha vermelha "saiu N a menos — motivo" (`motivo_menos` da carga); horários com rótulo claro (chegada / início do
  carregamento + espera / saída = pesagem final + tempo carregando e total); assinaturas: Portaria (quem pesou a saída, `finalizado_por`, com a
  última assinatura dele no ERP — fechamento ou ticket do minério), Carregamento e Motorista (saiu Expedição).
- (16/11) **📸 FOTO DO RÓTULO no pátio** (carregamento.html): botão grande abaixo da câmera e no topo do DIGITAR (`patioFoto` → `patioLerFoto`).
  Tesseract (eng, só A–Z/0–9/-, psm 11; 0°/90°/270°) lê o código impresso; `casarOcr` compara com pallets não carregados + `rotulos_impressos`
  (10 dias, produtos da carga) tolerando O×0, I×1, S×5… (`OCR_TROCA`, `distDentro`). Um só → `patioLeitura` como bipado; empate → botões.
- (16/11) **📣 Chamar caminhão** (migration 135, `portaria_chamados`): na FILA do pátio, cada caminhão esperando tem "CHAMAR ESTE CAMINHÃO"
  (`chamarCaminhao`/`chamadoHtml`, leitura a cada 5 s `lerChamados`) — só caminhão COM ordem. A portaria (`vigiarChamados` a cada 5 s) mostra aviso em tela cheia com
  som repetido até "VI — VOU CHAMAR" (`vouChamar` grava `visto_por/visto_em`); o pátio mostra "Portaria viu: nome às hh:mm" e quem chamou
  recebe aviso verde com som.
- (16/11) **Lote de pallet sem OP**: bag/pallet do totem ainda sem produção lançada não tinha lote na carga ("—"). `loteDe` agora cai no lote do
  rótulo (`rotulos_impressos.lote` via `rotulo_id`, cache `_rotLote`, buscado em `garantirLotesRotulo` no início de `gravarCarregamento`).
  Cargas de 10–16/11 corrigidas no banco.
- (16/11) **A carga fecha com a ORDEM** (pátio): pallet do caminhão MENOR que o do estoque (ordem 140, estoque 180) → item sai com 140
  (`sacos_extra` negativo) e, ao salvar, a sobra volta ao estoque em `estoque_sem_qr` (acerto). No SALVAR com menos que a ordem, a 1ª pergunta
  é "FALTOU BIPAR? O caminhão levou a ordem inteira?" → SIM completa com itens sem QR (`patioCompletarSemRotulo`: pallets do tamanho do caminhão
  + soltos); NÃO cai no motivo de "saiu menos". Caso real: 028515 (corrigida no banco).
- (16/11) **Ordem em tonelada × saco** (portaria.html): a quantidade vem só da coluna QTD (o "25 Kg" do nome virava quantidade — 028517/028519);
  `numOrdem` separa milhar (1.260) de decimal (20.1 / 20,1); `converterToneladaParaSacos`: produto em saco com peso e quantidade quebrada →
  sacos = t × 1000 ÷ kg, com aviso na conferência.
- (16/11) **Laboratório julga pallet já carregado** (laboratorio.html): a seleção em lote não barra mais carregado/expedido — só avisa (aprovar =
  info; reprovar = avise a Expedição), igual ao ensaio de um pallet. O laudo do lote que saiu depende disso.
- (16/11) **Troca de número na 🔄 Mudar a carga** usa `rpc trocar_numero_ordem` (migration 136, security definer, desliga `pallet_guarda_estado`
  só na transação) — o update direto em `producao_pallets.ordem_numero` era barrado pelo gatilho.
- (17/11) **Minério: vários motoristas na mesma placa** (portaria.html): `_miUlt.mp[placa]` junta os motoristas do histórico (+ o do cadastro
  interno). Com mais de um, não preenche sozinho: aparecem botões 👤 (`miMotChips`) — ex.: BWI3A29 = PABLO e WILLIAN.
- (17/11) **Filito Intercement — motorista com nome repetido** (portaria-filito.html): `salvarMotorista` não trava mais com "já existe" (o
  porteiro achava que não salvou); pergunta se atualiza placa/transportadora/celular do cadastro existente e usa ele.
- (17/11) **Data da carga = dia LOCAL** (carregamento.html): `p_carga.data` era `agora.slice(0,10)` (UTC) — carga salva depois das 21h caía
  no dia seguinte (028517/18/19 corrigidas para 16/11). Agora `hojeISO()`.

### Granel no Estoque do carregamento (16/11/2026)
- `renderSaldoGranel` novo: por produto, "FICOU NO ESTOQUE" em destaque, produzido/carregado hoje e no mês, e tabela dia a dia do mês
  (produzido · carregado · acerto · estoque no fim do dia). Produto sem movimento e sem estoque vira uma linha cinza.
- Conta (`carregarGranel` / `granelSaldoTon`): ponto de partida = `estoque_sem_qr` tipo 'inicial' mais novo do produto (kg, fim do dia; hoje 13/11 = 28.200 kg Cinza,
  0 Branco 02) + acertos depois dele + produção das **OPs** (`produtos_op[].total_sacos` kg) − Portaria DSM − cargas com tonelada. Os registros
  LON-…-GRANEL (14 t fixas cada) **não** contam mais. Dias antes do ponto de partida são calculados para trás. Conferido: 01–16/11 igual à planilha dia a dia.

### Leitura de QR mais forte (16/11/2026)
- carregamento.html `LeitorQR._quadroZx`: o ZXing alterna quadro inteiro e centro (60%×80%) com filtro de mínimo 1/2 px (`qrEngrossarPretos`,
  tampa falha de toner). Nativo (BarcodeDetector) continua nos quadros ímpares. Teste com câmera falsa no Chromium: tinta falhada M 0/4 → 4/4.
- totem.html e aferidor.html: `qrResistente` = correção **H** na **versão 7** (6 marcas de alinhamento → aguenta papel ondulado: ondulação de ½
  quadradinho 0/8 → 6/8) se o quadradinho ficar ≥ 0,75 mm; senão H automático (≥ 0,6 mm); senão Q. Totem 60 mm → 1,10 mm; aferidor 44 mm → 0,81 mm;
  térmica 29 mm continua 0,63 mm. Rótulos já impressos (totem era M) seguem como estão.

### Programação de Cargas × saída da Portaria (migração 132, 16/11/2026)
- Gatilho `tg_prog_portaria_saida` em `portaria` (`prog_portaria_saida`, SECURITY DEFINER): quando o caminhão sai (`status='finalizado'` + `hora_saida`),
  cada `romaneio_itens.pedido` da ordem (normalizado `^[A-Za-z0-9]+`) vira carregado na Programação — não carregado ou carregado por salescode/planilha →
  `carregado_em` = saída, origem **`portaria`**, por "Portaria · ordem N · placa"; balança ou manual → só guarda a info.
  `programacao_cargas.portaria` jsonb {id, ordem, placa, saida, liquido_kg, carregado_qtd, motivo_menos}. ↩ Voltar para o carregamento (saída desfeita)
  devolve o que a portaria marcou. Testado no banco com transação desfeita (marcou e desfez).
- Tela: origem "🚪 Portaria" (filtro em 📦 Carregadas, etiqueta verde), quadro "Balança / Portaria" no pedido com a saída, busca mostra "🚪 portaria placa".

### Portaria DSM — Histórico com líquido (16/11/2026)
- portaria-dsm.html aba 📚 Histórico: coluna **Líquido (balança)** = `peso_saida − peso_entrada` (kg + t; cancelado não conta, `liqH`) e linha TOTAL
  do que está filtrado; PDF/impressão do histórico com a coluna e o KPI "Líquido total".

### Menos peso no banco (17/11/2026 — o banco Nano travou às 10:31, memória ~100% a semana toda)
- `estacao-impressao.html`: a fila AVISA pelo realtime (INSERT em `impressao_fila`, filtro do destino) → `ciclo()`; consulta de segurança 15 s
  (era 3 s) e o "estou ligada" (`impressao_estacoes`) só a cada 20 s. `_deNovo` refaz o ciclo se o aviso chegar no meio de outro.
- Chamados (📣): portaria e pátio recebem pelo realtime (`portaria_chamados`); consulta de segurança 30 s (era 5 s).
- totem.html lê as estações a cada 30 s (era 10 s) e só com a tela visível; aferidor 30 s, "ligada" = visto há < 60 s.
- Migration 137: `impressao_fila` e `portaria_chamados` na publicação `supabase_realtime`.
- (17/11) `js/alerta-linhas.js`: conferência de reserva 60 s (era 15 s) e só com a tela visível; ao voltar para a tela confere na hora (o aviso já
  chega pelo canal broadcast `linhas-status`).
- (17/11) laboratorio.html — Análise de Pallets abre com os **últimos 60 dias + tudo não aprovado** (`_carregarTodosPallets`, `PAL_JANELA_DIAS`),
  em vez dos ~10 mil pallets. Botão "📚 Histórico completo" (`carregarMaisPallets` → `_palTudo`) traz tudo como antes; busca que não acha e
  filtro de data mais antigo que a janela puxam o histórico sozinhos.
- (17/11) **Laboratório — regra completa × modo provisório** (migração 138, `empresa_config.lab_regra_completa`, padrão LIGADA = como sempre).
  DESLIGADA: gatilho `tg_lab_aprova_pelo_primeiro` — aprovou 1 pallet/bag de um produto no dia/linha → os pendentes vão junto, e os criados
  depois (bipados, rótulo, OP) já nascem aprovados; laudo sai finalizado na hora (`_lauDiaFechado`), mas ainda depende da OP lançada.
  Tela: faixa `#pal-modo` com o liga/desliga (ADM/SADM/ENG/DIR ou laboratorio:aprovar) e `#pal-rotulos` com os rótulos impressos sem pallet
  (últimos 3 dias) → "Analisar o nº 1" cria o pallet pela RPC `lab_rotulo_pallet` (não marca o rótulo como lido) e abre o ensaio.
- (17/11, migração 139) O modo provisório do laboratório vale **só para Big Bag, Caulim 25 kg e Caulim Granel** (`lab_produto_pelo_primeiro` no
  banco, `labProdPrimeiro` na tela — rótulos sem pallet e laudo na hora também só desses). Concentrados e o resto seguem a regra completa.
- (17/11) **📸 Foto do rótulo — embaçada** (carregamento.html `patioLerFoto`): 1º lê o **QR da própria foto** (`qrDaFoto`: BarcodeDetector/ZXing
  tryHarder em vários tamanhos + nitidez/limiar por região `fotoCanvas(modo 'nitido'|'adapt'|'pb')` e, se não achar, procura em **pedaços**
  da imagem ampliados). Só depois o OCR, em 6 versões da imagem, casando também por pedaços do código (`casarPorPartes`: data 2026MMDD +
  nº do pallet) e priorizando os rótulos dos produtos da carga. Teste: foto com desfoque médio lida em ~0,5 s no PC.
- (17/11, migração 140) Chamado 📣: a portaria responde **"✅ VI — VOU CHAMAR"** ou **"🚫 MOTORISTA NÃO ESTÁ NO PÁTIO"** (`vouChamar(id,'ausente')`,
  `portaria_chamados.resposta`); o pátio mostra a faixa vermelha e quem chamou recebe aviso vermelho.
- (17/11) **Rodotrem — pesagem em 2 partes** (portaria.html, `rodoMontar/rodoLigar/rodoSoma/rodoRefazer/rodoReset`): nos campos tara da chegada
  (`ch-tara`), tara do início (`in-tara`) e bruto da saída (`sa-bruto`) tem "🚛🚛 Rodotrem". Marcado: 1ª e 2ª parte, cada uma com o quadrinho da
  balança; a 1ª trava quando vem da balança e libera a 2ª; a soma vai para o campo (que fica travado). Zera ao abrir outro caminhão.
- (17/11) **"Sair" só deste aparelho**: `signOut()` do Supabase é GLOBAL por padrão — o "Sair" de um usuário em um PC derrubava a sessão do mesmo
  usuário em todos os outros (central de rótulos, estações de impressão, celular) → "Refresh Token Not Found" nos logs. Agora
  `signOut({scope:'local'})` em js/utils.js (`doLogout`) e index.html.
- (17/11) **custo-precificacao.html** (pedido do Heliton): saiu o "📊 Programado no mês — por linha" (`renderTotaisLinhas` não é mais chamado;
  junto saiu o "E se a linha parar"). **Pessoas do plano** no layout A: 1 linha por pessoa (`.cp-pes`), nome curto 1º+último em Title Case
  (completo no mouse), função em cinza, custo, ⇄ (select pequeno) e ✕; motivo do "fora" vira campo discreto "motivo ✎". Pessoa muda de grupo
  só pelo ⇄. **Arrastar os QUADROS** pela alça ⠿ do cabeçalho muda a ordem dos grupos (`cpArrasta/cpSobre/cpSolta` reordenam `state.grupos`). Grupos em `.cp-grupos` (grid dense): grupo com mais de
  6 pessoas ocupa 2–3 faixas (`grid-row:span`) e os outros se alinham ao lado.
- (17/11, migração 141) **Laudo liberado depois que o caminhão saiu**: gatilho `tg_lab_laudo_liga_cargas` em `lab_laudos` — finalizou, liga o laudo
  (`lab_laudo_carregamentos`) a toda carga que levou aquele lote+produto e ainda não tinha o vínculo (`lab_laudo_liga_cargas`). Casos de 16–17/11
  (028512, 028517, 028518, 028524) ligados na hora.
- (17/11) **Laudo: Bag e Ensacado 25 kg do mesmo lote e linha = laudos separados** (`_lauMontarGrupos`: chave lote+linha+embalagem). Antes o
  laudo do Bag (LAU-0212) "fechava" o lote e o do 25 kg (carga 028523) não saía.
- (17/11, migração 142) Análise feita no pallet do totem antes da OP ficava sem `lancamento_id` e o laudo (que busca por OP) dava "falta granulometria
  e umidade". Gatilho `tg_analise_segue_op`: pallet ganhou OP → a análise ganha a mesma OP.
- (17/11) OP PROVISÓRIA `OP-LIN-20261117-4127` (Linha 2, 17/11 manhã, Caulim 25 kg Branco 01, 720 sc) aberta só para liberar o laudo LAU-2026-0215 —
  atualizar com a planilha (não criar outra).
- (17/11, migração 143) **OP provisória automática**: no modo provisório, aprovou o 1º pallet/bag (Big Bag / Caulim 25 kg) de um dia+linha sem OP →
  `lab_op_provisoria` cria a OP (obs "PROVISÓRIA…", lote/validade do rótulo, pallets = rótulos impressos × cap) e o `totem_alocar` liga os pallets;
  `tg_analise_pega_op` + `tg_analise_segue_op` ligam a análise; laboratorio.html gera o laudo logo após aprovar (`_lauGerarMes`), e o laudo
  finalizado se liga às cargas (141). **producao.html**: ao lançar uma OP nova, se existe OP PROVISÓRIA do mesmo dia/linha/produto, grava
  EM CIMA dela (mantém nº e laudo, não duplica).
- (17/11, migração 144) **📝 Anotações na fila da portaria** (`portaria.anotacoes` jsonb [{txt,por,em}]): botão 📝 em cada caminhão (fila e
  carregando) → `anotar`; faixa amarela `.f-notas` embaixo do cartão com quem/hora e ✕ (`apagarNota`); a observação da chegada vira a 1ª linha.
- (17/11, migração 145) **Laudo do Caulim Granel Cinza para a DSM** (sem QR): laboratorio.html aba Laudo, quadro `#lau-granel`
  (`renderGranelPainel`): hoje e ontem (lote AAAAMMDD+C), análises OK da Longa Vida, **✅ Liberar laudo do granel deste dia** (RPC
  `lab_granel_liberar` → OP provisória se não houver + registro granel aprovado → `_lauGerarMes` → abre o laudo para revisar/finalizar),
  **● Usar este lote agora** (`empresa_config.granel_lote_atual`). portaria-dsm.html: cada caminhão tem `lote_granel` (vem do lote atual;
  o porteiro troca entre ontem/hoje) e **📜 Certificado** (`dsmCert` → `certImprimir` com o quadro da remessa: placa, NF, líquido) ou
  "aguardando laboratório"; laudo finalizado liga sozinho os caminhões do lote. Granel Branco 02 fica fora (não recebe lote).
- (17/11, migração 147 — substitui o "saindo agora" da 146) Quem escolhe o lote do granel é o **porteiro**, na **⬆️ Dar saída** da DSM:
  passo 2 "Qual lote foi carregado? (pergunte ao operador)" — Hoje/Ontem, obrigatório (grava `lote_granel`). O laboratório só libera o laudo
  de cada dia (o botão "Usar este lote agora" saiu). O caminhão nasce com o lote de hoje; o porteiro ainda pode trocar no cartão.
- (17/11) Granel: o silo pode ter material de **vários dias** (ex.: sábado, DSM não veio). DSM (`dsmCarregarLotes`): opções = hoje + dias com produção
  da Longa Vida nos últimos 15 dias (até 8), com dia da semana e ✅ quando o laudo já foi liberado. Laboratório (`_grDias`): hoje + os últimos
  3 dias com análise OK da Longa Vida.
- (17/11) certificados.js: o quadro "Fornecimento (esta remessa)" mostra também a **NF** quando a ligação tem `nota_fiscal` (DSM).
- (17/11) **dashboard.html**: Carregado = cargas salvas (`carregamentos.itens`, sem doador) + DSM (`granel_saidas_dsm`) — `_carrDia(dia)`:
  ensacado em **sacos**, bag em **bags**, granel em **t**, nº de caminhões; detalhe igual ao fechamento da portaria (por produto, Felisbina,
  por caminhão com "saiu menos", estoque completo de `estoque_atual_produto` com QR + sem QR). Pallets pelo **dia da produção** (`data`,
  não `created_at`). Alertas novos (`_confDados`/`detConf`): cargas sem certificado (7 dias, inclui DSM), granel sem laudo, OP provisória,
  cargas com menos que o pedido, pallets a conferir, pendentes do laboratório (30 dias), estação de impressão sem sinal (>2 min),
  chamados do pátio sem resposta, Felisbina do dia. Portaria agora: 4º quadro "📣 Chamados sem resposta".
- (17/11) **custo-precificacao.html** Planejado × Realizado: com o mês em aberto o padrão é o **plano até hoje** (plano × dias úteis com
  produção ÷ dias úteis do mês — `_realCobertura`), itens sem fonte na mesma proporção e o Alvo já comparável ("dentro/estourou (até
  hoje)"); link "Ver o mês cheio" (`toggleRealProRata`, `state._realProRata=false`).
- (17/11) portaria.html "O produto está certo?": ordem **sem número** (ex.: "CAULIM BIG BAG – BRANCO") não é mais "número diferente" (vermelho) — fica amarelo "a ordem não diz o número, confira"; depois de confirmado uma vez (apelido em produto_aliases), passa verde.
- (17/11) portaria.html: ao **salvar a ordem importada**, se já existe caminhão na fila **sem ordem** com a mesma placa (ou placa2) ou o mesmo motorista, a ordem é **vinculada sozinha** (confirmarVinculo); mais de um candidato → aviso para usar 📄 Vincular. "Salvar e registrar chegada" não abre chegada nova nesse caso.
- (17/11) dashboard.html: CUIDADO com nomes globais — a função do carregado chamava _qtdItem e sobrescreveu a _qtdItem da produção (produção aparecia 0 sacos). Renomeadas para _carrTipo/_carrQtd; conferido sem nomes duplicados.
- (17/11) dashboard.html: cartão/detalhe do Custo usa `_planoDoMes` — o plano do mês COMPLETO (custo/t e faturamento > 0), não o mais recente; excluídos fora (um CP-0018 em branco passava na frente do CP-0014 de novembro).
- (17/11, migração 148) **Realizado no cartão "Custo do mês" do dashboard**: a aba Planejado × Realizado grava a foto do total da fábrica
  "até hoje" (`_realFotoDashboard` → RPC `custo_salvar_real` → `planejamentos_custo.totais.real`: tonR/tonP, custoR/custoP, fatR/fatP,
  alvoR, uteis/cobertos), só quando muda e de novo depois de salvar o plano. Dashboard `_custoRealHtml`: usa a foto (exata, com a hora);
  sem foto do mês, estimativa (custo × dias úteis com produção ÷ dias úteis, toneladas apontadas, faturamento pelo preço médio/t do plano).
- (17/11) portaria.html Felisbina: `casarFelis` reconhece o nome da ordem com a marca na frente ("ORIGINAL PRO LIGA AD 18L" → LIGA AD 18L: sem ORIGINAL/ORIGINAL PRO, ou o nome do cadastro no fim, se único). Fechamento do dia: com carga salva, os itens da Felisbina da ORDEM entram também (não são bipados) — `felDaOrdem`.
- (17/11, migração 149) **Módulo novo `acerto-pallets.html` (🏷️ Acerto de Pallets, grupo Produção, `MODULO_MAP` id `acerto_pallets`)**:
  por produto e período, tabela por dia/linha (lote, produção/OP provisória, no estoque com QR, fora da contagem, "não existe", carregados,
  laboratório, laudo, saldo sem QR); ＋ Pallet (RPC `acerto_criar_pallet`) e, no detalhe do dia, 🖨 Reimprimir e 🚫 Não existe (RPC
  `acerto_nao_existe`). Impressão: cópia fiel do rótulo do totem.html isolada em `window.RotuloPallet` (se o rótulo do totem mudar,
  copiar de novo) → `impressao_fila` destino laser, ou "Imprimir neste computador". Tudo na Auditoria (módulo ACERTO_PALLETS).
- (18/11) portaria.html Romaneio de saída: item da Felisbina (não é bipado) conta como carregado = pedido (`carregadoDe` → `felDaOrdem`), sem o aviso "saiu a menos".
- (18/11) portaria.html Saída: carga só de bag/granel trava 'Pallets' em 0 (`_sa.semPallet`) — 028526 tinha 39 × 28 kg descontados (corrigido no banco). Romaneio: linhas da ordem com o mesmo produto/pedido/cliente (ex.: 37 + 2) dividem o carregado em vez de repetir o total (`_carregadoTot` + `carregadoDe`).
- (18/11, migração 150) Programação de Cargas: `prog_planos` ignora plano sem linhas — o CP-0018 (em branco, nov/2026) passava na frente do CP-0014 e todo dia aparecia "linha parada".
- (18/11) `prog_publico` (link dos representantes da Programação) com o mesmo filtro: só plano ativo com linhas.
- (18/11) escala.html: o seletor de pessoas só lista encarregados, operadores e serviços gerais — classificação de pessoas do Custo & Precificação (plano do mês da escala ou o mais próximo com pessoas, ex.: CP-0015 dez/26): fora quem está em Fora deste custo, Administrativos, Mecânicos e Eletricista; sem grupo entra se a função for serviços gerais/operador/encarregado (`elegivelEscala`). Quem já está na escala (qualquer turno/linha/limpeza/férias/ausência) some da lista (`idsNaEscala`).
- (18/11, migração 151) escala.html: status **Programado** (escala montada antes; selo amarelo, filtro "Programadas"). Vira **Ativa** sozinha quando o período começa: RPC `escalas_promover` ao abrir a Escala e 1× por dia por navegador no `initSidebar` (js/utils.js) — Produção e Laboratório só leem escalas ativas.
- (18/11, migração 152) escala.html: **+ Operador** embaixo do Operador de Máquina em cada turno (chips; `escalas.operadores` no 1º, `turno2/turno3.operadores` nos outros); contam no total, aparecem na visualização/impressão em Coordenação e somem do seletor quando já escalados.
- (18/11) Certificado da DSM 'não abria': a janela abria depois das consultas e o navegador bloqueava; e 7 laudos de granel (LAU-0174 a 0198) não tinham a folha no Storage (só o laboratório monta, e porteiro não tem acesso). portaria-dsm `dsmCert` abre a janela no clique e passa para `certImprimir(laudo, link, w0)` (js/certificados.js; sem acesso ao lab mostra aviso em vez de mandar para laboratorio.html). laboratorio.html `_lauArquivarPendentes`: ao abrir a aba Laudo grava a folha dos laudos finalizados sem arquivo (até 15 por vez).
- (18/11) portaria-dsm: certificado sem laudo/arquivo mostra o motivo NA janela (não 'abre e fecha'); Histórico só mostra 📜 para caminhão com laudo ligado (`_histCert`), senão 'aguardando lab'.
- (18/11) portaria-dsm Histórico: cada caminhão que saiu tem a lista do LOTE (✅ laudo liberado / ⏳ não) para trocar (`histLoteHtml`/`dsmSetLoteHist`, confirma antes); trocar religa o certificado.
- (18/11, migração 153) **Granel automático**: Análise de Pallets tem o quadro `#pal-granel` (hoje + 3 dias com Longa Vida): 🔬 Lançar resultado → RPC `lab_granel_preparar` (OP + registro granel pendente) → abre a análise; ao aprovar, o laudo do lote é gerado e finalizado sozinho (granel sempre, com regra completa ou não: `_lauDiaFechado` e o gatilho pós-aprovação). Quadro da aba Laudo sem o botão 'Liberar' (mostra 'aguardando resultado' / 'gerado').
- (18/11, migração 154) Rótulo **avulso** (Acerto) não entra na distribuição da OP (`totem_alocar`) — antes, uma OP regravada podia tirar a OP do pallet criado no Acerto. Rótulo **descartado** nunca vira pallet. Acerto de Pallets: **quantidade** (até 40 iguais de uma vez, um único envio à impressora) e, no detalhe do dia, 'rótulos impressos sem pallet' com 🗑 Descartar (RPC `acerto_descartar_rotulos`). (Bag 18/11 Linha 2 nº 56–90 chegaram a ser descartados e foram restaurados no mesmo dia — a linha voltou para bag.)
- (18/11, migrações 155–157) **Regularização BPF** (registros jun–nov/2026 não feitos na época): status `regularizacao` com carimbo e
  responsáveis conforme escala (`regularizacao.slots`); bpf.html aba **🧾 Regularização** (KPIs, quem precisa assinar com ✍️ Assinar /
  🖨️ Lista por pessoa, por mês, pendentes de verdade) — cada pessoa assina UMA vez (RPC `bpf_reg_assinar`, data real; imagem em
  `bpf_reg_assinaturas` por referência, carregada em `carregar()`); a gerência (login do João Paulo) conclui (`bpf_reg_concluir`).
  `etapaReg` = 'regularizacao' (fora da fila do Ryan); carimbo no registro (`regBannerHtml`). Regras de quem é quem combinadas com o
  Heliton em 18/11 (ver sql/migrations/155_157). NUNCA preencher assinatura/medição por alguém nem datar assinatura retroativamente.
- (18/11) qualidade.html (Central da Qualidade): registro em 'regularizacao' fica fora da caixa pessoal (etapa 'regularizacao') — antes ele cairia como 'assinar' e poderia ser concluído sem passar pela gerência. A Central depende das DESIGNAÇÕES ativas do BPF (quase nenhuma ativa) — por isso aparece vazia.
- (18/11, migração 158) **Portaria › Caulim e Grafitoso**: aba com nome fixo; material em lista fixa (só os `selecionavel`; sem ＋ Outro); destino **Britador** ou **Fábrica → barracão** (Emitec · Linha 2/3 · Longa Vida, obrigatório); frente escondida (histórico mantido). Colunas 'Destino' e 'Tipo de MP' (`miDest`, `miTipoNome`); indicadores e PDF por tipo de MP. Histórico reclassificado em `tipo_mp` (A_IDENTIFICAR fica fora do saldo). Nota continua por material. Próximo: módulo do Fábio (saldo por barracão = ajuste + balança + viagens − consumo das OPs) e lote de MP em uso.
- (18/11) portaria minério: seletor de material quebra linha (flex-wrap) — antes passava da tela; materiais de histórico em botão menor tracejado no fim.
- (18/11, migração 159) Minério sem 'histórico': material = tipo certo; CAULIM genérico só para 'a identificar' (aviso amarelo + modal **Identificar** `miIdentificarAbrir`); notas listadas por material OU por terem viagem do material (nota mista aparece nos dois).
- (18/11) portaria minério: busca de placa própria (`miPlacaSug`: parte da placa OU do motorista; mostra motoristas, última viagem com material/destino e 🚚 interno com tara; ↑↓ Enter); motorista obrigatório para salvar.
- (18/11) Busca de placa padronizada na portaria: **Fila/chegada** ganhou lista no campo Placa (`acPlaca`: parte da placa ou do nome, transportadora, celular, última vinda; ↑↓ Enter); **DSM** (`chSugerir`) acha por qualquer parte da placa/nome (antes só o começo) e mostra a transportadora; **Filito** (`enSugerir`) sugere desde 1 letra e placa a partir de 2.
- (18/11, migração 160) carregamento.html: 📣 Chamar caminhão pergunta **PARA QUAL UNIDADE** (botões dos barracões; a da ordem em verde) → `portaria_chamados.unidade`; a portaria mostra 'IR PARA A UNIDADE X' grande no aviso; o cartão do pátio mostra a unidade.
- (18/11) js/utils.js **TurnoGuard**: celular compartilhado — pela escala ativa + horários dos turnos, se o logado é encarregado/operador escalado mas NÃO do turno de agora (±10 min), abre aviso 'você está no usuário de outro turno' com o encarregado/operador do turno; 'Sair e entrar com meu usuário' (doLogout) ou 'estou cobrindo' com motivo (auditoria TURNO, vale até o turno mudar). Checa a cada 5 min e ANTES de qualquer assinatura (`padAssinatura` virou async e chama `_padAssinaturaBase`).
- (18/11, migração 161) **Saldo de MP (barracões)** — mp-barracoes.html (menu Suprimentos): cartões Linha 2/3 · Emitec · Longa Vida · Britador, saldo por material = último ajuste + balança (portaria, só leitura) + viagens sem balança − consumo das OPs da linha (ficha técnica); 🚚 Lançar viagens (viagens × peso, de mina ou do britador — baixa a pilha), ✏️ Ajustar saldo (conferência), extrato por material, desfazer (do dia / admin). Central da Qualidade saiu do menu (avisos com som continuam).
- (18/11) laboratorio.html aba MP: 'Montante total do lote' virou texto com leitura em português (`numBR`: '1.000' = mil; antes o campo numérico gravava 1 t) e mostra '= 1.000,00 t' embaixo. 7 lotes que estavam com 1 t corrigidos para 1.000 t (L01/2026-B3, CR, CR3, B2, CR2, A, C). Regra combinada: lote do lab (aba MP) = material que já subiu ou está no britador; o Fábio só informa a quantidade que sobe.
- (18/11, migração 162) **Lote de MP em uso automático**: consumo de MP da OP → lote mais antigo do material com saldo (FIFO, data do lote ≤ consumo), grava producao.lote_mp; mp-barracoes.html seção 🧪 Lotes de MP (em uso/na fila/acabou/encerrado, botão Acabou) + aviso de produção sem lote (hoje: Cinza ~5.227 t sem lote — o lab só tem L01/2026-C de 1.000 t). Pendente: impermeabilizante consumir bag cinza intermediário (ficha técnica) e lote de aditivo.
- (18/11, migração 163) **Bag Cinza da mistura = intermediário** (INT-0001, sem rótulo, não carrega): OP do bag Cinza c/ impermeabilizante desconta a MP Cinza e gera o intermediário; ensacados c/ impermeabilizante consomem o intermediário (não mais a MP Cinza — era descontada em dobro); lote de MP herdado dos bags. Saldo do intermediário começou negativo (−9,46 t: bags de antes de novembro) → fazer inventário em Insumos. Pendente: insumo e dosagem do IMPERMEABILIZANTE nas fichas; lote do aditivo depende de o almoxarifado lançar entradas com lote (producao.lote_aditivo).
- (18/11, migração 164) Fichas dos ensacados c/ impermeabilizante pela formulação NanoDry (Liga: 942 Cinza + 50 Ad.1 + 8 Ad.2 · Sikal e Liga Original 50: 885 Cinza + 100 Ad.1 + 15 Ad.3, por tonelada); 3 aditivos novos em Insumos (kg, com lote). Saldos começaram negativos (sem entradas lançadas): fazer inventário do intermediário e dos 3 aditivos em Insumos.
- (18/11) insumos.html: Entrada de insumo aceita **colar a mensagem do WhatsApp** (`moColarLer`: data 'DIA dd/mm/aaaa', item → insumo pelo nome, 'LOTE _ 215', '*1.125kg' = 1.125 kg; vários blocos separados por ____) e **nº de lote novo digitado** (cria o lote na entrada). Aditivos NanoDry em sacos; aditivo concentrado com controle de lote (migração/dados 165).
- (18/11) bpf.html ESCOPO: linhas Linha 2, **Linha 3** e Longa Vida; produtos caulim 25 kg, Big Bag e **granel** (Longa Vida/DSM); fora: Liga, Sikal, NanoDry/impermeabilizante (`reFora`). Granel não gera aferição de ensacadeira (g_ensaque, g_verif07). Antes a Longa Vida (granel) e a Linha 3 (caulim 25 kg) não geravam nenhum registro. Gatilhos olham os últimos 3 dias (o histórico antigo não é gerado de novo).
- (18/11, migração 166) **Dossiê** (dossie.html, menu Qualidade; botão 🗂️ Dossiê do BPF abre ele): lotes recentes, busca única (`dos_busca`), espinha de peixe 6M do lote com fichas BPF agrupadas por formulário (abrem no bpf.html?reg=), laudos (granulometria + arquivo assinado), cabeça = resumo (produção, laudos, balanço, cargas, granel, unidades), rede clicável lote ↔ MP ↔ cliente ↔ carga (`dos_lote/dos_cliente/dos_mp/dos_carga`), CSV e PDF em cada nível, link direto dossie.html#lote=XXXX. Entregas 2 e 3 pendentes (contraprova, reclamações, simulado de recall, documentos; pessoa, equipamento, período, ZIP, perfil Auditor).
- (18/11, migração 167) **Dossiê entrega 2**: contraprova por lote (lab_contraprovas: registrar/descartar, item na espinha Medição — pendente se não registrada), reclamações ligadas ao lote (lote/NF) e ao cliente (nome aproximado), documentos (laudos, PDF da ordem de carregamento, NF do granel), 🚨 simulado de recall com o lote (mede o tempo, preenche o REG-POP11-01 e manda para assinatura da Qualidade + Diretoria).
- (18/11, migração 168) **Dossiê entrega 3**: visões 👤 Pessoa, ⚙️ Equipamento e 📅 Período (dos_pessoa/dos_equipamento/dos_periodo), 📦 pacote ZIP do lote (JSZip: resumo HTML, CSVs de registros/cargas/unidades/produção, laudos, PDFs das ordens e NF do granel), 🔗 copiar link do lote, registro de consulta (auditoria DOSSIE/VIEW; botão 🕘 Consultas para SADM/ADM/DIR/QLD), perfil **AUD (Auditor)** só consulta — criar o login em Configurações › Usuários.
- (18/11) portaria.html: 'Sem cadastro no ERP' no Fechamento do dia vinha de itens-lixo da importação da ordem (rodapé do PDF impresso pelo navegador: link do SalesCode e data/hora — ordem 028540). `ehLixoDaOrdem` filtra em itensParaGravar; as 2 linhas da 028540 foram apagadas do banco.
- (18/11) portaria.html: (a) aviso vermelho na fila de caminhão há mais de 12 h sem sair (avisoEsquecidos); (b) nº de pallets da saída vem do Carregamento e fica travado (duplo clique libera) — só fica livre se a ordem tem item sem bipar; (c) peso esperado soma também o que está na ORDEM e não foi bipado (romaneio_itens × peso do cadastro; lista no aviso) — fim do falso alarme da 028542.
- (18/11) Regra fixa SalesCode × ERP para impermeabilizante (`regraImperm` em js/programacao-motor.js e portaria.html, antes do apelido): 'LIGA ORIGINAL COM IMPERMEABILIZANTE' sem número = Liga Concentrado c/ Impermeabilizante 10kg; com '50' = Liga Original c/ Impermeabilizante 50; LigaPro/LigaNex/Sikal pelo nome. Apelidos no banco corrigidos (o porteiro tinha ligado o texto sem número ao '50' em 18/11) e ordem 028542 regravada como Liga Concentrado c/ Imp. 10kg.
- (19/11) portaria.html: esperado soma só produto da ORDEM sem nenhuma unidade bipada (carga parcial de bag — pedido 50, carreta leva 40 — não soma). 028540 peso_esperado gravado 21,84 t (GeoPlus 20Kg). Conferência 16–18/11: única diferença real é o Sikal da 028533 (+1.924 kg, +4,6 %); 028530 +866 kg = 30 un Felisbina AD 18L sem peso no cadastro.
- (19/11, 169) Produção 18/11 + madrugada 19/11 lançada pela planilha; pallet_sacos_calc_v2 por posição na OP; lote do aditivo gravado na OP por gatilho; 25 kg Branco 01 zerado (acabou); entrada aditivo 450 kg lote 215.
- (19/11) portaria.html: caminhão cadastrado como Rodotrem abre a tara (chegada/início) e o bruto (saída) já em 'pesar em 2 partes' (`rodoAuto`), e o select de veículo da chegada liga/desliga sozinho — a 2ª pesagem no campo normal apagava a 1ª. PHX8J51 (028547) corrigido para tara 25,480 t.
- (19/11, migração 170) portaria-filito.html: Nº do pedido e Peso caçamba no CADASTRO do motorista (aba Motoristas: campos, colunas e relatório). Na entrada, ao escolher motorista/placa, vêm sozinhos; nas janelas de tara/colocar pedido/bruto, se a viagem não tem, vem do cadastro (aviso verde). Mudou o pedido → atualizar na aba Motoristas. Semente com a última viagem de cada motorista.
- (19/11) bpf.html Regularização: coluna 'Já assinou' virou link (N 👁) que abre os registros assinados pela pessoa (data, turno, linha, formulário, nº, papel, situação) + a assinatura dela (bpf_reg_assinaturas: imagem, hora, quem coletou); toque abre a ficha. Perfil AFR (Ryan) recebeu bpf ver/preencher/exportar.
- (19/11) bpf.html: quadro de registros do POP ganha a coluna '🧾 Regularização' quando há registros nessa etapa (contavam no 'pendente(s)' mas não apareciam); lista de assinados por pessoa fecha o alerta antes de abrir a ficha.
- (19/11) bpf.html: janelas maiores — ficha (modal-lg) até 1280 px/96vw e 94vh; diálogos com tabela até 1180 px e 80vh (sem rolagem lateral).
- (19/11, migração 171) bpf.html Regularização: botão 🚪 Saiu (SADM/ADM/DIR/GER/GIN/QLD/SGR) para quem saiu da empresa — data de saída (vem de funcionarios.demissao), obs; avisa registros DEPOIS da saída (escala errada); ficha mostra '🚪 não assinou — desligado em …'.
- (19/11, migração 172) dossie.html: escopo nutrição animal (lotes recentes e busca: 25 kg, Big Bag, granel), sugestões enquanto digita (dqSugerir), laudo/arquivo .html abre como página (blob text/html; antes mostrava o código). 10 bags 18/11 restaurados.
- (19/11) dossie.html: links para a ficha do BPF abrem com window.open (abrirFicha) — com target=_blank a aba nova não levava a sessão (sessionStorage) e caía no login.
- (19/11) Dossiê MP: 'o que foi produzido com esta MP' filtra pelo produto que consumiu a MP (antes listava todos os produtos da OP, ex.: 25kg Branco 02 e Creme 02 no lote B1) e soma por lote+produto com a MP usada (t); MP do lote idem (dos_lote_mp).
- (19/11) dossie.html: 'abrir ficha' abre a ficha do BPF numa janela por cima do dossiê (iframe bpf.html?reg=ID&embed=1) com 🖨️ Imprimir e 'Abrir no BPF ↗'; bpf.html ganhou o modo EMBED (só a ficha, sem menu nem varredura).
- (19/11) portaria.html rodotrem: um painel só da balança para as 2 partes (`rodoPinta`): 'Usar como 1ª parte' → 1ª FIXA; 'Usar como 2ª parte' só libera depois que a balança mostrou movimento (ou mudou >300 kg) — a carreta avançou. Antes cada parte tinha o seu quadro e dava para pegar a 1ª de novo.
- (19/11) custo-precificacao.html: impressão nova da aba Capacidade (`imprimirCapacidade` / `_printCapacidadeV2`, A4 deitado): pág. 1 indicadores do mês + calendário + resumo por linha (horas disponíveis/ociosas) + produção planejada por linha de custo EM SACOS (bag un., granel t); pág. 2 pessoas do plano (nas linhas por turno e apoio por grupo, um nome por linha; grupo 'fora' não entra); pág. 3+ linha → turno (horas, equipe 👷, produtos). Botão '🖨️ Imprimir capacidade' no card do calendário; 'Imprimir esta aba' na Capacidade usa a nova.
- (19/11) escala.html: botão ⚡ Gerar próximas semanas (gerarSemanasSeguintes): a partir da última escala cria N semanas seg–sáb revezando a equipe inteira manhã ↔ noite (encarregado, operador(es), linhas, limpeza); madrugada, férias e ausências iguais; feriados da semana na observação; status programado. Dezembro gerado no banco: Semanas 50–53 a partir da 49 (Narcizo/Henrique de férias o mês todo; Natal e Ano Novo nas observações).
- (19/11) escala.html: '⚡ Gerar próximas semanas' virou planejador de REVEZAMENTO com arrastar (rv*): grade linhas × turnos mostrando a próxima semana (encarregado/operador, cada linha, limpeza); arrastar troca equipes na mesma linha; botões 🔁 Manhã↔Noite, 🔄 Girar 3 turnos (madrugada→manhã→noite→madrugada) e 📌 Ninguém muda, para todas ou por linha; o movimento vira regra e se repete por N semanas; feriados na observação; histórico registra o movimento.
- (19/11) escala.html Editar/Nova: botão '🔀 Trocar equipes entre turnos' no cabeçalho do formulário — mesma grade de arrastar (ed*), troca direto no rascunho (encarregado/operador, cada linha, limpeza), atalhos 🔄 girar e 🔁 Manhã↔Noite por linha; 'Aplicar no formulário' e depois Salvar.
- (19/11) bpf.html: BPF_OCULTAR_ATRASADOS=true — os ~1.021 registros 'a preencher' com data < 19/11 criados em 19/11 (correção do escopo: Longa Vida/Linha 3 ago–18/11) ficam fora das telas até finalizar a regularização (_regsOcultos; não apagados; contam na deduplicação da varredura); aviso na aba Regularização. Depois: regularizar ou desligar a flag.
- (19/11, migração 173) laboratorio.html granel: card do dia com 🚫 Não rodou / ↩ Voltou a rodar (lab_granel_dias) e '🔬 Analisar'; corrigido o erro 'kg ambíguo' nas funções lab_granel_preparar/liberar. Pendentes combinados: análise automática do que o totem imprime (padrão 10 em 10), BPF nascendo do 1º rótulo do produto, portaria pegar o lote aprovado mais antigo.
- (19/11) PRODUÇÃO PELO TOTEM (decisão do Heliton: OP continua lançada depois; nada nasce de previsão):
  • bpf.html: a partir de BPF_CORTE_TOTEM=2026-11-20 as fichas por lote (POP-06 inspeção, limpeza de fim de lote, POP-14 amostragem,
    POP-18 aferição, POP-10 rastreabilidade) e a limpeza de troca de variação nascem da 1ª impressão do produto no totem
    (rotulos_emissoes: dia+linha+lote; refs TOT06/TOT-LIMP/TOT-VAR/TOT14/TOT18/TOT-RASTRO). OP lançada depois não gera de novo o lote
    que veio do totem (_doTotem); granel segue pela OP. Turno: preenchido na ficha por quem executa (o totem não sabe o turno).
    Dias de produção (uniforme etc.) também contam o totem. POP-13 (controle diário) continua pela OP.
  • laboratorio.html: rótulos impressos sem produção lançada aparecem na Análise de Pallets nos DOIS modos; regra completa = botões
    de 10 em 10 (nº 1, 11, 21…); provisório = analisa o 1º. Rótulo descartado não aparece.
  • portaria-dsm.html: saldo do lote no silo (produzido − carregado) e o lote aprovado MAIS ANTIGO com saldo já vem marcado na saída.
  • dossie.html (migração 174): 🚫 Bloquear lote / 🔓 Desbloquear (SADM/ADM/DIR/GER/GIN/QLD) + faixa vermelha no resumo.
- (19/11) portaria-dsm.html: lote bloqueado (lotes_bloqueados) aparece 🚫 em vermelho na saída e não pode ser escolhido; a sugestão pula; aviso 'não carregar' quando só sobra lote bloqueado; troca de lote (pátio/histórico) recusa lote bloqueado. dossie.html: aviso de granel no bloqueio.
- (19/11) bpf.html Minha fila: tarefas agrupadas por LOTE (linha + lote, tirado de origem_det) + seção 'Do dia'; em verde '👤 VOCÊ executa' quando a função da tarefa é uma das designações de quem está logado (vale para todos os usuários); nas outras, 'executa: <função>'.
- (19/11) carregamento.html: "não tinha QR / sem rótulo / etiqueta" NÃO é motivo de sair menos — ao digitar isso (pátio ou desktop) o
  encarregado tem que informar QUANTOS pallets/bags sem QR (patioSemQrPerguntar/patioSemQrOk): entram como avulso rotulo_antigo
  (pallets_sem_qr × pallet padrão), contam como carregados, no nº de pallets e no peso esperado da portaria. Acerto 028534
  (Sant'Ana A01MXK: +1 pallet Sikal 190 sc sem QR; portaria 22 pallets, esperado 41,8 t; diferença +1,19 t = Sikal acima do peso + Felisbina).
  028551: Sgavioli 200 sc (Liga) na ordem sem bipar e balança +1,84 t → provável pallet sem QR, a confirmar com o encarregado.
- (19/11) portaria.html Fechamento do dia: caminhão que ENTROU até 24:00 e saiu até 02:00 do dia seguinte conta no dia em que entrou
  (vale para a portaria e a DSM); quem saiu 00:00–02:00 tendo entrado no dia anterior vai para o dia anterior.
- (20/11, migração 175) rótulo de Big Bag/Caulim 25 kg impresso no totem vira pallet PENDENTE na hora (tg_rotulo_vira_pallet) → aparece na lista principal da Análise de Pallets sem esperar a OP; totem_alocar adota ao lançar a OP e apaga o impresso a mais.
- (20/11) portaria.html Fechamento do dia: produto da ORDEM sem nenhuma unidade bipada (não Felisbina) entra pela quantidade da ordem (028551: Liga Original 20 kg 16 sc e Topdry 5 faltavam); bipado a menos segue como carga parcial.
- (20/11) portaria.html: QUANTIDADE TEM QUE BATER — cargaDaOrdem calcula faltas (produto da ordem com carregado < pedido e sem motivo_menos no Carregamento; Felisbina e Topdry fora); a saída mostra o aviso vermelho e confirmarSaida NÃO libera (devolver ao carregamento para declarar pallets sem QR ou motivo). Conferido com dados reais 10–19/11: só a 028551 travaria (Liga 1.800/2.000 sem motivo; Liga Original 20 kg 0/16); cargas parciais com motivo (028512/13/35) passam.
- (20/11) REGRA DA CARGA (Heliton): a ordem tem que FECHAR no Carregamento — só finaliza com a quantidade da ordem, bipando ou
  declarando pallet SEM QR (pallets × pallet padrão + sacos soltos; não aceita mais que o que falta). Acabou o "saiu menos com motivo" para SACARIA; BIG BAG continua podendo sair menos com motivo (faltaRigida)
  (pátio: patioSalvar vai direto para patioSemQrPerguntar; desktop: salvarCarregamentoPasso2 recusa; gravarCarregamento recusa incompleto,
  exceto reenvio offline/assinatura). Felisbina e granel fora. A portaria NÃO trava a saída por isso (trava tirada); o fechamento da
  portaria continua somando o produto da ordem sem nenhuma unidade bipada.
- (20/11) laboratorio.html granel: dias do silo incluem os dias com PRODUÇÃO da Longa Vida lançada (_grDiasOP; o 16/11 com 29,4 t não aparecia); dia com produção não mostra 'Não rodou' e sim '✓ rodou (produção lançada)'; até 4 dias anteriores + hoje.
- (20/11) portaria.html SalesCode × produto: FELISBINA PRIMEIRO (casarTudo e produtoErpDoItem conferem casarFelis antes do apelido/produto_id);
  sinônimo FEL_SIN "STAND POUCH" → STAND POUNCH 10 DOSES; aprenderApelidos não grava apelido de nome que casa com a Felisbina.
  Banco: apagados os apelidos errados (LIGA ORIGINAL STAND POUCH→Liga Original 20kg; ORIGINAL PRO TOPDRY RODAPÉ/BALDRAME→Topdry fábrica);
  romaneio_itens corrigidos (028551 stand pouch/topdry, 028511 e 028530 Liga AD/Chapistec). Fechamento: botão 📄 abre a ordem de carregamento.
- (20/11) Respostas do Heliton: "LIGA ORIGINAL STAND POUCH" = STAND POUNCH 10 DOSES (Felisbina); Topdry da fábrica (sacos) NÃO vai em
  carregamento (NAO_CARREGA, fora do casamento da ordem); Liga Original 20 kg = "LIGA 20", "LIGA 20KG", "LIGA ORIGINAL 20(KG)" (apelidos
  no banco); 028551: Sgavioli 200 sc = 1 pallet sem QR (lançado; portaria 10 pallets, esperado 20,0 t, balança +130 kg).
  Conferência carregamento × planilha 03–18/11 (fechamento da fábrica): todos os dias batem por produto; portaria 16–19/11 bate.
- (20/11) portaria.html Fechamento: item da Felisbina que o Carregamento já registrou não é somado de novo pela ordem (028534 SIKALMAX 200→100, SIKAL 5L 40→20, 1L 240→120; 028551 LIGA AD 1L 24→12, 3,6L 16→8).
- (20/11) laboratorio.html granel: dias aprovados (ou com laudo) saem dos 'dias no silo' (ficam no Laudo); dia marcado 'não rodou' sai (hoje continua com ↩); '🚫 Não rodou' em todo card não aprovado (sem o '✓ rodou'); HOJE pede confirmação (a linha pode ligar até 23:40) e dia com produção lançada também pede.
- (20/11) laboratorio.html (Não rodou) e dossie.html (bloquear/desbloquear lote, copiar link): confirmações e motivo em MODAL do ERP (erpConfirm / modal próprio) — nunca confirm()/prompt() do navegador.
- (20/11) tg_rotulo_vira_pallet vale para TODOS os produtos do totem (todas as linhas; granel fora): Emitec e Linha 3 também entram na Análise de Pallets na hora.
- (20/11, migração 176) Lançada a planilha até a madrugada de 20/11 (9 OPs, insumos, paradas, Felisbina, entradas e diferenças) — fechamento de 19/11 batendo com a planilha. totem_alocar não apaga mais o rótulo a mais de HOJE/ONTEM (fica em análise sem OP).
- (20/11, migração 177) programacao-cargas.html: 💬 observação da fábrica no pedido (balão verde-limão no card do quadro e 💬 nas listas; editar no modal do pedido); 🚫 cancelar pedido com motivo (sai do quadro, das contas e listas; lista '🚫 Cancelados' na lateral, abre com quem/quando/motivo e ↩ Reativar); Carregadas: busca também por produto + filtro 📦 por produto e modal largo (até 1400 px).
- (20/11) programacao-cargas.html: botão 💬 Obs nos botões do card (ao passar o mouse) abre um modal rápido para escrever/editar/apagar a observação sem abrir o pedido (Ctrl+Enter salva); botões do card em 2 linhas.
- (20/11) programacao-cargas.html: observação aparece INTEIRA no card (sem cortar); corrigido o 💬 Obs do card que dizia 'observação apagada' (lia o campo do modal do pedido, que tinha o mesmo id) — agora o texto é passado direto (obs-rap).
- (20/11) programacao-cargas.html: '🚫 Cancelar pedido' passou para o topo do pedido, ao lado de 'Mover para A Definir' (no rodapé ficava fora da tela); modal do pedido rola por dentro (max-height 94vh).
- (20/11, migração 178) Big Bag Caulim Branco 01 1250kg (produto, ficha com o bag ALM-0557, laboratório, apelido, regra SalesCode '1.250 kg escrito' na Programação e na ordem). totem/producao/aferidor.html: sigla do lote ignora qualquer peso no nome (\d+ kg) → continua B01. fechamento.html: linha 'BAG SILICATE CAULIM BRANCO 01 - 1250 KG'.
- (20/11, migração 179) Programação: 'Ordem Cancelada' no SalesCode vai sozinho para 🚫 Cancelados; pedido que sai do SalesCode sem prova de carga (balança/portaria/ordem/bipado) vira Cancelado em vez de 'carregado'. Acerto de 17 pedidos.
- (20/11) programacao-cargas.html: busca mostra o pedido cancelado como '🚫 Cancelado' (quem, quando, motivo) e abre o detalhe do cancelado; cancelado achado na busca não volta para o quadro. Títulos da lateral (Atrasados, Sem data, Produtos sem vínculo, 🚫 Cancelados, 📌 A Definir) com 'ver ›' abrem a lista completa em modal com busca (pedido, cliente, cidade, representante, produto, motivo).
- (20/11, migração 180) Representante (prog_publico): cancelados não aparecem para o representante nem entram na capacidade dele; pedido cancelado que carrega de verdade volta a normal.
- (20/11) Edge prog-rep v4 (login do representante): cancelado não aparece nem ocupa capacidade. Segurança conferida (filtro no servidor por representante). Atenção: link GERAL (*) ativo mostra todos — só uso interno.
- (20/11, migração 181) programacao-cargas.html Links: '🕑 Acessos' em cada link e '🕑 Histórico de acessos (links e logins)' — data/hora, tipo (link, login, senha errada), quem, aparelho (Android/iPhone/Windows + navegador) e IP. Consulta interna no banco não conta como acesso.
- (20/11, migração 182) portaria.html aba '📄 NFs pendentes': saídas desde 16/11 (sem DSM) por cliente da ordem; anexar NF (PDF da DANFE → lê a chave de 44 dígitos com DV e emitente Silicate: número, série, emissão, CNPJ e acha o cliente; foto → digita o número); arquivo em documentos/portaria-nfs; contador de pendentes na aba; busca; 'mostrar também as completas'.
- (20/11) portaria.html NFs pendentes: só Caulim 25 kg e Big Bag; agrupado por DIA com faixa de cor diferente por dia (regra das 02:00 do fechamento); leitura da DANFE do TOTVS: chave, número, série, data de emissão, 'Pedido No. A01xxx' (acha o cliente pelo pedido; NF de pedido de outra ordem é bloqueada e mostra a ordem certa) e placa (avisa se for diferente). Testado com a NF 84738 (A01MUG, NRZ0611 → ordem 028548).
- (20/11) portaria.html NFs pendentes: '📤 Subir PDFs' (vários) e área de arrastar — cada DANFE é lida e anexada SOZINHA ao caminhão/cliente pelo 'Pedido No.' (desempata pela placa); NF repetida é ignorada; o que não liga fica listado para anexar à mão. Testado com a NF 84738 → ordem 028548.
- (20/11) NFs: lote só anexa sozinho quando é seguro (pedido em 1 caminhão e placa da NF igual; ou a placa decide entre vários) — senão manda anexar à mão; botão ✕ tira NF anexada errada (permissão de excluir, apaga o arquivo, registra no log).
- (20/11) portaria.html Fechamento do dia: as ações da linha viraram um botão só '⋯ Ações' (ordem, ver/imprimir romaneio, certificado, NF por cliente — anexar ou abrir — e voltar para o carregamento); selo 🧾 x/y com as NFs de Caulim 25 kg/Big Bag da saída.
- (20/11) portaria.html FICHA DA SAÍDA (abrirFicha): clique na linha do Fechamento ou ⋯ Ações › Ver tudo — topo (placas, veículo, ordem, unidade, selos saída/NF/certificado), abas Resumo (linha do tempo com quem e quanto tempo, carga por cliente com pedido/produto/carregado×pedido/lote/NF, documentos com abrir, pesagem, motorista e veículo, conferência 'tudo bate?' — pedido×carregado, balança, NF, certificado, transportadora da ordem), Carga (produto/lote/unidades + códigos bipados), Nota fiscal (por cliente, anexar/abrir), Certificado, Histórico (quem fez cada etapa + anotações); rodapé Imprimir tudo (romaneio + NFs em abas + documentos) e Voltar para o carregamento.
- (20/11) portaria.html TUDO ABRE NA FRENTE: window.open da Portaria (romaneio, certificado do certificados.js, NF, PDF da ordem, impressões) vira um visualizador por cima (iframe, z 1500) com 🖨️ Imprimir, ↗ (outra aba, se quiser) e ✕/Esc; WhatsApp continua fora. Modais de documentos/ordem/bipados ficam acima da ficha.
- (20/11) Aba 'nfs' registrada em js/utils.js (lista de abas da Portaria nos Perfis); portaria.html esconde a aba sem permissão. Banco: PRT ver/anexar (sem excluir), MIN sem acesso.
- (20/11, migração 183) dossie.html: NF anexada na Portaria aparece no lote (tabela de cargas e botões de documentos), no cliente (cargas) e na carga ('Notas fiscais' com cliente, emissão e ver; aviso se não tem); ZIP do lote leva as NFs; busca acha a carga pelo nº/chave da NF; arquivos abrem NA FRENTE (visualizador), não em outra aba.
- (20/11, migração 184) BPF: atrasados até 18/11 foram para a Regularização (1.051 + 34 POP07-02 pendentes de calibração); total 3.037 em regularização; de 19/11 em diante é rotina do Ryan. bpf.html não oculta mais nada (BPF_OCULTAR_ATRASADOS=false).
- (21/11) Visualizador 'na frente' com z-index 99000 no Dossiê e na Portaria (no Dossiê o painel do lote ficava por cima da NF); confirmações e avisos do sistema continuam acima.
- (21/11) bpf.html Minha fila: no topo '🖨️ Para imprimir e levar à linha' (fichas a preencher de 19/11 em diante que OUTRA função executa — operador/encarregado — agrupadas por linha e lote, com 'Imprimir estas N') e '⌨️ Impressas — recolher e digitar' (atalho para cada uma); imprimirFichasPendentes aceita lista de ids. As de 'você executa' continuam abaixo.
- (21/11) Rótulo do Big Bag com o peso certo: totem.html lê peso_unidade_kg do cadastro (Big Bag Caulim Branco 01 1250kg → 'Peso líquido 1.250 kg'); acerto-pallets/aferidor/producao (reimpressões) tiram o peso do nome do produto (…1250kg); sem peso no nome continua 1.000 kg.
- (21/11, migração 185) Planilha lançada até a madrugada de 21/11 (10 OPs; a provisória do laboratório do 25 kg virou a OP da manhã); fechamento 20/11 batendo (produtos, insumos, diesel 1.928,2 L; sem carregamento no feriado).
- (21/11) bpf.html Minha fila: '🖨️ Fichas para imprimir' junta TODAS as fichas a preencher de 19/11 em diante (`BPF_INICIO_ROTINA`; as que você executa E as que vão para a linha; sem as `sem_papel`), por dia → linha/lote, com caixinha por grupo e por ficha e atalhos Todas / Só as que eu executo / Só as que vão para a linha / Nenhuma (`fichasParaImprimir`, `renderImpBox`, `impMarcar`, `impImprimirSel`). Imprime numa vez só, na ordem dia → linha → lote (`imprimirFichasPendentes` respeita a ordem de `soIds`). O botão do topo virou '🖨️ Imprimir todas as fichas (N)' só com essas (antes pegava também as a preencher antigas, ex.: 234 POP-07 da manutenção).
- (21/11) ferias.html VENDA DE FÉRIAS: o campo 'Abono (dias)' virou '💰 Dias vendidos (abono · máx. 10)' com botões 'Não vende' / 'Vender 10' (`ferVender`); no aviso 'Faltam X dias' aparece '💰 Vender X dia(s)' (`ferVenderFalta`: põe no maior período, até completar 30, limite 10 no ciclo); faixa verde 'N dias vendidos · M de descanso' e vermelho se passar de 10. Grava no mesmo `abono` (conta nos 30, igual antes). Impressões/CSV: coluna 'Vendidos'.
- (21/11) portaria.html: aviso '🚨 há mais de 12 h' conta o caminhão CARREGANDO desde o início do carregamento (`_desdeAviso`) — CLH4G43 chegou 20/11 (feriado), começou 21/11 13:35 e aparecia 'há 22h50'. Placa da carreta igual à do cavalo não é gravada (chegada e cadastro do motorista) nem mostrada ('CLH4G43 + CLH4G43'); banco limpo: 10 caminhões em `portaria` e 13 em `motoristas` com placa2 = placa → null.
- (21/11) portaria.html Iniciar carregamento: marcou 2+ unidades → confirmação 'vai mesmo carregar em mais de uma unidade?' (erpConfirm). 028563 (CLH4G43) corrigido no banco para só Unidade 01 (portaria e romaneio).
- (22/11) **NF e laudo no portal do representante** (representante.html + Edge `prog-rep` v6; fonte agora em `supabase/functions/prog-rep/index.ts`):
  Carregados desde `DOCS_DESDE`=2026-11-03 (antes 30 dias), coluna/linha 'Documentos' com 🧾 NF nº e 📜 Laudo (ou 'em breve'/'em análise'). Regras:
  documento SÓ pelo número do pedido (`portaria_nfs.pedido`, `lab_laudo_carregamentos.pedido_numero` separado por vírgula), nunca por cliente/caminhão;
  sem pedido não aparece; ao abrir (`{token, doc:{tipo,id}}`) o servidor confere DE NOVO em programacao_cargas que o pedido é do representante;
  NF = link assinado 5 min (bucket documentos, privado); laudo = HTML do Storage + quadro 'Fornecimento' montado no servidor só com o pedido/cliente
  dele (ligação com mais de um pedido: quantidade pela ordem só do pedido dele). Celular: NF abre em 'Abrir a NF' (PDF não aparece dentro da página).
  Lacuna: 03–15/11 (10 pedidos de caulim) não têm NF nem laudo ligados no sistema (NF na portaria e ligação de laudo por pedido começaram 16/11).
  Os 21 vínculos de laudo sem pedido são todos DSM (granel) — não são de representante.
- (23/11) Acerto 028557 (DSN3E95, 21/11): a ordem no banco tinha só A01MWO (1.440 Liga Conc. 10 kg); pelo PDF do SalesCode entrou o 2º cliente A01MXR (RAFA COMERCIO, Taquarituba/SP, 720 un, 4 plt, CIF) em romaneio_itens; na carga, os 4 pallets não bipados viraram sem QR (rotulo_antigo, 720 sc); carga 12 plt / 2.160 sc; portaria 12 plt, esperado 21,6 t (líquido 22,2 t, +0,6 t).
- (23/11, migração 186) Planilha lançada até a madrugada de 23/11 (12 OPs de 21/11 + madrugada 23/11; as 2 provisórias do laboratório viraram as OPs da manhã; GeoPlus 20 kg de 19/11 corrigido para 1.585), insumos/estoque iguais ao Controle Diário de 21 e 23/11, diferenças do mês iguais ao fechamento 21/11, Felisbina 21 e 23/11. Conferido 1 a 1: produção do mês por produto, diferenças, carregado 21/11, saldos de insumos e Felisbina = planilha. Madrugada 23/11: encarregado NATANAEL = Natanael Camargo Dantas (confirmado pelo Heliton).
- (25/11) Planilha lançada até a madrugada de 25/11: 13 OPs (manhã/noite 24/11 + madrugada 25/11 L2; provisórias do lab do 25 kg e do granel viraram as OPs da manhã; Topdry e Imperm. da L3 no elevador de caneca), diferenças 24/11 (Liga −111, Sikal +4, 25 kg Branco 01 +34, Bag Cinza Imperm. +9, Topdry +110), Felisbina 24/11 (+ SACHE BR −4), insumos iguais ao Controle Diário 24/11 (entrada de Liga 10 kg de 23/11 corrigida para 20.000; martelo +30, eixos +2, pallet +120). Fica fora da planilha só a NF 1577 (24/11: Liga 80.000, Sikal e GeoPlus 10.000,77) — a planilha ainda não tem. Horímetros sincronizados.
- (26/11) Planilha lançada até a madrugada de 26/11: 11 OPs (L2 Big Bag B01 manhã 39/noite 51/madrugada 26/11 43; L3 manhã Imperm. 400 (elevador), Sikal 570, Liga 1.540, noite Liga 2.818; Emitec Liga 5.600/6.330, perda 33; Longa Vida granel 11.760 (a provisória do lab virou esta) + 29.400), diferenças 25/11 (Imperm. +16, Bag Cinza Imperm. +4, 25 kg B01 +1, Bag B01 +2), Felisbina 25/11 (+ Liga AD 18L −2, SACHE BR +7), insumos = Controle Diário 25/11 (entradas pallet 200, aditivo 375 lote 215; ajuste tira as NF 1577/1578 do almoxarifado que a planilha não tem: Liga 10 kg −110.006, Sikal −40.003, GeoPlus −10.001, 25 kg −10.000), horímetros e diesel (1.214,4 L) iguais. Pendente: Emitec noite 25/11 só 28 rótulos para 36 pallets (8 sem QR); planilha 24/11 ainda com a carga 028589 antiga (Liga 14.410/Imperm. 200 × ERP 14.270/50 pela ordem).
- (26/11) **Compilados da planilha = ERP (nov/26).** Insumos: início do mês, entrada, consumo, perda, diferença (0) e estoque atual iguais ao RELATÓRIO COMPILADO DE INSUMOS e ao COMPILADO INSUMOS POR LINHA (consumo/perda por Linha 2/Linha 3/Emitec/Longa Vida). Feito sem apagar nada: ajuste de início em 31/10, entrada de acerto (as NF 1577/1578 do almoxarifado ficam, a entrada do mês volta a 220.000 Liga / 100.000 Sikal / 10.000 GeoPlus / 20.000 25 kg), estorno dos acertos de inventário do mês, consumo/perda de acerto por linha (`origem` MANUAL, linha no fim da obs "— Linha X"; motivo 'Compilado da planilha'). Atenção: a baixa da OP (`rpc_baixa_insumos_op`) grava a perda de embalagem DENTRO do consumo — a planilha separa; no próximo lançamento, separar perda (tipo `perda`) ou acertar no fim do mês. Felisbina (compilado Preparador/Topdry/Silicate): mesmo acerto (usuario 'Compilado da planilha'); Lata Imper Pro virou entrada, Material (A)/Veda Massa ajustados no início do mês, Sachê BR entrada 271/consumo 846/diferença 4. Produção por linha: já batia (OPs com 2 produtos contam por `produtos_op`). insumos.html: relatório "📒 Compilado do estoque (igual à planilha)" (Relatórios) e "Consumo por linha" agora lê a linha do texto da obs em lançamentos manuais.
- (27/11) Planilha lançada até a madrugada de 27/11: 10 OPs (L2 manhã 25 kg B01 1.078 + Bag B02 12, noite Bag B02 28, madrugada 27/11 Bag B02 41 — na planilha a linha veio com data 26, o gerador joga madrugada depois da noite para o dia seguinte; L3 Liga 2.640/2.630; Emitec Liga 6.467/6.600; granel 23.520/44.100; provisórias do lab viraram as OPs da manhã), diferenças (25 kg B01 +28, Bag B02 +2), Felisbina 26/11, entradas (pallet 200, martelo 30, grelha 42, aditivo 20 kg 75, concentrado 525 lote 215) e acerto dos compilados até 27/11 (mesmo bloco de 26/11, scripts em /home/claude/pl/gen5.py + tail5.py). Conferido: insumos = Controle Diário, compilados = planilha, carregado 26/11 = planilha, diesel 1.029,1 L, horímetros. (27/11) **Corrigido:** não faltava rótulo — a Emitec fecha pallet de **200 sc** de Liga 10 kg desde 25/11 (antes 180). OPs Emitec 25/11 (28 + 31×200+130) e 26/11 (32 + 33 pallets de 200, sobra 67 sc) refeitas; 60 e 65 rótulos todos ligados. Ao lançar Emitec, confira o tamanho do pallet pelos rótulos do dia (sacos ÷ rótulos).
- (28/11) Planilha lançada até a madrugada de 28/11: 13 OPs (L2 manhã Bag B02 6 + 25 kg Creme 700, noite 25 kg Creme 840 + Bag Creme 9, madrugada 28/11 Bag Creme 16 + Bag B01 14; L3 Liga 3.140/1.980 + Sikal 1.065; Emitec Liga 6.120/2.153 pallet 200; granel 0/79.380; provisórias viraram OPs), diferenças acumuladas (Creme 25 kg 96, Bag B01 6, Bag Creme 3), Felisbina 27/11, entrada pallet 200, compilados até 28/11 (scripts pl/gen6.py + tail6.py), horímetros. Conferido: insumos = Controle Diário, carregado 27/11 = planilha (Liga 9.740, Sikal 4.000, Creme 1.540, B01 54, B02 40), pallets/QR das OPs novas (parciais 153/115/80/70/7 sc).
- (30/11) Planilha lançada até a madrugada de 30/11: 9 OPs de 28/11 (L2 25 kg **Branco 02** 1.121/718 — produto novo no gerador, pallet 77; L3 Sikal 2.820/2.973; Emitec Liga 1.090 e **Sikal 5.700 em pallet de 200** (Emitec fecha 200 também no Sikal); granel 26.460/64.680; provisórias do lab viraram as OPs) + madrugada 30/11 L3 Sikal 2.430 (domingo 29 sem produção; madrugada fica com a data real 30). Perdas de embalagem do dia: Emitec Liga 10 / Sikal 8, L2 25 kg 36. Diferenças acumuladas (Liga 485, Bag B01 5), Felisbina 28/11, compilados até 30/11 (pl/gen7.py + tail7.py), horímetros. Conferido: insumos = Controle Diário de 30/11, carregado 28/11 = planilha, pallets com QR e parciais certos. Sobram rótulos impressos sem pallet (ex.: Emitec Liga 15 impressos p/ 6 pallets).
- (01/12) Planilha lançada até a madrugada de 01/12 e **insumos DIA A DIA = Controle Diário** (1 a 30/11): os acertos do compilado (fim do mês) foram trocados por acertos por dia/linha (`motivo='Planilha diária'`), conferidos 26 insumos × 30 dias (só sobra arredondamento ≤0,005 em pallet/aditivo — coluna guarda 3 casas). Próximos lançamentos: usar o bloco diário (script `lancamento_30-11_insumos_dia_a_dia.sql` / pl/cdi8.json), não o compilado mensal. 30/11: L3 Liga 1.820, Bag B01 5, 25 kg B01 121/830; Emitec Liga 5.400/3.550/1.400 + Geoplus 1.800 (pallet **180**); granel 29.400/29.400; madrugada 01/12 Emitec Liga 3.766. Planilha corrigiu L2 28/11 noite 718→806. Provisórias do lab: Bag B01 estava na L2 (era L3, 5 bags); 25 kg Branco 02 30/11 L2 (770) não existe na planilha → zerada (obs). Pallets sem rótulo criados com QR (L3 25 kg noite 3, Bag B01 5). Carga 028649 gravada 01/12 00:06 (caminhão do turno da noite) → data 30/11.
- (01/12) carregamento.html: carga salva entre **00:00 e 02:00** grava `data` do dia anterior (`diaDaCarga()`), igual ao Fechamento da portaria.
- (02/12) **totem.html: linha em REFORMA não imprime rótulo.** Lê `manutencao_cronogramas` com "REFORMA" no título e hoje entre `data_ini` e `data_fim` (`carregarParadas`, a cada 30 min); a linha aparece cinza "⛔ PARADA — reforma até dd/mm" e não abre. Motivo: 30/11 e 02/12 o operador da Linha 3 imprimiu como Linha 2 (reforma do Moinho 02 de 01/12 a 30/12). Correção feita só no banco (sem reimprimir): `linha` trocada em rotulos_emissoes, rotulos_impressos e producao_pallets (o código impresso L02-… continua lendo) + `totem_alocar`. Próximas reformas: Moinho 03/Linha 3 31/12–26/01, Emitec 27/01–19/02.
- (02/12) **Planilha de DEZEMBRO** (mesmo layout; CDI dia 1 = col 3): lançado até 02/12 — L3 25 kg B01 1.386/385, Bag B01 11/41 + madrugada 02/12 40 (os 40 rótulos L2→L3); Emitec Liga 2.160/6.120 + 02/12 2.590; granel 32.340/44.100 (gerador pl/gend1.py). Insumos dia a dia (inserção, sem apagar) = Controle Diário em 01 e 02/12, Aditivo Concentrado: Heliton confirmou que teve entrada — lançada **entrada 532,51 em 01/12** (motivo `Saldo inicial do mês (planilha)`) para abrir dezembro em 941,5055; ao rodar de novo o acerto diário de 01/12, **excluir esse motivo** (senão o acerto estorna). Felisbina insumos (felisbina.html) = compilados de dezembro (RELATORIO COMPILADO DE INSUMO / TOPDRY / PREPARADOR), acerto de início em 30/11 e do mês em 02/12. Carregado 01/12 = planilha. Diferença PA dez: Liga 94. Felisbina 01/12 lançada (produtos = estoque liberado).
- (03/12) Planilha dez lançada até a madrugada de 03/12 (pl/gend2.py): 02/12 L3 Bag B01 8, **Bag Brasil Minas** 12/27 (produto novo no gerador, lote dd+**A**), 25 kg B01 245; Emitec Liga 1.600/4.400 (a de 2.590 já lançada era **madrugada** de 02/12, não manhã → corrigida); granel 44.100/29.400; madrugada 03/12 L3 25 kg 941, Emitec Liga 3.340. **Encarregado NARCISO em 02/12 = Rafael Gonçalves de Almeida** (Heliton vai corrigir a planilha; inclui Longa Vida). Insumos dia a dia 01–03/12 = Controle Diário (78/78), carregado 02/12 = planilha, Felisbina produtos + insumos (compilados) = planilha, PA dif dez Liga 186 / Bag Brasil Minas 1.
- (03/12) **Portaria → representante: caminhão SEM ORDEM com cliente/cidade.** Na chegada "⏳ Ainda sem ordem" o porteiro escolhe **Cliente** (autocompleta pela RPC `portaria_clientes()` — só cliente/cidade, nunca representante) e **Cidade** → `portaria.cliente_informado/cidade_informada`. O gatilho `portaria_rep_informado` grava `representante_informado` = representante do **pedido mais recente** (programacao_cargas.created_at) do mesmo cliente+cidade; cliente sem histórico fica sem representante. **O porteiro não vê o representante.** Fila mostra "🏢 cliente — cidade". `prog-rep` (v10) põe no "🚛 No pátio agora" do representante as passagens sem ordem com `representante_informado` = ele (`sem_ordem:true`, etiqueta "⏳ ordem ainda não chegou", cliente/cidade "informado pela portaria", motorista/placa/fila). Vinculou a ordem → sai e entra pelo pedido, sem perder a posição.
- (03/12) **Ordem criada (data e hora):** o cabeçalho do PDF do Salescode ("21/11/2026, 10:28 salescode::Ordem de Carga") = criação da ordem → `romaneios.ordem_criada_em` (parser `criada`). Aparece na fila ("📄 ordem criada"), no detalhe da ordem (+ da ordem até a chegada / saída), na ficha, no romaneio impresso e no portal do representante (card do pátio e pasta). Ordens antigas não têm (só as importadas a partir de 03/12).
- (03/12) programacao-cargas.html "O que produzir": bloco **⚠️ Ficou para trás (até ontem)** abaixo do Total de cada linha — total por produto dos pedidos que contam com data < hoje e não carregaram (mesma linha pelo motor).
- (23/11, migração 187) **Perfil PRB** (Porteiro + BPF só da própria regularização) = cópia do PRT + bpf ver/editar; Thiago Rodrigues passou para PRB. bpf.html (`PERFIS_SO_MINHA_REG`, `_soMinhaReg`, `renderMinhaRegularizacao`): abre direto na Regularização, só os registros com o nome dele (27), botão ✍️ assinar só para ele, lista e "já assinei"; esconde menu, POPs, fila e não roda a varredura. Restrição é de tela (RLS do BPF segue aberta a autenticados). Para liberar outra pessoa do mesmo jeito: trocar o perfil dela para PRB (ou criar cópia de outro perfil com o código em PERFIS_SO_MINHA_REG).
- (23/11) funcionarios: cadastro 'THIAGO RODRIGUES FERREIRA DE SOUZA' corrigido para THIAGO FERREIRA DE RAMOS (Serviços Gerais; documentos e nascimento atualizados, telefone removido). Setor/admissão/endereço mantidos. Login (usuarios, PRB, login thiago.portaria) renomeado para 'Thiago Ferreira de Ramos' (Serviços Gerais) e os 27 registros da regularização BPF (slots/assinaturas) trocados de 'Thiago Rodrigues' para esse nome.
- (23/11, migração 188) **Revisão das designações do BPF** (tabela do Heliton): funções novas `escala_linha` (pessoal da linha pela escala) e `portaria`; POP03-01/06-01/18-01 executante = pessoal da linha; 18-02 = Ryan → pessoal da linha → Qualidade; 04-02 e 21-01 começam pela Portaria (5 porteiros designados em POP-04 e POP-21); 07-02, 09-01 e 09-02 = terceiros. Ryan só em POP-04 (encarregado/uniformes), 05, 08, 14, 18; saíram Juraci, Heliton no POP-09, Kaique e os operadores Lucas/Henrique. Diretoria (POP-11) e Auditor (POP20-03) sem ninguém. bpf.html: `FUNCOES_PAPEL` (escala_linha, terceirizada) = só "📄 No papel", lançado por quem coleta (`ehColetorBpf`: serviços gerais designado ou gestão do BPF); tarefas abertas passaram para a função nova.
- (23/11) BPF — papel do Ryan: ele IMPRIME e recolhe as fichas da linha e do encarregado; designado só em POP-08 (pragas) e POP-14 (amostragem). bpf.html: nome de quem assina vem da ESCALA da semana (`nomesEscala`: encarregado do turno; pessoal da linha = operador(es) + membros da linha + limpeza; turno/linha tirados da ficha/tarefa) — já sai impresso na ficha ("Nome legível") e preenche o "Assinou no papel" (datalist). Encarregado: designado assina no sistema; quem coleta (`ehColetorBpf`) lança a assinatura do encarregado feita no papel. POP18-02 = pessoal da linha → Qualidade. POP05-01 (caixa d'água) ficou sem executante designado (decidir).
- (23/11, 189) **POP-03 — uma ficha por limpeza feita** (PDF do POP-03 rev. 01: 6.d "a cada execução"; item 7; "rotina diária integrada ao encerramento do lote/expediente"). De 19/11 em diante: limpeza diária (fim do expediente) + troca de variação (pela sequência real do totem; material = código do lote sem data) + parada não programada + manutenção. Fim de lote não gera ficha própria (o lote leva a data: termina na virada do dia = limpeza diária, ou na troca de material = ficha de troca). 9 fichas de 19–23/11 canceladas com motivo/trilha; a troca Creme 02 → Branco 01 de 21/11 21:42 nasce pela varredura (ref TOT-VAR/2026-11-21/Linha 2/20261121B01). Limpeza 19/11→: 17 → 9.

### BPF — geração conforme item 7/12 de cada POP (23/11/2026, migração 190)
- POP-06/10/14/18: **uma ficha por LOTE** (`_filtroPrimeiraOP`: mesmo data|linha|lote em várias OPs → só a 1ª OP por created_at,id gera; ref inalterada).
- POP-13: **por lote/turno** (`g_lote_prod` agrupa data|linha|turno|lotes; ref = 1ª OP; campo op lista todas as OPs).
- POP-21: **fonte única = Portaria** (`g_veiculo_port`): só caminhão com `numero_ordem` e com produto no escopo (romaneio_itens ou carregamentos.itens; Liga/Sikal/Felisbina não gera). `g_veiculo` (Carregamentos) só para ordem que não passou pela Portaria. Ref `PORT21/<id>` ganha `/<ordem>` se a antiga foi cancelada (sem ordem).
- `bpf_formularios.sem_papel=true` em REG-POP10-01, 15-01, 15-02 (eletrônicos no POP) → saem da impressão do Ryan.
- 25 duplicadas/fora de escopo de 19–23/11 canceladas com motivo (tarefa + ficha), nunca juntadas.
- Dossiê (`dos_lote`): inclui REG-POP07-02 e 18-02 dos dias do lote e REG-POP21-01 pela ordem de cada carga do lote (campos.ordem). dossie.html: 18-02 em Máquina, 21-01 em Método.

### manutencao.html — aba 🔩 Rolamentos (23/11/2026)
- Soma por CÓDIGO os rolamentos **dentro de motor** (componente nome ~ rolamento e `grupo_pai` ~ motor; mancais fora). Status = `calcStatus(comp, horímetro do equipamento)` (mesma conta do Monitor); sem intervalo ou sem registro → "sem" (não conta).
- Colunas: vencidos · próximos · em dia · total instalado · estoque (almoxarifado por `almox_id` do componente, senão código no nome) · comprar = vencido+próximo−estoque. Clique no código abre linha · equipamento · motor com botão ✅ Executar revisão (`.btn-exec-rev`). 🖨️ lista de separação/compra.
- `js/utils.js`: aba `rolamentos` adicionada em manutencao (permissão por perfil; perfil antigo herda do módulo).
- Horímetro: a produção.html grava hf da OP em linhas_producao + equipamentos_linhas ao salvar; OPs lançadas direto por SQL NÃO sincronizam — rodar o sync depois (23/11 corrigido à mão).

### manutencao.html — ficha única + tela curta de baixa (23/11/2026)
- **Ficha** (`_fxFichaHTML` / `_fxImprimir`, 2 por A4 deitada, sem fundo pintado, logo de `_empresa.logo` ao lado do nome): mesmo layout para OS impressa (`imprimirOS`→`imprimirFichaOS`) e em branco (`imprimirFichaBranca`). Lista de equipamentos/partes = papel da Silicate (partes agrupadas). Itens da OS = componentes do Monitor (os_lote + filhos: rolamentos do motor). QR = `manutencao.html?baixa=<nº>` (api.qrserver) → `verificarURLParams` abre a baixa.
- **Tela curta** `abrirBaixa({modo:'monitor'|'os'|'ficha'})` / `salvarBaixa()`: data, início/fim (OBRIGATÓRIOS), horímetro, quem fez, tipo, especialidade, itens (marcar feito), peças (só registro em os_itens/pecas_trocadas — sem baixa de estoque; busca no almox opcional; "saídas do almoxarifado sem OS" do equipamento com 1 toque → vincula o movimento), o que foi feito (obrigatório). Encarregado = `encarregadoDaEscala`. Grava OS concluída completa + `atualizarHistoricoLote` (revisão de cada componente).
- Religados: `abrirRevisao`, `executarRevisaoLote`, `concluirOS`, `concluirOSRapido`, Kanban→Concluída, `imprimirOS`, `imprimirFichaBranca`; botão "📝 Lançar Ficha" (ficha em branco → gera nº). Programar inalterado (oferece imprimir a ficha da OS criada).
- Retirados: card Controle do Gestor, campos gestor/encarregado manuais, checklist 32 perguntas e análise de falha do formulário da OS (dados antigos preservados), pendências "sem aprovação do gestor"/"sem encarregado". Preventiva: plano e ficha de rotina inalterados; a OS do plano conclui pela tela curta.
- Máquina sempre liberada (campo não existe na ficha).

### carregamento.html — "N plt" do pedido inteiro (23/11/2026)
- `linhasRomaneio`: quando a ordem põe "N plt" só numa linha do pedido e as outras linhas do mesmo pedido/cliente vêm sem plt, o N vale para o pedido todo → sacos/pallet = total do pedido ÷ N, distribuído por linha (só se der inteiro e ≥ 20). Ex.: ordem 028569 De Melo 1.600 Liga + 400 Liga Imperm. em "10 plt" → 200/pallet = 8 + 2 (antes 160/pallet e 3 pallets de imperm. pelo pallet de 180 do estoque).
- Pallet MISTO (23/11): pedido cujo total ÷ N plt dá pallet inteiro (pp) mas algum produto não fecha em pallets inteiros (ex.: 028542 Construsilva 270 Liga + 90 Imperm. em 2 plt de 180) → cada linha recebe `palMisto={pp,n,ped,cli}` e `palOrdem=pp`; `patioLinhaInfo` conta pallets em fração (1,5 + 0,5 = 2; `fmtPal`); card mostra `txtMisto` ("pedido em 2 pallets: 1 cheio + 1 misto com 90 Liga + 90 Imperm."); ao bipar o último pallet do produto, `patioIncluir` leva só o que falta (`_extra` "Pallet misto — vai X sc, Y ficam no estoque"), preservado no recálculo de ordem nova.

## Leitura de fichas por foto — edge function `ler-ficha` (24/11/2026)
- Supabase secret `GEMINI_API_KEY` (Google AI Studio, projeto "ERP Silicate", nível gratuito — NÃO ativar faturamento). Chave nunca vai pro front/repo.
- POST /functions/v1/ler-ficha (verify_jwt) body `{prompt, imagens:[dataURL...], json?:true, modelo?}` → `{ok, modelo, texto, dados, tentativas}`. `{ping:true}` lista modelos.
- Fila de modelos com fallback em 503/429/404: gemini-3.8-flash → 3.5-flash → flash-latest → 3.1-flash-lite (2 voltas). gemini-2.5-flash não existe mais p/ contas novas.
- Sempre mostrar o lido para conferência antes de lançar.

## Lançamento do Dia — lancamento-dia.html (24/11/2026, Fase 1: produção)
- Menu Produção → "Lançamento do Dia" (módulo `lancamento_dia` em MODULO_MAP; perfis não-admin precisam ganhar "Ver" em Perfis).
- Tabela `lancamento_dia` (migration 197): 1 rascunho por data/linha/turno; status rascunho → pronto (botão "Conferido") → lancado | nao_rodou. `dados`: encarregado, operador, equipe, desligou_refeicao, lenha_bercos, lote_mp, produtos[{produto,hi,hf,qtd|conchas,cap,perda,elevador}], paradas[{h_ini,h_fim,motivo,obs}], auto_motivo, foto_url, leitura{duvidas}, ops{produto→producao.id}.
- Abre em D-1. Foto(s) → `subirFotoStorage` (bucket fotos/fichas-producao/<data>) → edge `ler-ficha` (urls) → `dadosDaLeitura` (MAPA_FICHA nome impresso→produto; MAPA_MOT texto→motivo; funcDaFicha). Data da ficha ≠ dia aberto → pergunta.
- `calcular()`: base madrugada 6,33 / manhã-noite 7,33; +1 h se NÃO desligou na refeição; trabalhado > base → base = trabalhado; Longa Vida base = trabalhado e sem paradas. Parado = base − Σ(hf−hi). Paradas da ficha > parado → reduzidas na proporção (aviso). Sobra → parada automática: madrugada 00:00 / manhã 07:20 "PARTIDA DA FABRICA"; noite até 23:40 "DESLIGAMENTO FABRICA" (motivo trocável). H.D por produto ∝ horas; H.P = H.D − horas; paradas de cada OP ∝ H.P; lenha (berços×3 m³) ∝ quantidade (mesma unidade) senão ∝ horas. LV granel = conchas × 2.940 kg. L3: produto com H.I < horímetro da linha − 5000 = elevador de caneca (`elevador:true` no produtos_op; não conta no horímetro da linha nem na continuidade).
- Avisos: H.I ≠ H.F do turno anterior, pulo entre produtos, pallets da ficha ≠ rótulos do totem, sem encarregado. Erros (bloqueiam): sem produto/horímetro/qtd, hf<hi, >12 h, parada sem motivo/horário.
- "Lançar tudo" (só turnos conferidos): 1 OP por produto (igual planilha). Alvo: dados.ops → OP do turno com o mesmo produto → OP PROVISÓRIA do lab (mesma linha/produto; mantém op_numero/status aprovado, limpa obs). Depois: reconciliarPalletsOP (cópia do producao.html), rpc_baixa_insumos_op, horímetro da linha (máx hf sem elevador), trava BPF rotulo_sem_rt. Turno já lançado pela Produção aparece "já no sistema"; abrir converte as OPs em rascunho (dadosDasOPs) para editar aqui.
- Sem textos de "planilha" em obs/origem.
- (24/11 tarde) Dia da fábrica = Manhã D + Noite D + MADRUGADA D+1 (igual FECHAMENTO DIÁRIO da planilha e fechamento.html). `tData(turno)` dá a data real da OP; rascunho e OP gravam a data real. Provisória do lab casa por data real + linha + produto (qualquer turno) via `_todasOps`.
- Passos (abas): 1 Produção · 2 Insumos · 3 Produto acabado · 4 Felisbina · 5 Fechar. Rascunho de cada passo em `lancamento_dia` linha='DIA', turno='insumos'|'produto'|'felisbina' (status rascunho/lancado).
  - Insumos: códigos do INS_FAB (embalagens, pallet, lenha, martelo, gaveta, grelha, eixos, stretch, aditivos); ontem / entradas / OPs (inclui madrugada D+1) / outros; inputs consumo por linha (origem MANUAL, motivo 'Consumo <linha>', origem_id 'LD-<data>'), + entrada, contagem → ajuste INVENTARIO. Só soma (correção/estorno em insumos.html).
  - Produto acabado: mesma conta do fechamento.html (EI + produção − análise(10/20 kg/imperm.) − reprovado − carregado − diferença); diferença (+ = faltou) ou estoque contado → grava pa_ajustes motivo 'diferenca' (substitui a do dia). Convenção: pa_ajustes.diferenca = valor da coluna DIFERENÇA da planilha (positivo = sai do estoque).
  - Felisbina: itens categoria≠insumo; carregamento sugerido pelas cargas do dia (produto "… (Felisbina)"); felis_lancar(p_data,p_itens,p_usuario); diferença + = faltou (grava −).
  - Fechar: checklist + abre fechamento.html?dia=D (fechamento.html agora aceita ?dia=).
- Fichas técnicas Topdry (felis_ficha) = planilha: 2 sachês por caixa (BR p/ Baldrame/Rodapé, BLP p/ Laje/Piscina/Banheiro), material A/C/B 1 por caixa (Banheiro ganhou SACHE BLP e MATERIAL (B)).

## Totem de Produção — totem-producao.html (24/11/2026)
- **PRÉVIA — não publicada.** Heliton ainda não decidiu se vai usar; o arquivo NÃO está no GitHub nem no menu (js/utils.js) de propósito. Não subir/sugerir subir sem ele pedir.
- Tela de tablet/celular na linha, mesmo visual da Central de rótulos (totem.html): uma pergunta por tela, botões grandes, teclado numérico próprio, sem digitar texto. Precisa de login do ERP (sessão Supabase) uma vez, igual ao totem de rótulos. Menu (quando for publicado): Produção → Totem de Produção (`totem_producao`).
- Fluxo: linha → turno (sugere o que acabou por último ou acaba em 1 h; mostra hoje/ontem) → encarregado (escala) → produto (mais usados na linha nos últimos 30 dias primeiro) → horímetro inicial (já vem do último H.F; corrige vírgula; L3 < horímetro−5000 = elevador) → final (avisa fim<início e >12 h) → quantidade (Longa Vida: conchas × 2.940 kg) → rasgados (+/−) → outro produto? → desligou na refeição → PARADAS → lenha (berços ½ em ½) → resumo → enviar.
- Paradas: mostra o tempo parado já calculado (mesmas regras do Lançamento do Dia) e "falta explicar"; 1 toque "O resto foi partida da fábrica" (manhã/madrugada) / "desligamento" (noite); motivos com ícone (só os que existem em motivos_parada) entram com o tempo que falta, ajusta em −/+ 10 min e, se souber, a hora de início (botões de hora e :00/:15/:30/:45). Horário gravado: partida no começo do turno, desligamento no fim, os demais onde informou ou logo após a partida (obs 'horário aproximado (totem)').
- Grava `lancamento_dia` status 'rascunho', dados.origem='totem' (+ enviado_em/enviado_por); o escritório confere e lança no Lançamento do Dia (lá aparece "· 📟 totem"). Turno já 'pronto'/'lancado' fica bloqueado no totem; rascunho do próprio totem reabre no resumo para corrigir.

### portaria.html — 🕑 Histórico da passagem + fila (25/11/2026) — só SADM
- Botão **🕑 Histórico** (`histBtn(v)`, só aparece se `getUser().perfil==='SADM'`) na fila, no carregando e na aba 📋 Histórico. Porteiros não veem. Nada mais mudou nos cards.
- `abrirHistPassagem(id)` → `hpMontar(id)`: janela `#m-hist` com a linha do tempo da passagem e o painel "Na fila". Montado só do que já existe (sem tabela nova): `portaria` (caminhões que estiveram junto: chegaram até ele sair da fila, até 7 dias antes), `auditoria` modulo PORTARIA por placa (ordem vinculada, voltou para a fila, devolvida ao carregamento, carga mudada, saída desfeita, editado, hora em que a chegada foi registrada), `portaria_chamados`, `carregamentos` (carga conferida + assinatura), `anotacoes`.
- Regras: "na frente" = chegou antes (mesma hora → created_at) e ainda não começou a carregar; depois que ele tem ordem, conta só os da frente COM ordem (sem ordem não conta na vez — igual `proximo()`). Hora da ordem de cada caminhão = log "Ordem X vinculada a PLACA" ou a chegada (se chegou com ordem / sem log). "Passou na frente de" = da frente, com ordem, que não tinham começado quando ele iniciou (mostra a última anotação deles). "Passaram na frente dele" = chegaram depois e iniciaram antes dele.
- Aviso quando a hora de chegada digitada difere >10 min da hora do registro no sistema.
- Passagem ainda na portaria: evento final "⏱ Agora" (posição atual em `fila()`, PRÓXIMO via `proximo()`, quem está na frente agora / carregando há X) + chip no topo. Data aparece sempre que o dia muda.
- Depois que sai: 🕑 na aba 📋 Histórico e "🕑 Histórico e fila" no rodapé da ficha da saída. Na fila, 🕑 e 🗑️ ficam na 2ª linha à direita (cols 2 e 3 do grid de ações).

- (25/11, migração 199) Perfil **PRE** (Porteiro + edição Caulim e Grafitoso) = cópia do PRT com `portaria.abas.minerio.edit=true` (`miPodeCorr`). Wagner Rafael (wagner.portaria) passou de PRT para PRE. Mudança no PRT não vai sozinha para o PRE.
- (25/11) portaria.html minério: viagem que JÁ ESTÁ NA NOTA ganhou ✏️ (`miEditarNome`/`miSalvarNome`, quem tem `minerio.edit`) que corrige só placa e motorista; data, material, tara, bruto e líquido ficam travados (total da nota não muda). Viagem sem nota continua com o ✏️ completo (`miEditar`).
- (25/11) portaria.html minério: no ✏️ de viagem com nota a placa busca nos caminhões cadastrados (`miPlacaSug('mi-n')`, mesma lista da entrada) e preenche/oferece os motoristas da placa (`miNPlacaEscolhe`, `miNMotChips`).
- (25/11) fechamento-grafitoso.html › Fechamentos feitos: sem scroll lateral (tabela `.fg-feitos` quebra linha; ações em `.acs`); NOTA LANÇADA tem **👁 Ver nota** (e o "📎 NF" da coluna) que abre o arquivo em modal na mesma tela (`abrirArqNota` → storage.download → blob em iframe/img, ⬇ Baixar); "🧾 Dados" corrige número/data/valor.

### Portal do representante — 📣 Recado da fábrica + 🚛 No pátio + 📂 Pasta do pedido (25/11/2026)
- **Recado** (migração 200): `programacao_cargas.recado jsonb {mot,ic,motivo,txt,em,por}`. programacao-cargas.html: botão **📣 Avisar rep.** no card (`abrirRecado` → motivos `REC_MOT` + mensagem + prévia; `recSalvar`/`recTirar`), faixa amarela no card. Só informação: o pedido continua no dia. No portal: "📣 RECADO DA FÁBRICA" na situação, mensagem embaixo do pedido e alerta no topo. Sem botões para o representante.
- **prog-rep v8**: manda `recado` em `meus`, `patio` (passagem da portaria em aberto cujo romaneio — `romaneio_itens.pedido` — tem pedido dele) e `viagem` em cada carregado (`programacao_cargas.portaria.id`) e no pátio: motorista, placa, chegada, `frente` ao chegar, eventos `chegada`/`pos` (cada mudança de quantos na frente, só o número)/`chamado`/`inicio`/`conferida` (carregamentos da ordem)/`saida`, e `agora {frente,carregando}`. "Na frente" = chegou antes, ainda não começou nem saiu, e TEM ordem (sem ordem não conta na vez). Nada de placa/motorista/cliente de outro caminhão.
- representante.html: "🚛 No pátio agora", pasta do pedido (Viagem / NF / Laudos) em gaveta lateral, situação quebra linha (`.st` sem nowrap — "FINANCEIRO · Análise de Aval" não corta).
- (25/11) representante.html › **Carregados** fácil: no computador, abas `.tabs` **📋 Programação | 🚚 Carregados (N · X hoje)** (`_aba`, `.wrap.ab-carr`), KPI "Carregados desde" clicável (`irCarr()`); barra `.cbar` com busca (`_cq`: pedido, cliente, placa, motorista, NF, produto) e filtros período (`_cper` hoje/sem/mes/tudo) e docs (`_cdoc` semnf/semlaudo). Celular continua com o `.seg` de 3 abas + mesma busca/filtros.
- (25/11, migração 202, prog-rep v9) **📑 Relatórios da portaria no portal do representante** — só para conta com `prog_rep_contas.relatorios` (`{dsm,int}`; hoje só o login **marcio** — 275 Marcio Dias Cordeiro). prog-rep devolve `relatorios` na resposta normal (mostra a aba) e atende `{token, rel:{f:'dsm'|'int', ini, fim}}` (máx. 400 dias; conta sem o código = 403): DSM = `dsm_faturamento` (sem CPF) + `dsm_correcoes`; Intercement = `filito_viagens` (sem caminho do PDF, só `tem_pdf`) + `filito_pedidos`; + `empresa_config` para o cabeçalho. representante.html: aba **📑 Relatórios** (`irRel`, `.wrap.ab-rel`, `relBox`), seletor DSM | Intercement, período, lista igual à portaria (`R_REL`, conta em `relCalc` = mesma de portaria-dsm/portaria-filito), Imprimir, PDF (html2pdf) e Excel (.xlsx). Para liberar outro representante: `update prog_rep_contas set relatorios='{dsm,int}' where login='...'`. Na tela do representante não usar a palavra "filito" — é "Intercement".
- (25/11) Certificado (laudo) ao salvar em PDF sai com o nome **"Lote <lote>"**: `certImprimir` (js/certificados.js) põe `document.title='Lote '+lote`; na portaria o visualizador `docNaFrente` troca o título da tela pelo do documento só durante o `print()` (o Chrome usa o título da página de cima) e volta depois (`instPrint`).
- (25/11, migração 201) portaria-filito.html no formato da DSM: abas **🚛 Pátio · 📊 Indicadores · 🧾 Faturamento · 📅 Resumo do mês · 📑 Relatórios · 📚 Histórico (antigas "Viagens") · 👤 Motoristas**. Resumo do mês (`resumoMes`): por dia viagens, NFs, toneladas (balança), valor das notas, acima do limite e previsão de fechamento (dias úteis seg-sex/seg-sáb, feriados), 📲 grupo, Imprimir/PDF (`resumoDoc`), Excel CSV. Relatórios (`REL`, `gerarRel`): tempos por viagem, diário, motorista, placa, transportadora, pedido, hora de chegada, acima do limite, pesagem × NF, notas pendentes, usuários — Imprimir/PDF (`relDocAba`) e Excel CSV (`relCsv`). (25/11) Nomes de porteiro unificados em `filito_viagens` (porteiro, porteiro_tara, porteiro_saida, nf_por): HELTON FHAYNER→Helton Flayner; JEAN ARAUJO / JEAN ARAUO→Jean Victor; Thiago Rodrigues / THIAGO RAMOS / THIAGO FERREIRA / THIAGO→Thiago Ferreira de Ramos; RAFAEL→Wagner Rafael; GUSTAVO / GUSTAVO BATU→Gustavo Santiago (usuário gustavo.portaria). Hoje só existem 5 nomes, todos iguais ao cadastro de usuários. Faturamento = viagens pesadas do período com os dados da nota lidos do PDF (`filito_viagens.nf_valor, nf_emissao, nf_cliente, nf_cliente_cnpj, nf_produto, nf_quantidade, nf_unidade (TL→t), nf_preco_unit, nf_peso_liquido, nf_vencimento, nf_chave, nf_lido_em`); KPIs (notas, valor, t na NF, preço médio/t, líquido balança, falta nota), filtro com/sem nota, busca, Imprimir/PDF (`relFat`) e Excel (`csvFat`). Leitor `fiscalDanfe(texto)` (DANFE de JOSE REINALDO MARTINS FONTES JR → INTERCEMENT); `fisDaViagem` escolhe a página pelo nº (chave) ou placa; grava ao subir PDF (`salvarNF`, `salvarLote`) e lê em segundo plano as notas com PDF e `nf_lido_em` nulo ao abrir a aba (`lerFiscaisPendentes`, quem pode criar/editar). As 192 notas antigas foram lidas de uma vez em 25/11 (função temporária `tmp-amostra-nf`, desativada). Cancelar chegada/entrada: diálogo "Voltar / 🗑️ Sim, cancelar" (antes os dois botões diziam "Cancelar").

### 🚧 Carga fora da fábrica (26/11/2026, migração 203)
- Caso real: NRZ2I41 saiu em 24/11 com a ordem 028576 (20 plt Liga Concentrado 10kg) e quebrou; ISV2A39 recoletou com a ordem **028576-2** (carga nova do estoque).
- Tabela `cargas_fora` (status aberta/voltou/outros_pedidos/perda, pallets e produtos do caminhão parado, ordem de recoleta). RPCs `carga_fora_abrir(portaria_id, motivo, obs, usuario)` — cria romaneio `<nº>-2` (origem 'recoleta', status recebido, mesmos romaneio_itens) e anota — e `carga_fora_resolver(id, tipo, obs, pedidos[], usuario)`: **voltou** = producao_pallets voltam a `estoque_status='estoque'` + `pa_ajustes` motivo **retorno_carga** (soma de volta); **outros_pedidos** = programacao_cargas desses pedidos carregado (origem 'carga_fora') — no modal, "📄 Ler da ordem (PDF ou foto)" (`cfLerOrdem`, usa `lerOrdemDeTexto`) preenche os pedidos e guarda o arquivo em `resolucao_arquivo` (storage documentos/portaria/cargas_fora/) + `resolucao_ordem`; **perda** = só registra (`fora_estoque_motivo`).
- portaria.html (SADM/ADM): 🚧 na linha do Histórico (finalizado) e "🚧 Caminhão quebrou" na ficha; faixa amarela no topo da fila enquanto aberta, com ✔ Resolver. fechamento.html: folha "🚧 CARGA FORA DA FÁBRICA" (impressa) + aviso; `retorno_carga` entra no cálculo (carregamento do dia negativo). lancamento-dia.html: aviso na etapa de produto acabado + `retorno_carga` no cálculo.
- (26/11) carregamento.html `linhasRomaneio`: a conta do pallet por pedido ("N plt" valendo para o pedido, pallet misto) só usa linhas de SACO (`/\d\s*kg/`, não bag). Antes o Vedamassa 18L/3,6L do mesmo pedido herdava o pallet da Liga (209/201) e 1 "sem QR" virava 209 un — carga 028606 de 25/11 corrigida no banco (3,6L A01N3L 8, 18L A01N3L 10, 18L A01N3Q 6).

## Faturado × Carregado — faturado-carregado.html (24/12/2026, migração 221)
Confere o FATURADO (Protheus) com o CARREGADO (ERP). Só leitura do resto do ERP: não mexe em estoque, ordem, NF nem portaria.
- **Faturado** = planilha "RELATÓRIO FATURAMENTO" do portal (vem de quem tem acesso) → botão ⬆ Importar → `fat_nf_itens` (upsert pela `chave` = texto da coluna NF, ex.: `000085347 - 03/01`). Última linha (total) ignorada. Cada importação grava `fat_importacoes`.
- **NF cancelada** = linha que estava no sistema no período da planilha e não veio na planilha nova → `ativo=false`, `cancelada_em`. Por isso a planilha precisa ser o relatório COMPLETO do período (o import avisa).
- **Bonificação/transferência** (pedido B…/C…) → `ped_base` = pedido A… do mesmo CNPJ em até 5 dias. TES 512 fica fora.
- **De-para** `fat_depara` (nome Protheus → produto ERP + `conv`: un, t_bag, t_bag1250, t_sc25/t_sc20 (≤60 = toneladas), t = granel DSM). Produto sem de-para aparece com ⚠ e um aviso "Ligar produtos" — liga uma vez, fica salvo.
- **Carregado** = ordens que saíram na portaria no mês (romaneios/romaneio_itens + bipagem `carregamentos.itens` + `portaria_nfs`); pedido faturado fora dessas ordens é procurado em `romaneio_itens` (ordem de amostra = amostra). Granel = `dsm_caminhoes` pelo número da NF.
- **Ocorrências** `fat_ocorrencias` (único ordem+pedido+produto; ordem '' = faturado sem ordem): ação, responsável, prazo, histórico com nome real. Fecha sozinha (🤖, `auto=true`) quando a importação seguinte mostra que bate.
- **Organização Felisbina** (famílias + ordem por arrastar) salva em `fat_org` para todos.
- CSS todo dentro de `.fc` (não vaza para o ERP). Modal sempre na frente (regra nº 9).

## ⛔ REGRA DE OURO — Carga = Ordem (26/11/2026)
**Sempre é carregado o que está na ordem.** Carregamento e Portaria têm que bater com a ordem **pedido a pedido, produto a produto**. Nunca deixar passar a mais.
- Casos que geraram a regra: 028570 (A01N0R Liga 10kg 200 → 360 na carga), 028589 (A01MYE 400 → 540; A01MYI c/ impermeabilizante 50 → 200 sem QR), 028607 (sem QR 600 → 400). Corrigidos no banco para a ordem (itens `sacos`/`sacos_extra` + `portaria.peso_esperado`); o que passou volta ao estoque pela conta da carga.
- **carregamento.html** (travas — não remover):
  - `linhaCompleta(l)`: produto já completo **recusa** pallet (pátio: só "NÃO CARREGAR", sem "carregar mesmo assim"; computador: `fb` de erro).
  - `patioIncluir` / `limitarAOrdem(l,id)`: o **último pallet leva só o que falta** — `_extra` negativo "Último pallet — vai só N sc (o que falta da ordem), X ficam no estoque". Vale para todo produto em saco (antes só pallet misto).
  - (28/11) **Sem QR também:** `semQrAdd` não trava mais quando o pallet passa do que falta (028632: faltavam 77, pallet de 91) — lança só o que falta, obs "Último pallet — vai só N sc…, X voltam ao estoque". Só trava se o pedido já está completo.
  - (28/11) **Operador NUNCA fica travado** (equipe simples): `ajustarAOrdem()` roda antes de salvar e tira sozinho o que passou (do último sem QR, senão do último pallet via `limitarAOrdem`). Pedido já completo no sem QR mostra "✅ PEDIDO COMPLETO", não erro. Mensagens de pátio: curtas, sem conta para o operador fazer.
  - (30/11) **Reabrir carga salva/rascunho não pode perder o −N do pallet** (028640: ordem de 70/pallet, estoque 77): ao recarregar só voltava o extra positivo, os 77 contavam cheios e dava "PRODUTO COMPLETO" com 26 de 28 pallets. Agora volta `sacos_extra` ≠ 0 e, depois do rascunho, pallet bipado sem extra e maior que o do caminhão recebe o −N.
  - (30/11) **REGRA DO HELITON: o operador bipou, o sistema reconhece — nada trava.** Ordem pede X pallets e ainda falta pallet → o pallet bipado entra (mesmo que a conta de sacos já feche; os sacos acertam no TERMINEI). Pallet aberto (doou sacos) bipado de novo com pallet faltando → vai no caminhão e deixa de ser o aberto (a retirada é desfeita ao salvar). Só avisa "PEDIDO COMPLETO" quando não falta pallet nenhum.
  - (30/11) **PÁTIO — o que PODE parar o operador (só isto):** produto errado para a ordem; pallet reprovado / esperando diretoria / já carregado em outro caminhão; em análise (Bag e 25 kg: ENCARREGADO LIBERA); QR não lido/pallet não achado (bipar de novo ou DIGITAR); TERMINEI com MENOS pallets que a ordem (bipa ou lança SEM QR). **Todo o resto o sistema resolve sozinho, sem perguntar quantidade:** pallet sem quantidade no sistema assume o pallet da ordem; sem QR maior que o que falta vai só o que falta; carga acima da ordem é cortada no último pallet (`ajustarAOrdem`); sacos a mais de pallet menor saem do pallet aberto/mais antigo (`doacaoAutomatica`); Felisbina sem resposta = carregado o que está na ordem. Qualquer trava nova no pátio só com pedido do Heliton.
  - (30/11) **portaria.html não trava a saída por "carga maior que a ordem"** (carga = ordem sempre; o Carregamento já corta). Só para se faltar o peso bruto ou bruto < tara. Diferença carga × ordem aparece só como aviso na ficha e no Fechamento do dia.
  - `semQrAdd`: sem QR não passa do que falta.
  - `excedentesSaco()`: salvar / TERMINEI / `gravarCarregamento` **bloqueiam** se algum produto em saco > ordem ("⛔ PASSOU DA ORDEM"). Granel fica de fora (balança nunca fecha — só aviso).
  - Carga a MENOS continua permitida só com motivo (`motivo_menos`, ex.: motorista quis levar menos — bags 028512/513/535/585/587).
- **portaria.html**:
  - `cargaDaOrdem` devolve `faltas` e **`sobras`**; `confirmarSaida` **bloqueia a saída** com sobra ("⛔ Carga maior que a ordem — volte para o Carregamento").
  - Ficha → Conferência: "Pedido × carregado: igual à ordem" (mostra faltou / a mais).
  - Fechamento do dia: cada linha tem `diverg` (ordem × carga por produto em saco, sem Felisbina); faixa vermelha no topo + "⚠ Carga ≠ ordem" na linha.
  - Felisbina não é bipada: entra no fechamento pela ordem (`felDaOrdem`) — não é divergência.
- **Balança:** `peso_esperado` = carga × `produtos.peso_unidade_kg` + o que está na ordem sem bipar. Item sem peso no cadastro (TopDry, Liga 50g, Chapistec, Vedamassa da Felisbina) **não entra** → balança dá a mais (028570 +1,7 t, 028589 +2,9 t). Solução: cadastrar o peso desses produtos.
- **Tara errada** dá diferença grande: 028554 NIG3H27 (Truck) tara 13,62 t em 21/11 × 9,02 t em 17/11 → produto 14,9 t × 20,0 esperado; com 9,02 dá −519 kg (normal). A carga estava certa. Pendente (se Heliton pedir): aviso quando a tara fugir > 1 t da última tara da mesma placa; corrigir a tara da 028554 pelo ticket.
- **Auditoria** (rodar quando perguntarem "está batendo?"): `romaneio_itens` (numero, pedido, `coalesce(produto_erp,produto)`, soma quantidade) FULL JOIN `carregamentos.itens` (ordem_numero, pedido, produto, soma sacos/ton, sem `doador`) das ordens com `portaria.status='finalizado'`; listar onde difere. Em 26/11 (desde 01/11) só sobraram bags a menos com motivo e Felisbina pela ordem.

- 03/12/2026 lenha.html · Fechamentos feitos: botão "📄 PDF / Imprimir" abre modal (Mês / Período / Dia / Tudo + situação + fornecedor) e gera a RELAÇÃO DOS FECHAMENTOS em PDF (A4 deitado): Nº, fornecedor, período das cargas, fechado em, cargas, m³, preço, valor, situação, nota + resumo por fornecedor (valor a lançar). Busca direto no banco (não depende dos 300 carregados). Critério de data: período de cargas do fechamento cruza as datas escolhidas.

- 03/12/2026 📦 AMOSTRA na portaria (migração 204): botão "📦 Registrar amostra" (ao lado de Registrar chegada) → escolhe ordem esperando caminhão (Correios primeiro) ou "📄 Anexar o PDF da ordem" (_modoAmostra: conferência mostra "📦 Salvar e registrar amostra"); ordem esperando também tem "📦 É amostra — registrar". Modal por cliente: PDF da NF OBRIGATÓRIO (lê chave → número; avisa pedido diferente) → "✔ Despachar amostra": insere portaria_nfs (portaria_id NULL, obs AMOSTRA) e romaneios amostra=true/amostra_em/amostra_por/status finalizado. Gatilho tg_prog_romaneio_amostra marca os pedidos CARREGADO na Programação (origem `amostra`, portaria jsonb {amostra,ordem,saida,nfs}); desfazer (↩ no modal da ordem) volta tudo e tira as NFs. Sem fila, balança, carregamento, laudo nem estoque (amostra sai do laboratório). situacaoOrdem → `amostra` (badge roxo, filtro "📦 Amostras despachadas"). Fila: "📦 Amostras despachadas hoje". Fechamento: KPI + tabela "📦 Amostras despachadas" (fora dos caminhões/toneladas; também no PDF). Portal do rep: origem amostra = "📦 amostra enviada"; NF aparece pelo pedido.
- 04/12/2026 Extensão Salescode v1.3.1 (docs/integracoes): Salescode mudou para https://www.salescode.com.br — manifest casa com e sem www (matches + host_permissions); fundo.js abre www e procura a aba nos dois endereços.
- 05/12/2026 Caulim e Grafitoso: excluir viagem / cancelar entrada usa checkPermTab(portaria,minerio,delete) (miPodeExc); perfis PRT e PRE com minerio.delete=true (só nesta aba). Viagem já na nota continua sem excluir.
- 05/12/2026 Lançamento planilha DEZ (03/12 manhã → 05/12 madrugada): 17 OPs (pl/gend3.py; provisórias L3 B02 03/12, L3 25kg/B02 04/12 e LV 03-04/12 absorvidas); RAFAEL = Rafael Gonçalves de Almeida; LV 02/12 noite ht 3,11→6,91; diferença PA POR DIA (Liga 03/12 473, Bag B01 04/12 9); Felisbina: Sikal 1L 612 prod 03/12, Liga AD 1L 156 prod/30 carreg 04/12, Chapistec 3,6L 4 e 18L 3 carreg 03/12, Veda Massa -160 e Chapistec 3,6L -1 diferença — saldo = col N; compilados Felisbina batidos; insumos 26×5 dias = CDI EST (ld3c, motivo Planilha diária); pallet parcial EMI 03/12 P056=170 e 05/12 P012=140; horímetros L3 78533,2 / Emitec 16859,78 / LV 27876.
- 05/12/2026 js/balanca.js: LIBERA inclui PRT e PRE — porteiros digitam tara/bruto à mão (portaria, portaria-filito, portaria-dsm); o "⚖️ Usar peso da balança" continua.
- 07/12/2026 Lançamento planilha DEZ (05/12 manhã → 07/12 madrugada; 06/12 domingo sem produção): 8 OPs (pl/gend4.py; provisórias L3 25kg e LV 05/12 absorvidas); perda Emitec 05/12 32, L3 25kg 56; diferença PA Liga 05/12 135, Bag B01 05/12 2; Felisbina 05/12: Sikalmax 50g 400, Sikal 1L 60, Sikal 5L 20, Chapistec 3,6L 1 e 18L 4, Topdry Laje/Piscina/Baldrame 1 carregados + Liga AD 1L 6 carreg (acerto 04/12) — saldo = col N; insumos 26×7 dias = CDI; pallets parciais EMI 05/12 P035=50, 07/12 P011=140; horímetros L3 78548,5 / Emitec 16868,39 / LV 27888,09. Obs.: carregamento ERP 05/12 tem SIKAL 1L 84 (planilha 60).
- 07/12/2026 portaria: link do rodapé do PDF (https://salescode.com.br/entrega/viewv2/…) aparecia como item "sem cadastro" na conferência da ordem — lerOrdemDeTexto agora filtra ehLixoDaOrdem (URL, www., salescode.com, data/hora, página) já na leitura, e itensConferidos também.
- 08/12/2026 Portal do representante: recado da portaria aparece no card "🚛 No pátio agora" (📝 Portaria · nome hora: texto). prog-rep v11 manda viagem.notas = portaria.observacao (chegada) + portaria.anotacoes {txt,por,em}; representante.html desenha abaixo do card.
- 08/12/2026 Lançamento planilha DEZ (07/12 manhã → 08/12 madrugada): 7 OPs (pl/gend5.py; provisórias L3 25kg e LV 07/12 absorvidas); perda Emitec 07/12 6, L3 25kg 13; diferença PA Liga c/ Imperm. 07/12 4; Felisbina 07/12 carregados (Liga Original 50g 100, Sikal 1L 24, Sikal 5L 12, Chapistec 3,6L 10, Chapistec 1,8L 20, Veda Massa 20, Topdry Baldrame 20) — saldo = col N; martelo +40 em 07/12; insumos 26×8 dias = CDI; pallets parciais EMI 07/12 P055=170, L03 07/12 P036=61; horímetros L3 78563,72 / Emitec 16880,81 / LV 27897,25.
- 08/12/2026 programacao-cargas: CAULIM ENSACADO 20 KG (ex.: A01N4K Coroaves, 40,32 t, 11/12, Linha 3) virou card no quadro — itCard = Bag | 25kg | (grupo caulim com família). Liga Original / GeoPlus 20 kg continuam em "Outros produtos". O que produzir já mostrava.
- 08/12/2026 portaria: romaneio de saída (impresso) mostra só TARA, BRUTO, LÍQUIDO (BALANÇA) e DIFERENÇA (verde/vermelho, aviso se fora de ±TOL_KG) — tirados PALLETS, LÍQUIDO PRODUTO e a linha "Produto pelo carregamento" para não confundir. A diferença continua a mesma conta (líquido − pallets × peso − esperado pelo carregamento).
- 09/12/2026 Lançamento planilha DEZ (08/12 manhã → 09/12 madrugada): 7 OPs (pl/gend6.py; provisórias L3 25kg e LV 08/12 absorvidas); perda Emitec 08/12 6, L3 25kg 100; diferença PA Bag Branco 02 08/12 13; Felisbina 08/12 carregados Liga Original 50g 200, Chapistec 3,6L 4 e 18L 3 — saldo = col N; Lata/Tampa Imper Pro 18L consumo 48 (compilado); insumos 26×10 dias = CDI (Aditivo concentrado: entrada 1.125 em 08/12 e outra 1.125 com data 10/12 na planilha — lançada assim); pallet parcial EMI 08/12 P042=160; L3 08/12 noite: 18 bags na planilha, só 15 rótulos impressos; horímetros L3 78576,83 / Emitec 16892,17 / LV 27912,65.
- 09/12/2026 Correções: L3 08/12 noite (OP-LIN-20261208-6089) = 15 bags pelo QR (planilha 18) — consumo de bag do dia mantido = planilha (38); entrada de Aditivo concentrado 1.125 de 10/12 era erro de digitação → removida.
- 09/12/2026 custo-precificacao — ETAPA 1 (correções do realizado): (a) Planejado × Realizado lê insumos_movimentos tipo consumo|perda de QUALQUER origem (antes só origem=OP) — stretch (só entra pela planilha diária) aparecia R$ 0; acerto/perda MANUAL pega a linha do fim do obs ("… — Linha 3") e vai para os buckets em que o mesmo insumo saiu por OP na mesma linha (acerto −X/perda +X de saco se anulam; pallet −27 entra). (b) Lançamento sem custo_unitario → média ponderada das baixas por OP do mês → custo do cadastro → (direto) preço do item do plano (MP Caulim Branco 02 / Brasil Minas estavam R$ 0); a obs da linha diz qual régua usou. (c) Martelo/eixo/grelha/gaveta baixados pela planilha não viram "órfãos" (realizado deles é desgaste.html). (d) Removidas definições mortas duplicadas (calcularQuantidadeDireto 2ª, showTab ×2, renderConteudo ×2, criarNovo/abrirPlanejamentoLanding 1ª, imprimirAbaAtual 1ª) — vale a última, comportamento igual. Teste sintético (Playwright, dados mockados): stretch 3 rolos × 18,20 = 54,60 por linha; MP sem custo 33 t × 32,80 do plano; sacos inalterados.
- 09/12/2026 custo-precificacao — ETAPA 2 (capacidade realizada): aba Capacidade ganhou card "📋 Capacidade realizada" (linha × turno, das OPs do mês: Dias, Jornada = horário do cadastro de turnos − refeição × dias com OP, H.T, H.P, Apontado = HT+HP, Efic. real = HT ÷ Apontado vs ⚡ do plano, Ocupação, HORA EXTRA = apontado além da jornada por linha×turno×dia — dia sem expediente no cadastro conta inteiro —, Ociosa) com lista dos dias de hora extra; e cada cartão de turno mostra o mesmo resumo realizado. showTab('config') também carrega o realizado. Funções: _jornadaDiaH, _realCapacidade, renderCapacidadeRealizada, renderRealSecao.
- 09/12/2026 custo-precificacao: a "Capacidade realizada" SAIU da aba Capacidade (é aba de planejamento) e virou a seção "⏱️ Capacidade — programado × realizado" do Planejado × Realizado, abaixo de "Produção por linha de custo"; segue o botão da linha escolhida (Total/linha). Colunas novas: H. extra prog. (⏰ H.Extra/dia do plano × dias com OP) ao lado da H. extra real (vermelha só se passar da programada); selo "fora do plano" para turno que rodou mas não está no planejamento. renderRealSecao removida; showTab('config') não busca mais o realizado.
- 09/12/2026 custo-precificacao (capacidade programado × realizado) — conferido com o banco (01–09/12, SQL igual à regra da tela): jornada por dia vem do cadastro de turnos (Manhã/Noite 7,33 h; Madrugada 6,33 h por causa dos 120 min de refeição). Ajustes: (1) dia de trabalho do calendário do plano, até o último dia com OP, em que o turno do plano não apontou nada entra como "parado" (jornada inteira ociosa; contador "+N parado(s)" na coluna Dias) — antes linha parada o dia todo sumia; (2) diferença < 0,01 h/dia é arredondamento do apontamento (7,33 × 7h20) e não vira hora extra nem ociosa (aparecia 0,02 h de ociosa em todo turno). 205_estoque_lotes_fifo.sql rodado pelo usuário no SQL Editor (etapa 3, ainda sem teste).
- 09/12/2026 custo-precificacao: ⏱️ Capacidade (Planejado × Realizado) — toda linha da tabela é clicável (turno, total da linha, total da fábrica) e abre modal "dia a dia": KPIs (dias com OP/parados, jornada, H.T, H.P, efic. real × plano, ocupação, hora extra real × programada, ociosa), tabela por dia (situação produziu/PARADO/sem expediente, horas, extra, ociosa e cada OP com encarregado, produtos/sacos e paradas_op com horário, motivo, duração e obs), "Paradas por motivo" (vezes, horas, % — confere com o H.P) e "Como foi calculado" (horário do turno do cadastro − refeição). Esc fecha. producao agora também traz encarregado e paradas_op. Corte dos dias "parados" passou a ser POR TURNO (último dia apontado naquele turno em qualquer linha) — a madrugada de D+1 fecha o dia D, então a manhã de hoje (ainda sem planilha) não aparece mais como parada.
- 09/12/2026 custo-precificacao: modal da ⏱️ Capacidade virou NAVEGAÇÃO EM CAMADAS (state._capNav = pilha; trilha clicável + "← Voltar"; Esc fecha). Telas: RECORTE (linha·turno / linha / fábrica) = KPIs + gráfico de barras por dia (HT/HP empilhado, linha da jornada, extra; clique na barra abre o dia) + dia a dia + paradas por motivo + produção (t, pallets, perda, t por hora trabalhada) + encarregados (efic., t/h) + insumos baixados pelas OPs (baixado × ficha técnica × R$, R$/t) + lista de OPs + como foi calculado. DIA = linha do tempo do turno (SVG: horário do cadastro, paradas_op no horário apontado) + paradas, produção, insumos e OPs do dia + aviso de turno parado. OP = encarregado, H.T/H.P/jornada, laudo, lote MP, análise/reprovados, obs, linha do tempo, itens (lote, validade, pallets qtd×cap, sobra, perda, horímetro hi→hf, H.T do item), paradas e insumos da OP. MOTIVO = todas as ocorrências (por linha·turno e por dia da semana) com link "em todas as linhas". ENCARREGADO = KPIs comparados ao recorte, paradas, produção e OPs. producao do realizado traz também sacos_analise, sacos_reprovados, motivo_reprovacao, laudo_numero, lote_mp, obs. Funções _cap*; capIr/capVoltar.
- 09/12/2026 custo-precificacao (⏱️ Capacidade): cada linha de produção tem cor própria na tabela (cabeçalho tingido em maiúsculas com nº de turnos, borda colorida de 6px à esquerda de todas as linhas dela, total da linha tingido); total da fábrica em navy/lime. Coluna "t" virou "Toneladas" em todas as tabelas do modal. Botão "⬅ Voltar" do modal maior, navy/lime, com dica de para onde volta.
- 09/12/2026 custo-precificacao: textos sem abreviação de tonelada — "t", "ton", "R$ por t", "/ton", "Custo/t", "(t)", "t por hora trab." viraram "toneladas", "R$ por tonelada", "/tonelada", "Custo/tonelada", "(toneladas)", "Toneladas por hora trabalhada" em todo o módulo (só textos de tela; cálculo igual).
- 09/12/2026 ETAPA 3 — 205_estoque_lotes_fifo.sql rodado e TESTADO (8 cenários num DO que termina em raise → nada gravado): baixa em 2 lotes, refazer origem (idempotente), sem saldo → "sem lote" com último custo, lote novo absorve o sem lote, fechamento muda custo e a view recalcula, devolução, estorno, saldo = inicial − consumos. Tudo ok.
- 09/12/2026 ETAPA 4 (lenha piloto) — sql/migrations/206_lenha_fifo.sql: FIFO da lenha começa em 01/12/2026; lote saldo_inicial 30/11 = 1.845,696 m³ × R$ 140,00 (informado, definitivo). Triggers: lenha_recebimentos (ativo, data ≥ 01/12) → lote (provisório = preço do cadastro do fornecedor → senão último fechamento do fornecedor; definitivo = preço do fechamento + NF); lenha_fechamentos alterado → recalcula os lotes dele; recebimento cancelado/apagado → estoque_lote_remover (rebaixa os consumos); insumos_movimentos de LENHA (data ≥ 01/12; consumo/perda/saída baixa; ajuste/entrada manual volta; entrada origem LENHA não conta) → estoque_baixar_fifo com linha da OP ou do fim do obs, custo_item 'lenha'. Carga inicial no fim da migration. custo-precificacao: carregarRealizado lê vw_custo_realizado (opcional) e o compartilhado cujo item.id = custo_item (lenha) usa o FIFO por lote, com obs "x m³ × R$ (saldo inicial/lote dd/mm fornecedor 🟢/🟡)" e quanto está provisório.
- 09/12/2026 ETAPA 5 — custo-precificacao: modal "de onde vem" no Planejado × Realizado. Nome de cada insumo (diretos e compartilhados) é clicável 🔍 e abre na mesma navegação em camadas da capacidade (state._capNav, tipos 'insumo' e 'lote'): KPIs planejado/ajustado/realizado/desvio + origem (automático/sem fonte/manual); "O desvio, separado" = volume (plano ajustado − plano) + consumo ((qtd real − qtd ajustada) × preço do plano) + preço ((R$/un real − preço do plano) × qtd real) [+ diferença de base quando o ajustado vem da ficha técnica]; aviso "fora do plano" quando o plano é zero; realizado por dia (barras); "De onde vem": diretos/consumo = cada baixa (dia, OP clicável → tela da OP, acerto/perda da planilha, linha, produto, qtd e fatia do rateio, ficha técnica, R$/un com selo média/cadastro/preço do plano, valor); FIFO (lenha) = lotes consumidos (saldo inicial/lote dd/mm fornecedor doc, 🟢/🟡, fonte do custo) + cada baixa, lote clicável → tela do lote (custo, status, fonte, fornecedor, documento, qtd inicial e saldo buscados de estoque_lotes sob demanda, baixas do mês); desgaste = cada jogo (montado/retirado, peso entrada/saída, kg, peças equivalentes, valor, na máquina não entra); diesel = cada abastecimento (veículo, placa, litros) e a fatia da linha; frete = toneladas × R$/tonelada por linha; sem fonte = explicação. "Por linha" (no total, clicável) e "Como o planejado foi calculado". _realCompartDoItem/_realConsolidar passam a devolver tipoLanc + lancs; diesel traz data/veículo/placa; desgaste traz datas e peso final.
- 09/12/2026 custo-precificacao (P×R, ajustes pedidos): (1) a LINHA inteira do insumo abre o modal "de onde vem" (sem lupa; os campos de ajuste manual não disparam o clique); linhas da ⏱️ Capacidade também sem lupa. (2) Unidade que se conta (un, sc, pç, rolo, bag, pallet…) aparece sem casas decimais (_decUn/_fmtQ) nas tabelas, no modal e nas observações. (3) O par fora da OP "consumo −X / perda +X" (mesmo insumo, dia e linha) é só reclassificação da perda que a OP já separa — sai do realizado aos pares (soma zero), então EMBALAGEM 10 Kg não mostra mais as perdas; a perda continua no item "— perda" pela perda_embalagem da OP. (4) Nenhum texto da tela fala "planilha diária": lançamento sem OP aparece como "Consumo do dia", "Perda" ou "Ajuste de estoque" (sem OP).
- 09/12/2026 custo-precificacao: insumo DIRETO (embalagem, pallet, MP, aditivo) no realizado = SÓ as baixas das OPs. Lançamento sem OP desses insumos (acerto de estoque do fechamento do dia, ex.: pallet −1,948 / −3,771…, big bag +3 em 08/12) fica fora do custo e não vira "órfão". Compartilhados que só existem sem OP (stretch, lenha) continuam lendo tudo. Dez/2026: pallets voltam a contar os inteiros das OPs (≈ +27 un) e o +3 big bag de 08/12 sai.
- 09/12/2026 ETAPA 6 (parte 1) — Entrada por NF. sql/migrations/207_entrada_nf.sql: nf_entradas (cabeçalho), nf_entrada_itens (item com destino estoque|aplicado, natureza, centro de custo, linha, custo_item), nf_item_alocacoes (item → pedido/solicitação/recebimento), custo_mapa_centro (prefixo do código do centro → linha: 101020 Linha 2, 101030 Linha 3, 102010 Emitec, 103010 Longa Vida — confirmado), custo_mapa_natureza (natureza → item do plano: manutfab, manutelet, manutmaq, maqequip, matconsumo, martelo, filtromanga, epi, lenha, diesel, refeicao, energia, adm_geral), funções custo_linha_do_centro / custo_item_da_natureza e view vw_custo_nf (itens APLICADOS DIRETO, custo na data da nota). solicitacoes.html (aba Recebimentos, quem lança é o almoxarifado): botão "🧾 Entrada por NF" — fornecedor, nº, série, emissão, chegada, frete/desconto (rateados nos itens); cada item da nota mostra os pedidos com saldo e as solicitações aprovadas sem pedido do MESMO item (fornecedor da nota e mais antigo primeiro) e já distribui a quantidade; sobra = avulso, exige natureza + centro de custo; destino 📦 estoque (custo na saída) ou 🔧 aplicado direto (custo na nota; EPI sempre estoque; padrão = estoque se o item tem estoque mínimo). Ao lançar: grava a nota e os itens (1 linha por destino/pedido, com a natureza e o centro da solicitação), cria o pedido da solicitação sem pedido (e encerra a cotação), 1 compras_recebimentos por pedido com a NF, baixa qtd_recebida/status do pedido e da solicitação, credita estoque só do que fica no estoque (almoxarifado_movimentos agora leva nota_fiscal, natureza, centro de custo e fornecedor). custo-precificacao: lê vw_custo_nf; item do plano SEM FONTE com nota aplicada da natureza dele passa a ter realizado automático (linha do centro de custo; sem linha → rateado pela tonelagem), com tela de notas no modal "de onde vem". Teste com Playwright (dados mockados): NF de 10 un distribuída em pedido 100 (3), pedido 101 (3), solicitação 12 sem pedido (2, pedido criado) e 2 avulsas; frete rateado (×1,0667).
- 09/12/2026 ETAPA 6 (parte 2) — nota anexada e Entradas ao lado do consumo. sql/migrations/208_nf_arquivos.sql: nf_entradas.arquivos jsonb [{path,nome,tipo}] (bucket privado 'documentos', pasta notas/<nf_id>/), nf_entradas.cnpj, nf_entrada_itens.texto_nota, view vw_entradas_nf (todo item de nota lançado — estoque e aplicado — com item do plano, linha e arquivos). solicitacoes.html (Entrada por NF): "📎 Anexar a nota" aceita PDF, foto e XML (vários); o XML da NF-e preenche sozinho número, série, emissão, chave, CNPJ, fornecedor (pelo CNPJ ou nome), frete, desconto e os itens (qtd e preço da nota); cada item é casado com o cadastro pelo apelido aprendido do fornecedor (compras_aliases, mesma normalização do compras.html) → nome igual → código igual; o que não casar mostra "na nota: <texto>" para escolher, e ao lançar o sistema aprende o apelido. Aviso de NF repetida (mesmo número e fornecedor). Arquivos sobem para o Storage (nunca base64). custo-precificacao: carrega vw_entradas_nf e os fechamentos de lenha do mês; modal "de onde vem" do insumo fica lado a lado: "🔎 Consumo" | "📥 Entradas do mês" (comprado × consumido × diferença; cada nota com 📄 PDF / 🧾 XML / 🖼️ foto abrindo por link assinado; lenha mostra os fechamentos com a NF do fechamento). Modal do insumo até 1500px.
- 09/12/2026 custo-precificacao (notas no realizado): dono da nota = _donoNF(row): natureza ligada a um item NESTE planejamento (item.naturezasReal) → senão, se o plano tirou a natureza do item padrão (item.naturezasExcluidas), ninguém → senão o mapa geral custo_mapa_natureza. Modal do insumo (itens sem fonte própria) ganhou "🔗 Naturezas que alimentam este item" (chips + ligar/tirar; vale para o planejamento — salvar o plano; uma natureza alimenta só um item; funciona também para item personalizado criado em Configuração da Linha → "+ Adicionar item de custo") e "🏷️ Por centro de custo / equipamento" (nota de centro sem linha = geral da fábrica, dividido pela tonelagem). P×R (Total) ganhou o card "🧾 Notas aplicadas sem item no plano" — nada some. naturezasReal/naturezasExcluidas persistem no estado do planejamento. carregarRealizado lê naturezas_custo e custo_mapa_natureza.
- 09/12/2026 ETAPA 7 — EPI completo. sql/migrations/209_epi_fifo.sql: tabela epi_ajustes (descarte / ajuste_mais / ajuste_menos, com motivo); estoque_consumos.funcionario_id e vw_custo_realizado.funcionario_id; triggers epi_entradas → lote (custo da entrada; sem valor → custo do cadastro, provisório), epi_entregas → baixa FIFO (custo_item 'epi', linha do funcionário; devolvida/apagada → estorno; editada → refaz), epi_ajustes → baixa (descarte/faltou) ou volta (a mais); carga: saldo inicial 30/11/2026 por EPI = estoque_atual + entregas de dez − entradas de dez, ao custo do cadastro (EPI sem custo fica lote sem custo, aviso). epi.html: aba nova "📊 Movimentação" (filtro EPI/período; KPIs valor em estoque pelos lotes, entradas, entregas, descartes, EPIs sem custo; "Estoque e custo por EPI" com lotes mais antigo primeiro 🟢/🟡 e alerta quando estoque da tela ≠ lotes; lista única de entradas, entregas, devoluções, descartes e ajustes) + botões 🗑️ Descarte e ± Ajuste de estoque (grava epi_ajustes e corrige estoque_atual). js/utils.js: aba 'tab-mov' no mapa de abas do EPI (perfil com permissão por aba precisa liberar). solicitacoes.html: recebimento de EPI (Entrada por NF e recebimento antigo) também grava epi_entradas com custo, NF e fornecedor e atualiza o custo do cadastro. custo-precificacao: item 'epi' entra pelo FIFO (custo da entrega); linha = turno do funcionário na equipe do plano; sem linha → dividido pela tonelagem.
- 09/12/2026 Saída do almoxarifado no custo. almoxarifado.html (Saída de Materiais): Centro de Custo e Natureza agora OBRIGATÓRIOS (exceto saída vinculada à produção); se faltar a natureza, sugere a da última entrada do item e pede para confirmar; o movimento grava natureza_id/natureza_nome. sql/migrations/210_custo_saida_almox.sql: view vw_custo_almox_saida (saídas tipo 'saida' que não são de OP; natureza da saída ou, sem ela, a da última entrada do item; linha pelo centro de custo; valor = qtd × valor unitário da saída/custo do cadastro), mesmo formato da vw_custo_nf. custo-precificacao: carregarRealizado junta as saídas às notas aplicadas (origem 'saida' / 'nf') — entram no item do plano pela natureza, aparecem no modal com selo "saída do estoque" e no card "Notas aplicadas e saídas do almoxarifado sem item no plano".
- 09/12/2026 210 corrigida: natureza_id e centro_custo_id são TEXT em almoxarifado_movimentos — joins por id::text e cast seguro para uuid nas funções. View criada direto no banco (execute_sql). Dez/2026: 3 saídas, R$ 205, nenhuma com natureza (anteriores à obrigatoriedade) → aparecem no card "sem item no plano".
- 09/12/2026 epi.html: etiqueta de prateleira do EPI (mesmo formato do almoxarifado, DYMO 30252 88,9×28,6 mm): nome, código EPI-XXXXXX (6 primeiros do id), CA, validade do CA (vermelha se vencida), unidade, categoria e QR (código + CA). Botão 🏷️ em cada card do Cadastro e "🏷️ Etiquetas" (todas de uma vez, uma por página). Conferido no banco: a 209 NÃO estava aplicada (sem lotes de EPI nem triggers) — pedir para rodar de novo e mandar o erro, se houver.
- 09/12/2026 209 confirmada no banco: 30 lotes de saldo inicial de EPI (= estoque_atual de cada EPI, confere), R$ 17.619,89 em estoque, 15 lotes sem custo (EPI sem custo no cadastro), 3 triggers.
- 09/12/2026 epi.html: (1) botões do card do EPI quebram em 2 linhas (Ver/Editar meia largura + ícones) — não saem mais do card; (2) "Registrar Entrada" virou entrada com NOTA: 📎 anexar PDF/foto/XML; XML preenche fornecedor (CNPJ), nº, emissão, frete, desconto e as linhas (EPI reconhecido pelo CA escrito na descrição do item, ou pelo nome; o resto pede para escolher); fornecedor e nº da NF obrigatórios; valor unitário obrigatório em todas as linhas; frete/desconto rateados no custo; aviso de NF repetida. Ao salvar grava nf_entradas + nf_entrada_itens (item_tipo 'epi', destino estoque, natureza 203500000 EPI) com os arquivos no Storage 'documentos' (aparece em Custo & Precificação → Entradas, com 📄/🧾) e epi_entradas com o custo rateado (vira lote pelo trigger da 209) + estoque e custo do cadastro.
- 09/12/2026 — Passo 8 (desgaste com custo real): migration 211_desgaste_custo.sql (APLICADA) — desgaste_estoque ganha valor_total, nota_fiscal, nf_entrada_item_id. desgaste.html: cadastro do jogo tem bloco "Nota e custo do jogo" (puxa item da Entrada por NF via vw_entradas_nf.custo_item martelo/eixos/grelha/gaveta, valor já com frete/desconto rateado ÷ qtd × peças; valor obrigatório p/ jogo NOVO; usado não precisa); lista mostra NF e R$/peça. custo-precificacao.html: realizado do desgaste = kg gastos ÷ massa útil × R$/peça do jogo montado (registro_id); jogo usado/sem valor → último jogo novo com valor da mesma peça até a montagem → preço do plano (laranja). Modal mostra coluna R$/peça com origem. Testado (Playwright mock): 12kg+6kg ÷6,5 × R$400 = R$1.107,69.
- 09/12/2026 — Passo 9 (diesel FIFO): migration 212_diesel_fifo.sql (rodar no SQL Editor). Cada bomba = estoque (item_chave = bomba_id). abastecimento_entradas ganha pedido_numero e arquivos (jsonb); os "PEDIDO: Nº…" que estavam no campo nf migram para pedido_numero. Entrada → lote (🟢 definitivo com NF+preço; 🟡 provisório com pedido ou sem preço → preço da bomba); editar e pôr a NF vira definitivo. Abastecimento → baixa FIFO (custo_item diesel/dieselterc, sem linha → rateio por tonelagem na precificação). Saldo 30/11 por bomba = últimas entradas de novembro ainda no tanque (FIFO de trás pra frente), ligadas à entrada de origem. abastecimento.html: modal de entrada com 📎 PDF/XML (XML preenche NF, fornecedor, litros, valor), Nº do pedido, aviso 🟢/🟡, exige NF ou pedido; lista mostra 🟡 pedido e links 📄/🧾 (bucket documentos, notas/diesel/<id>/). custo-precificacao.html: modal FIFO rateia linhas sem linha pela fatia da tonelagem, mostra ⛽ veículo; "Entradas do mês" do diesel lista as entradas do abastecimento com NF/pedido e anexos.
- 09/12/2026 — 212 confirmada no banco: saldo dos lotes = nível de cada bomba (S10 1.406,9 L; S500 1.047,2 L); dezembro 1.913,7 L = R$ 12.158,17 (frota R$ 7.419,16 + terceiros R$ 4.739,01).
- 09/12/2026 — Passo 10 (abas espelhadas): aba "Custos & Resultado" virou "🧾 Custo Programado" (id 'custos' igual → permissões não mudam; label em js/utils.js). Planejado × Realizado ganhou "📊 Resultado por linha de custo e 💵 Precificação" no mesmo formato dos cards do programado, Plano × Realizado × Desvio, por recorte (fábrica/linha física), com seletor de base 🏭 Produzido / 🚚 Expedido (carregamentos.itens do mês, produto→linha de custo sem gravar mapa). Custo realizado por produto: direto → produtos que ele alimenta no plano (R$/ton planejado × ton real), sem plano pela tonelagem; compartilhado → tonelagem real dentro da linha; no total da fábrica o que não tem linha no plano é dividido pela produção da fábrica (soma dos cards = custo realizado total, testado). Card clicável → modal "📊 composição" item a item (plano × real × desvio, R$/un) → clique abre o insumo. Custo/un sempre pela produção; resultado = base × (preço − custo cheio real).
- 09/12/2026 — Resultado/Precificação realizados: cards mais largos (.cp-grid-real minmax 380px, tabela .cp-tab-real sem cortar R$); ponto de equilíbrio sem produção mostra '— (sem produção)' em vez de 'margem negativa'. Conferido com print do Heliton: granel R$ 70,95/t real × R$ 160/t plano é dado real (582 t produzidas × 237 t no plano diluem o fixo; MP Cinza baixada a R$ 20/t e 42 m³ de lenha).
- 09/12/2026 — Perfil novo RTL "Responsável Técnico (Laboratório)" (criado direto no banco): base do LAB + laboratório completo em todas as abas (ver/lançar/editar/aprovar/assinar/imprimir/exportar, sem excluir) + qualidade; sem custos/compras/RH/usuários. Cesar Muzel (login cesar.muzel) já tinha cadastro (QLD, sem conta no Auth) → perfil RTL, função Responsável Técnico. Falta criar o login (🔑 em Usuários, senha numérica de 6+ dígitos) — a conta do Auth só é criada pela Edge Function criar-usuario.
- 10/12/2026 Lançamento planilha DEZ (09/12 manhã → 10/12 madrugada): 8 OPs (pl/gend7.py; provisórias L3 25 kg Creme 02 e LV 09/12 absorvidas): L3 Creme 02 1.260/673 + madrugada 10/12 Bag Creme 02 8; Emitec Sikal 3.860, noite Sikal 1.760 + Geoplus 900 + Sikal 1.410 (2 OPs de Sikal no mesmo turno, igual às linhas da planilha; Sikal pallet 200, Geoplus 180); LV granel 97.020. Perda Emitec Sikal 09/12 5, L3 Creme 02 130. Insumos 26×10 dias = CDI (pl/gend7c.py; só 09–10/12 precisaram de acerto) e estoque de 10/12 igual à planilha nos 26 (pallet 0,002 de arredondamento). Diferença PA: Liga 05/12 corrigida 135→95 (−40), Sikal 09/12 151, 25 kg Creme 02 09/12 2. Felisbina 09/12 carregados (Liga Original 50g 50, Sikal 1L 120, Sikal 5L 4, Chapistec 3,6L 6 e 18L 7) — saldo = col N; Lata/Tampa Imper Pro 18L consumo +87 (mês 135) e 3,6L +144 (compilado). Horímetros L3 78589,78 / Emitec 16903,82 / LV 27918,38. Conferido: produção por produto/dia, carregamento (pallets) por produto/dia e diesel por dia = planilha. Única diferença mantida: Bag B01 08/12 noite 15 (QR) × 18 (planilha). Produtos do PREPARADOR (Imper Pro, Betumex, PU40, massas) não são reconciliados no ERP (saldo inicial já não bate).
- 10/12/2026 PREPARADOR no ERP (felis_itens): IMPER PRO 18L/3,6L virou **VEDAMASSA 18L/3,6L** (produto, LATA e TAMPA renomeados — na planilha ainda aparece "IMPER PRO": mapear IMPER PRO → VEDAMASSA nos próximos lançamentos; no carregamento o nome é "ORIGINAL PRO VEDAMASSA"). Saldo de 30/11 igualado à planilha (diferença em 30/11: Vedamassa 3,6L −8, 18L −125, Adesivo −24) e dezembro lançado dia a dia até 09/12 (produção Vedamassa 3,6L 144 em 09; 18L 48 em 08 e 87 em 09 — inserida direto, sem ficha, porque lata/tampa já estão no acerto do mês; carregados Vedamassa, Betumex, PU40; diferença PU40 Branco 03/12 3). Saldos = RESUMO PREPARADOR (Vedamassa 156/126, Betumex 11/1, PU40 550/216, demais iguais). Carregamento.html registrou Vedamassa 18L 20 em 07/12 e nada em 08/12; a planilha tem 15 e 7.
- 10/12/2026 fechamento.html: listas do Preparador (_LP e grupo LITRO (S)) com VEDAMASSA 3,6L/18L no lugar de IMPER PRO (nome novo no felis_itens).
- 10/12/2026 Vedamassa no carregamento: itens gravados como "IMPER PRO 18L/3,6L (Felisbina)" e "ORIGINAL PRO VEDAMASSA 18L/3,6L" (21/11 a 09/12) passaram a "VEDAMASSA 18L/3,6L (Felisbina)" em carregamentos.itens; romaneio_itens ligados ao felis_item_id do Vedamassa (produto_erp = nome Felisbina). Com o felis_itens renomeado, o casarFelis da portaria já reconhece "ORIGINAL PRO VEDAMASSA 18L" como Felisbina (não confunde com VEDA MASSA 1L). Sem mudança de código.
- 10/12/2026 Devolução: carga 028683 (04/12, M CASSAB, pedido A01N5L) — retirados os pallets L03-20261204-51A-P009, P010, P011, P012, P015, P016, P021, P022 (42 sc cada, 336 sc) de carregamentos.itens para poderem ser carregados de novo; carga ficou com 6 pallets / 252 sc (P013, P014, P017–P020). Registro em auditoria com a lista. P007 e P008 de 04/12 nunca estiveram em carga nenhuma (já livres). Obs.: o carregamento de 25 kg B01 de 04/12 no ERP passa a 252 (planilha 588) até a planilha registrar a devolução.
- 10/12/2026 Devolução (cont.): os 10 pallets L03-20261204-51A-P007..P012, P015, P016, P021, P022 → producao_pallets.sacos_pallet=60 (pedido do Heliton: voltam com 60 sc); os 8 da carga 028683 também tinham estoque_status='carregado', ordem/romaneio/pedido/cliente preenchidos → voltaram para 'estoque' e campos limpos (só tirar do carregamentos.itens não bastava). P016 estava com sacos_pallet 19 (errado) → 60.
- 11/12/2026 turnos (5x2 42h): 2º Tarde seg–sex 15:00–00:06 (era 00:00) e 3º Madrugada L2 23:46–08:34 (era 00:00–08:20) → semana 42h00 com hora noturna reduzida (22h–5h). 1º Manhã 06:00–15:24 mantido (42h00). Madrugada sobrepõe a manhã 06:00–08:34 (limpeza/abastecimento/partida); passagem tarde→madrugada 20 min. Direto no banco.
- 12/12/2026 Lançamento planilha DEZ (09/12 noite LV → 12/12 madrugada): 18 OPs (pl/gend8.py; manhã primeiro p/ casar com as provisórias do lab): L3 10/12 Bag B02 30 (provisória 40 rótulos), 25 kg B01 noite 660 (provisória 1.617 rótulos), 11/12 madrugada 25 kg 70 + Bag B01 5, manhã Bag B01 37 (provisória 57 rótulos), noite 11, 12/12 madrugada Bag B02 35; Emitec 10/12 Liga 2.160 / 720 + Sikal 2.290 + Liga 1.000, 11/12 Liga 4.380 / 6.100; LV granel 29.400 e 35.280 (manhã) + noites 09, 10, 11/12 com 0 kg (só horas/lenha). Provisórias sem linha na planilha zeradas com obs: OP-LIN-20261209-2777 Bag Creme 02 (7 rótulos) e OP-LIN-20261210-3442 Bag B01 (15 rótulos). Perda Emitec Liga 10/12 28. Insumos 26×12 dias = CDI (pl/ld8c.sql; agora trata a coluna DIFERENÇA DO ESTOQUE do CDI como ajuste: 25 kg 11/12 −1.170) — estoque 12/12 igual nos 26. PA diferença Bag B01 11/12 1. Felisbina 11/12 (Stand Pouch 640, Sikal 1L 12, Sikal 5L 4, Chapistec, Topdry) + resto do mês em 10/12 (acerto; produção Sikal 5L 200 e Topdry Baldrame 15 pela ficha); diferença Topdry Rodapé 15. Preparador: Vedamassa 18L prod 14 (10/12), Betumex 3,6L prod 120 (11/12), 18L prod 18/26, PU40 carregados/diferença — saldos = planilha. Insumos Felisbina = compilados (lata/tampa Vedamassa 18L 149, Betumex 120/44). Horímetros L3 78616,98 / Emitec 16927,32 / LV 27939,11. Conferido: produção por produto/dia, carregamento por produto/dia (menos 25 kg de 04/12), diesel por dia.
- 12/12/2026 PENDENTE: planilha tem carregamento de 25 kg B01 em 04/12 = 0 (devolução da carga inteira 028683); no ERP a carga ainda tem 6 pallets (P013, P014, P017–P020, 252 sc). Auto mode bloqueou esvaziar a carga sem confirmação do Heliton.
- 14/12/2026 Lançamento planilha DEZ (12/12 manhã → 14/12 madrugada): 21 OPs (pl/gend9.py) — L3 12/12 Bag B02 5, Bag B01 10+31, 25 kg Creme 02 402+402, Bag Creme 02 3; 13/12 Bag B01 51/41/62; 14/12 madrugada Bag B01 39; Emitec 12/12 Liga 1.620 + 6.180 (perda 12), Sikal 2.880 + 190; 13/12 Liga 5.100 + 6.000 (perda 37); LV 12/12 granel 29.400 + 38.220, 13/12 Big Bag B01 30 + 30 (LV ensacando bag) e granel 29.400. 4 provisórias do lab absorvidas (L3 B01, Bag Creme 02, 25 kg Creme 02, LV granel), nenhuma sobrando. Insumos 12–14/12 acertados com o Controle Diário (pl/ld9c12.sql; pallet dif 37 em 13/12; martelo 6 e eixos 2 Emitec 13/12); estoque 14/12 = planilha nos 26 insumos (pallet ±0,003). Diferença PA: granel 12/12 4.250, GeoPlus 20 kg 13/12 1, Bag B02 13/12 1. Carregamentos 12–13/12 e DSM batem. Felisbina (fechamento 13/12): carregamento 12/12 Sikal 1L 60, Sikal 5L 20, Liga Original 50g 450 (acerto) → 20 saldos = planilha. Preparador e compilados sem mudança. Diesel 12–14/12 bate. Horímetros L3 78.656,9 · Emitec 16.955,76 · LV 27.961,3. Liga 13/12: 1.100 sc em análise na planilha (libera pelo lab).
- 14/12/2026 Rótulos dos Big Bags B01 da Longa Vida de 13/12 (60, não tinham rótulo): emitidos por totem_emitir (LVD-20261213-40D-P001..P060, lote 20261213B01, val. 13/12/2029); producao_pallets com turno (1–30 manhã, 31–60 noite) e ligados às OPs OP-LON-20261213-7763/-3094; status pendente até o lab. PDFs gerados com o layout do totem (rótulo A4 + 7 amostras DYMO: 01, 10…60).
- 14/12/2026 desgaste.html: '+ Jogo em estoque' não salvava jogo NOVO sem o valor (R$) — a trava de 09/12 barrava antes de gravar. Agora o valor é opcional: salva igual, avisa 'Sem valor: lance o R$ quando tiver a nota (✏️ Editar)'; a precificação usa o último jogo novo da mesma peça (ou o preço do plano) até lançar.
- 14/12/2026 programacao-cargas.html: pedido 'CAULIM BIG BAG 1.250 KG – BRANCO 1250KG' caía como Caulim 25kg - Branco 01 (o ponto de milhar virava '1 250kg' e o '25 KG' dentro de '1250KG' puxava a família Linha 25kg) → não aparecia como bag em 'O que produzir'. js/programacao-motor.js: prodNorm junta milhar (1.250→1250) e familiaDeTexto só casa 25/20 KG sem dígito antes; mesma normalização em portaria.html (prodNorm). Apelido novo em produto_aliases: 'caulim big bag 1250kg branco 1250kg' → Big Bag Caulim Branco 01 1250kg.
- 14/12/2026 Usuário **logistica** (Logística, logistica@silicate.com.br) com perfil novo **LGP 'Logística (consulta da Portaria)'**: portaria (todas as abas, inclusive DSM e Filito) só ver + imprimir/exportar; nada mais. (O perfil antigo LOG ficou como estava, sem usuários.) Falta a senha: 🔑 em Usuários. Novo **js/somente-leitura.js** (incluído em portaria.html, portaria-dsm.html, portaria-filito.html depois do utils.js): quem só tem 'ver' na portaria fica em modo consulta — bloqueia insert/update/delete/upsert (menos auditoria e impressao_fila), RPCs que gravam (libera portaria_clientes/estacoes_status) e upload no Storage; esconde botões data-perm create/edit/delete, Editar/Excluir; faixa '👁️ Modo consulta'. Perfis que gravam (PRT etc.) não mudam. 'Importar ordem' ganhou data-perm=portaria:create.
- 14/12/2026 Perfil LGP (usuário logistica) ganhou **programacao_cargas** só ver + imprimir/exportar (todos os pedidos, sem mover/obs/carregado/vínculo). js/somente-leitura.js agora genérico: módulo e RPCs de leitura pela tag (data-mod, data-rpc; sem data-mod = portaria); programacao-cargas.html inclui com data-mod="programacao_cargas" data-rpc="prog_planos". Aviso de bloqueio no máx. 1 a cada 4 s. O usuário precisa sair e entrar de novo para pegar a permissão nova.
- 15/12/2026 5x2: planejamento.html calcHorasSecao — dia INATIVO no turno (sábado do 5x2) agora = 0 h e não conta como dia (antes caía no padrão de 8 h/dia); turno sem calendário segue 8 h. custo-precificacao.html calcHorasSecao: dia sem horas no turno não entra em diasTrabalho. ATENÇÃO: os planos CP-0015 (dez), CP-0016 (jan) e CP-0017 (fev) ainda usam os turnos antigos (1º - Manhã / 2º - Noite / 3º - Madrugada), que estão INATIVOS desde 11/12 → no Custo essas seções dão 0 h e no Planejamento 8 h/dia; e os calendários têm sábados como 'trabalha'. Precisa trocar o turno das seções para os 5x2 (ou reativar os antigos enquanto valer o 6x1).
- 15/12/2026 5x2 (vigora 16/12, fábrica começou 14/12): planos CP-0015/16/17 (planejamentos_custo) com as seções trocadas para os turnos 5x2 (1º - Manhã → '1º - Manhã 5x2 | SEG - SEX (42h)', 2º - Noite → '2º - Tarde 5x2 | SEG - SEX (42h)', 3º - Madrugada → '3º - Madrugada 5x2 Seg-Sex (42h) L2') e sábados a partir de 14/12 como folga; nomes '(6x1)' → '(5x2 desde 14/12)' / '(5x2)'. Backup: planejamentos_custo_backup_2026_12_15. Dezembro: o plano usa um turno para o mês todo — 01–13/12 ficou com as horas do 5x2 (sábados 05 e 12 seguem 'trabalha' p/ lenha, mas 0 h; dias úteis com 8,40/8,10/7,80 h) ≈ 12 h a menos por linha no mês do que o 6x1 real desses dias. Os 'totais' gravados atualizam ao abrir e salvar cada plano no Custo.
- 15/12/2026 **Vigência do turno** (troca de escala no meio do mês): turnos.html ganhou 'Vale a partir de' / 'Vale até' (calendario._vigencia {desde, ate}). Custo e Precificação (turnoNaData/turnoDaSecao; carrega TODOS os turnos em _TURNOS_TODOS, a lista de escolha segue só ativos) e js/programacao-motor.js (capacidadeDia) usam em cada dia o turno que vale no dia: o da seção se vale; senão o de mesmo nº (1º/2º/3º) com vigência que cobre o dia. calcHorasSecao aceita turno por dia. Planejado × Realizado: OP × seção casam pelo nº do turno (OP '1º - Manhã' = seção '1º - Manhã 5x2…') e a jornada do dia vem do turno vigente. Banco: 1º - Manhã / 2º - Noite / 3º - Madrugada até 13/12; os três 5x2 desde 14/12. Dezembro (CP-0015) agora exato: 01–13/12 com 7,33/7,33/6,33 h (sábados 05 e 12 incluídos) e 14–31/12 com 8,40/8,10/7,80 h → mês 1º 189,87 h, 2º 185,97 h, 3º 171,07 h brutas por linha.
- 15/12/2026 Lançamento planilha DEZ (14/12 manhã e noite): 9 OPs (pl/gend10.py; mapa novo 'GEOPLUS 20 KG' → GeoPlus 20Kg, pallet 91, lote L03-dd): L3 Bag B01 8, GeoPlus 20 kg 1.274 + 622, Topdry 70 + 243 (horímetro próprio 57.647→57.652); Emitec Liga 5.750 + 6.930 (perda 75); LV granel 52.920 + noite 0 (provisória do lab absorvida). Insumos 14/12 = Controle Diário (pl/ld10c.sql), estoque 14/12 = planilha nos 26 (pallet ±0,003). Diferença PA Bag B01 14/12 +3. Carregamentos 14/12 batem (Liga 7.600, GeoPlus 1.092, Bag B01 130). Preparador: Betumex 18L produção 16 em 14/12 + lata/tampa −16 (saldos 43 / 1.418 / 1.415 = planilha). Felisbina sem mudança (fechamento 14/12). Diesel 14–15/12 bate. Horímetros L3 78.665,89 · Emitec 16.972,14 · LV 27.968,64. Rótulos 14/12 acima da planilha: Bag B01 60 × 47, GeoPlus 27 pallets × 21, Emitec 68 × 64 (produção segue a planilha).
- 15/12/2026 Ordem 028756 (Danilo Dias de Pontes, TKN5B84, REAL E CIA, pedido A01N82): Big Bag Caulim Branco 01 de 40 → 48 bags (romaneio_itens.quantidade/unidades e romaneios.bags) — não deu o peso dos 40 t; pedido do Heliton (primeiro 47, depois 48). Registrado em auditoria.
- 15/12/2026 carregamento.html: 'NÃO FOI SALVO — Pallet 293e12c0… não existe mais no banco' no celular do pátio (pallet EMI-20261215-12F-P005 existe, em estoque). Causa: login expirado — as chamadas saíam como role 'anon' (logs), a RLS (baseline_authenticated_all) escondia o pallet e o UPDATE do rpc_salvar_carregamento não achava a linha. Agora antes de salvar: getSession/refreshSession; sem sessão guarda a carga no aparelho (rascunho) e mostra '🔑 ENTRE DE NOVO'. O erro 'não existe mais no banco' também vira esse aviso.
- 15/12/2026 Turno '3º - Madrugada 5x2 Seg-Sex (42h) L2': refeicao_min 60 → 214 (3h34 = 1h café + 2h34 em que o 1º turno já está na máquina, 06:00–08:34) → horas de máquina 5,23/dia (85% = 4,45), mesma regra do antigo 6,33 (2h). 1º 8,40 e 2º 8,10 sem mudança. refeicao_inicio/fim (02:00–03:00) mantidos: a jornada legal de 42h no turnos.html usa o horário da refeição, não os minutos. Ao editar esse turno no turnos.html aparece o aviso 'refeição 214 min × horário 60 min' — é esperado, salvar assim mesmo.
- 15/12/2026 Programação de Cargas: pedido A01MVM (Globoaves) desmarcado de carregado — ticket da balança 70854 (SEQ9J10, 38.390 kg, pesagem final 15/12 14:02) fechado sem o caminhão carregar (portaria: ordem 028758 aguardando). carregado_manual=false de propósito: a saída pela portaria marca de novo; ticket 70854 tirado do programacao_cargas.balanca (fica em prog_balanca_tickets). Auditoria registrada.
- 15/12/2026 Balança × Portaria (migração 213 + extensão balanca.js): ticket 70854 (SEQ9J10, A01MVM) marcou carregado com o caminhão AGUARDANDO na portaria e o ticket ainda aberto no Portal. (1) sync_balanca: se a mesma placa está na Portaria em sem_ordem/aguardando, sem início de carregamento e sem saída (chegada até 4 dias antes da pesagem), o ticket é ignorado e não grava (relido depois); devolve na_portaria/tickets_na_portaria. Nos 10 dias anteriores só pegaria o 70854. Apaga o 70854 de prog_balanca_tickets. (2) docs/integracoes/balanca.js lerTicket: DATA/HORA só dentro do bloco Pesagem Final (antes do PESO LÍQUIDO) e no formato dd/mm/aaaa; líquido só a linha logo após PESO LÍQUIDO (nº + kg, > 0); sem os dois = ainda pesando. Faixa mostra 'N com o caminhão ainda esperando na portaria'. Token continua fora do GitHub (COLE_O_TOKEN_AQUI).
- 15/12/2026 **Consulta geral (perfil CNS 'Consulta (todo o ERP)')**: 51 módulos, todas as abas só ver + imprimir/exportar. Usuário **joao.lucas** (João Lucas, joao.lucas@silicate.com.br) — falta senha (🔑 em Usuários). js/utils.js agora carrega js/somente-leitura.js com data-mod="*" em TODAS as telas: liga só para quem não tem NENHUMA permissão de gravar (create/edit/delete/aprovar/assinar/cancelar/finalizar) em nenhum módulo (CNS, LGP, MIN); admin e quem grava qualquer coisa não muda. somente-leitura.js: modo '*', lista de RPCs de leitura (prog_planos, dos_*, rastreio_*, mp_saldos…), aviso só quando o bloqueio vem de clique/tecla (gravações automáticas ao abrir a tela ficam caladas), não liga duas vezes.
- 16/12/2026 Lançamento planilha DEZ (15/12 + madrugada 16/12): 14 OPs (pl/gend11.py; mapa novo 'BAG SILICATE CAULIM BRANCO 01 1250KG' → Big Bag Caulim Branco 01 1250kg): L3 15/12 madrugada GeoPlus 273 + Bag Creme 02 1, manhã 25 kg Creme 02 1.008 (perda 35) + Bag Creme 02 13, noite 25 kg B01 1.509 (perda 52) + Bag B01 15; 16/12 madrugada 25 kg B01 630, Bag B01 3, Bag 1250 kg 24; Emitec Liga 2.040 + 6.020 (perda 49), Sikal 4.000 (perda 10); LV granel 26.460 + 14.700. 3 provisórias absorvidas. Insumos 14–16/12 = Controle Diário (stretch Emitec 14/12 2; martelo/eixos Emitec e LV 15/12; entrada saco Liga 15/12 30.000 — o ERP tinha 30.002,3, acerto −2,3); pallet: ajuste −0,004 de arredondamento → estoque 16/12 = planilha nos 26. Bag B01 08/12 noite (OP-LIN-20261208-6089) 15 → 18 (= planilha; insumos já batiam pelo acerto). Diferença PA Bag B01 15/12 +6. Felisbina (fechamento 15/12): carregamento Liga Original 50g 100, Sikalmax 50g 550. Preparador: Betumex 18L produção 14/12 +84 (total 100) e 15/12 16, lata/tampa −100; PU40 Branco diferença −40 em 15/12; Topdry compilado: Material (A) entrada 15. Conferência completa 01–16/12: produção por dia/linha/produto, Felisbina (20), Preparador (15), carregamentos e diferenças = planilha. Diesel 15–16/12 bate. Horímetros L3 78.688,92 · Emitec 16.987,06 · LV 27.977,56.
- 16/12/2026 Migração 214: view granel_saidas_dsm usa o dia da SAÍDA do caminhão (saída até 06:00 = dia anterior), igual à planilha — antes era o dia do início (FBY8A25 39.460 kg de 30/11→01/12 caía em novembro). Com isso o granel DSM bate dia a dia, menos 03/12 (+38.910) e 09/12 (+36.150): a planilha repete o caminhão FBY8A25 38.910 (03 e 04/12) e o GBP7I20 36.150 (08 e 09/12) — erro da planilha, não há esses caminhões a mais na DSM.
- 16/12/2026 portaria.html leitura da ordem (PDF): ordem 028763 (Marcio de Melo, FAM6J99, Coroaves, CAULIM ENSACADO 20 KG) não era reconhecida — a QTD veio '20.159999847412' (t), alinhada à direita e longa, começava antes do 'QTD.' e caía na coluna do PRODUTO → ordem sem item. Agora a coluna QTD começa no número mais à esquerda que termina junto do cabeçalho 'QTD.'. Testado com o PDF: 1 item, 20,16 t → converterToneladaParaSacos = 1.008 sacos de 20 kg (aviso 'Confira').
- 16/12/2026 Custo e Precificação CP-0016 (jan/2027, 5x2): as paradas de reforma estavam em 'dias parados' contados no 6x1 (Linha 3: 21 dias → zerava o mês inteiro; Emitec: 4). Agora por PERÍODO (simuladoParadaInicio/Fim = paradaProgInicio/Fim, simuladoDiasParados 0): Linha 3 parada 01–26/01 (17 dias úteis no 5x2) e roda 27–29/01; Emitec parada 27–31/01 (3 dias) e roda 17 dias. Calendário: 20 dias úteis, 01/01 feriado, sábados e domingos folga; turnos 5x2 (8,40 / 8,10 / 5,23 h). Backup: planejamentos_custo_backup_2026_12_16 (CP-0016 e CP-0017). CP-0017 (fev) corrigido igual: Emitec parada 01–19/02 (14 dias úteis no 5x2) e roda 22–26/02; Linha 3 madrugada parada 20–28/02 (5 dias) e roda 14 dias; 19 dias úteis (09/02 feriado).
- 17/12/2026 'Cannot coerce the result to a single JSON object' em solicitacoes.html (SOL235): PATCH em almoxarifado_solicitacoes saiu como role 'anon' (logs) — login expirado, a RLS esconde a linha e o .single() acha 0. Mesma causa do 'Pallet não existe mais' do carregamento. Correção geral: js/utils.js conferirLoginErp() — ao abrir (4 s), a cada 1 min e ao voltar à aba renova a sessão (refreshSession); sem sessão mostra faixa vermelha fixa '🔑 Seu login no ERP expirou… [Entrar de novo]' → index.html?relogin=1&volta=<tela>. db() traduz PGRST116 para 'nada foi gravado — login pode ter expirado'. solicitacoes.html resilientSave idem. index.html: ?relogin=1 limpa erp_user e a sessão local antes do login; depois do login volta para a tela (?volta=, só .html do ERP).
- 17/12/2026 — solicitacoes.html: busca digitando em Centro de Custo e Natureza (helper selBusca: campo 🔍 acima do select, filtra por código/nome sem acento, 1 resultado já seleciona, Enter pega o 1º). Aplicado no modal Adicionar/Editar produto e nos selects da entrada de NF (data-busca).
- 17/12/2026 Lançamento planilha DEZ (16/12 manhã/noite + madrugada 17/12): 8 OPs (pl/gend12.py; provisória LV 16/12 absorvida): L3 16/12 25 kg B01 1.890 (perda 30) + noite 117 (perda 2), Bag B01 39, Liga c/ Imperm. 217 (horímetro próprio 57.694,19→57.695,96, elevador); 17/12 madrugada Bag B02 47; Emitec Liga 6.090 + 8.130 (perda 41); LV granel 14.700. Planilha trocou 15/12 manhã L3 de 25 kg Creme 02 para **Caulim 20kg - Creme 02** 1.008 (é a ordem 028763 Coroaves): OP-LIN-20261215-3728 produto/linha_produto 'Linha 20kg'/pallets 11×91+7, perda 0 (as 35 de saco 25 kg ficaram como perda manual, igual ao CDI) e baixa regravada. plrows12.py mapeia 'CAULIM 20 KG - <cor>'. Insumos 14–17/12 = Controle Diário (pl/ld12c.sql): stretch Emitec 14/12 2→4; **NF 000.008.313 GGA (stretch) entrou 75 + 969,6 'avulso' (kg?) no recebimento — planilha 76 rolos → acerto de entrada −968,6 em 16/12** (NF não apagada); aditivo concentrado entrada 150 (16/12); arredondamento pallet −0,0039 e aditivo −0,0005 em 15/12 → estoque 15, 16 e 17/12 = planilha nos 26. PA: diferença Imperm. 16/12 15, Topdry 16/12 313. Felisbina 16/12 (felis_lancar): Topdry Piscina 12 e Baldrame 48 produzidos (ficha: caixas, sachês 96 BR/24 BLP, material A 48/C 12), Sachê BR prod 30, Material (A) entrada 201, (C) entrada 107 e perda 55; carregados Chapistec 18L 6 e 3,6L 6, Topdry Piscina 10 e Baldrame 15, Betumex 3,6L 4 e 18L 4; diferenças Betumex 3,6L 1, PU40 Branco 10, Sachê BLP 10. Tintas (nunca conferidas antes): faltavam carregamentos Elastomic Concreto 18L 3 (10/12) e Gris 18L 1 (14/12) — lançados. Saldo de TODOS os itens Felisbina/Preparador/Tintas/Topdry em 16/12 = planilha. Produção 01–17/12 por dia/linha/produto = planilha. Fechamento 16/12 (produção, carregado, diferença do mês) = planilha, menos: 25 kg B01 carregado +252 (carga 028683, 6 pallets de 04/12, aguardando OK) e granel +75.060 (planilha repete FBY8A25 03–04/12 e GBP7I20 08–09/12); Liga produção do mês na planilha inclui a madrugada de 01/12 (3.766), que no ERP é do dia 30/11. Horímetros L3 78.708,24 · Emitec 17.003,11 · LV 27.983,80.
- 17/12/2026 portaria.html FEL_SIN: 'IMPER PRO 18L/3,6L' → Felisbina VEDAMASSA 18L/3,6L (mudou de nome, ordens vêm com os dois nomes) e 'PU 40 FLEX - CINZA/BRANCO' → ORIGINAL PU40 CINZA/BRANCO. Ordens novas já ligam sozinhas. sql/migrations/215_felis_imper_pu40.sql liga os itens antigos (romaneio_itens felis_item_id/produto_erp + nome '(Felisbina)' nos carregamentos: 028767 Imper 4+8 e PU 96+96; 028675, 028694, 028713 PU 40) — só nomes, quantidades iguais.
- 17/12/2026 Migração 215 rodada (Heliton, editor do Supabase; a 1ª versão com temp table falhou — o editor não segura temp table entre comandos, refeita com CTE) e conferida: itens das ordens 028767/028675/028694/028713 ligados à Felisbina e carregamentos com 'VEDAMASSA … (Felisbina)' / 'ORIGINAL PU40 … (Felisbina)', mesmas quantidades.
- 17/12/2026 Ordem 028771 (José Milton de Oliveira Jr, CZB9H77, Matsuda, pedido A01N9F): Big Bag Caulim Branco 01 de 38 → 40 bags (romaneio_itens.quantidade/unidades e romaneios.bags/sacos), em carregamento; pedido do Heliton. Auditoria registrada.
- 18/12/2026 abastecimento.html Entrada de Diesel lê o **PDF da DANFE** (antes só o XML preenchia): pdf.js (cdnjs 3.11.174) → entLerDanfeTexto: NF pela chave de acesso (44 dígitos, modelo 55; senão 'Nº 000.000.000'), fornecedor ('RECEBEMOS DE … OS PRODUTOS'), data de emissão, valor total da nota, litros e R$/L pela trinca qtd × unit = total (qualquer layout), tipo S10/S500 escolhe a bomba se houver uma só com esse nome. XML também passa a preencher data e bomba. NF gravada no formato 000.000.000 (igual às entradas antigas). Aviso vermelho se a NF já foi lançada. Botão '📄 Entrada pela nota' na aba Entradas NF; dá para arrastar o arquivo no quadro da nota. Testado com a NF 593.726 TRR Zanforlin (1.000 L S10, R$ 6,10/L, R$ 6.100,00, 16/12).
- 18/12/2026 Lançamento planilha DEZ (17/12 manhã/noite + madrugada 18/12): 11 OPs (pl/gend13.py; provisórias L3 Bag B01 e LV 17/12 absorvidas): L3 17/12 Bag B02 3, Bag B01 55 + 33, Liga c/ Imperm. 200 (horímetro da L3); 18/12 madrugada Bag 1250 kg 3 + Bag B02 35; Emitec Liga 4.520, Sikal 2.470 + 6.560 (perda 10 Liga / 61 Sikal); LV granel 26.460 + 44.100. Planilha mudou L3 16/12 noite 25 kg B01 117 → 136 (OP-LIN-20261216-9115, pallets 77+59, baixa regravada). Insumos 16–18/12 = Controle Diário (pl/ld13c.sql): entradas de 17/12 que não estavam no ERP (sem NF no recebimento): saco Liga 60.000, Sikal 20.000, Caulim 25 kg 5.000, Big Bag 1.380, Big Bag 1250 140, aditivo concentrado 900 (+450 em 18/12) — se o almoxarifado lançar essas NFs, vai dobrar; estoque 16, 17 e 18/12 = planilha nos 26. PA: diferença Imperm. 17/12 +5, Bag B02 17/12 −1; fechamento 17/12 = planilha (menos 25 kg B01 +252 da carga 028683 e granel +75.060 da planilha repetida). Felisbina: estorno da diferença PU40 Branco 16/12 (planilha tirou); 17/12 carregados Liga AD 1L 12/3,6L 4/18L 15, Liga Original 50g 200, Chapistec 18L 16/3,6L 8/1,8L 10, Vedamassa (Imper Pro) 3,6L 14/18L 6, Betumex 3,6L 6/18L 3, PU40 Branco 96/Cinza 96, Adesivo 20g 24; Sachê BR produção 660; diferença Embalagem 5L 6 e Tampa Liga 5L 6 → todos os itens (produtos, insumos Felisbina, latas/tampas Preparador, compilado Topdry) = planilha em 18/12. Diesel: Komac 123,1 e JCB 142,1 estavam 18/12 08:07 → 18/12 07:50 (contam no dia 17, igual planilha). A planilha NÃO tem as 2 entradas de diesel que o Heliton lançou pelas NFs (593.726 16/12 1.000 L S10 e 593.810 17/12 1.000 L S500): ERP 3.027 L × planilha 1.027 L — mantido o ERP (NF real). Horímetros L3 78.727,95 · Emitec 17.018,29 · LV 27.997,89.
- 18/12/2026 manutencao.html Monitor: 'Executar em lote' (e executar 1 componente) abria a tela única modal-baixa POR TRÁS — ela é criada por JS com o z-index padrão do .modal-overlay (1000), abaixo da barra de seleção (20000) e dos outros modais (10001+). Agora modal-baixa z-index 20050, a barra de seleção some enquanto ele está aberto e volta ao fechar (closeModal wrapper inclui modal-baixa). Testado (Playwright): o modal fica por cima.
- 18/12/2026 manutencao.html aba Ordens de Serviço: filtro de PERÍODO pela data de abertura (padrão 'Este mês'; Hoje, Ontem, Últimos 7/30 dias, Mês passado, Escolher mês, Escolher dia, Período de/até, Todas) + caixa '+ abertas de antes' (marcada: OS ainda abertas de meses anteriores continuam aparecendo, nada pendente some) + busca (OS, equipamento, parte, linha, técnico, descrição). Lista agora da mais nova para a mais antiga, data dd/mm/aaaa, linha com 'N OS — abertas em <período>'. Cartões de resumo e o CSV seguem o filtro. Obs.: a tela carrega as últimas 300 OS (hoje são 82).
- 18/12/2026 manutencao.html aba Motores Elétricos — relatório novo (imprimirMotores, aprovado pela prévia 2): A4 deitado, logo + nome da empresa (empresa_config), título com o filtro de status (Todos / Vencido / Vence em breve / Em dia / Sem histórico), cartões por status; por linha 'CONTROLE DE MANUTENÇÃO ELÉTRICA — <linha> · HORA ATUAL'; colunas componente (equipamento · motor · fabricante), potência, TAG (código do equipamento do equip-linhas/gerais + QR para manutencao.html?equip=&tabela=, qrcodejs carregado sob demanda), rol. dianteiro/traseiro (filhos rolamento do motor via _fxFilhos, senão texto da obs), marca, revisão a cada, última revisão (horímetro), data · OS, total horas trabalhadas, próxima revisão (negativo em vermelho), responsável, status colorido. Vencidos/vence em breve ordenados pelo mais atrasado. No fim: RESUMO DE ROLAMENTOS (dianteiro + traseiro) por status + total + estoque do almoxarifado (_itensAlmox) e 'comprar N' quando a troca (vencido + vence em breve) passa do estoque. Sem assinaturas, sem Tag motor. 'Uma folha por linha' e 'só a linha' continuam. QR testado (decodifica a 300 dpi).
- 18/12/2026 manutencao.html relatório de motores: rolamento cadastrado 1 vez com qtd 2 (ex.: moinhos 6316ZZ, ventiladores 6314ZZ/6317ZZ, filtro 6308ZZ, compressor Boge 6212ZZ) agora sai como dianteiro E traseiro e conta 2 no resumo de rolamentos (antes traseiro '—' e contava 1). Ficam '—' só: Elevador de Caneca Emitec (1 rolamento qtd 1) e Moinho Emitec 200cv (sem rolamento cadastrado).
- 18/12/2026 carregamento.html Saldo do granel ('FICOU NO ESTOQUE'): passa a descontar a diferença de estoque do fechamento (pa_ajustes motivo 'diferenca', + = saiu) depois do corte — antes ignorava (Cinza 4.250 kg em 12/12). ERP 98,72 t → 94,47 t. Os 75,06 t restantes contra a planilha (19,41 t em 17/12) são os 2 caminhões que a planilha conta 2 vezes (FBY8A25 38.910 kg 03 e 04/12; GBP7I20 36.150 kg 08 e 09/12 — a DSM tem 1 de cada); aguardando o Heliton dizer se lança como diferença.
- 18/12/2026 Granel Cinza = planilha (pedido do Heliton: 'precisa bater com a planilha'): pa_ajustes 'diferenca' 38.910 kg em 04/12 (FBY8A25 repetido na planilha) e 36.150 kg em 09/12 (GBP7I20 repetido). Conferido: 28.200 + produção 1.714.020 − DSM 1.643.500 − diferenças 79.310 = 19.410 kg no fim de 17/12 = planilha. Com o carregamento.html novo (que desconta diferença) a tela mostra 19,41 t.
- 18/12/2026 fechamento.html (produto acabado estava todo negativo): (1) EM ANÁLISE somava todas as OPs com status 'em_analise' desde o estoque inicial (as OPs antigas ficam em_analise para sempre) → agora só a do DIA: vale o lançado no dia em pa_ajustes motivo 'em_analise' (lançado da aba FECHAMENTO da planilha: 01–17/12 menos 03, 06, 10, 12, que caem nas OPs do dia), senão as OPs do dia em análise. Mesma regra no lancamento-dia.html (passo Produto acabado). (2) Estoque inicial de dezembro = coluna 'ESTOQUE MÊS ANTERIOR' do FECHAMENTO da planilha, pa_ajustes estoque_inicial 30/11 para os 36 produtos do modelo (Liga 4.948 + 3.766 da madrugada de 01/12, que no ERP é do dia 30/11 = 8.714). (3) 25 kg B01: diferença −252 em 04/12 (carga 028683 com 6 pallets que a planilha não tem — a carga fica como está). Conferido 17/12: estoque liberado, em análise, produção e carregado do dia = planilha nos 22 produtos com movimento (16/12 também, menos 25 kg B01 +19, que a planilha corrigiu depois). Daqui para frente, no lançamento diário gravar pa_ajustes 'em_analise' do dia (coluna EM ANÁLISE do FECHAMENTO).
- 21/12/2026 Lançamento planilha d14 (18/12 + madrugada 21/12): 14 OPs (absorvidas provisórias L3 Bag B01 e LV de 18/12; perda Liga 25); insumos 18–21 = Controle Diário (acertos: entrada Liga −60.009,19 pois NF 1583/1584 lançadas c/ 120.009,19; GeoPlus 10kg +9.999,23; 25kg −5.000; Big Bag −1.520; aditivo −450; martelo/eixos Emitec; pallet; stretch; pallet +0,001 arredondamento). Felisbina: Betumex 3,6L estorno da dif 1 (16/12), Sikal 1L carregamento 60 (18/12) — saldos 16/17/21 = planilha; Tampa Vedamassa 3,6L/18L (não controladas na planilha) e Aditivo 2 Liga Imperm. acertadas p/ não ficar negativo. PA 18/12: diferenças Liga +5, Sikal +20, Imperm +6, GeoPlus 20 +69, Bag B02 +1; em_analise 0 p/ Liga, Sikal, Geoplus 10, GeoPlus 20, Bag B01/B02, Bag Cinza Imperm e Granel. Carregamentos ITF9J59 (23:31 de 17/12) e ISV2A39 (00:13 de 18/12), 4.000 sc Liga cada, passados p/ 18/12 como na planilha (17/12 = 12.480; 18/12 = 19.820). Horímetros L3 78.748,06 / Emitec 17.035,25 / LV 28.010. Diesel 18–20 confere (estoque 2.949,4 L).
- 21/12/2026 Liga 10kg = planilha FECHAMENTO (455): a ordem 028797 (SGH7H46, HSBN, 3.240 sc Liga, saída 19/12 19:01) estava finalizada no romaneio mas sem registro em carregamentos (saiu sem bipagem) → criado carregamento 19/12 com 18 pallets × 180 (operador 'Compilado da planilha'). Total carregado no mês 159.650 = planilha.
- 21/12/2026 Laboratório: "material aprovado voltando para aprovação" CONFIRMADO. Causa: totem_alocar() (trigger em producao) apagava o pallet de rótulo "a mais" de dia antigo — mesmo aprovado — enquanto as OPs do dia não estavam todas lançadas/ajustadas; na OP seguinte o rótulo ganhava pallet NOVO 'pendente'. Casos achados pela auditoria: 03/12 Liga #53/#54, 10/12 Liga #12/#13/#17, 10/12 Sikal #7. Migração 216 (pallet julgado/carregado/com laudo nunca é apagado, só fica sem OP; rótulo com pallet_id órfão ganha pallet novo) e 217 (restaura os 6 como aprovado).
- 22/12/2026 Lançamento planilha d15 (21/12 + madrugada 22/12): OPs L3 21/12 manhã Bag B01 43 (provisória do lab atualizada), noite Bag B01 41 e Liga Imperm 100; madrugada 21/12 Bag 1250 24→25; madrugada 22/12 Caulim 25kg B01 1431; Emitec 21/12 manhã Sikal 3639 (perda 29) e Liga 3250, noite Liga 5700 e GeoPlus 10 1260 (perda Liga 37 dividida 13/24) — paradas, lenha, horímetros e encarregados da planilha; totem realocou os rótulos e os bags já aprovados continuaram aprovados (216 ok). Baixa de insumos pela rpc_baixa_insumos_op + acertos por linha: insumos 18–22 = Controle Diário (entradas: aditivo concentrado 975 em 19/12; pallet 200, martelo 30, gaveta 2 em 21/12). Felisbina 21/12: carregamentos (Liga 50g 100, Sikal 1L 48, Sikal 5L 28, Chapistec 18L 6/3,6L 8, Topdry Laje 10/Baldrame 12, Vedamassa 18L 6, Betumex 3,6L 8/18L 6), produção Sachê BLP 220, entrada Caixa Topdry Baldrame 654 — todos os saldos = planilha. PA 21/12: diferença Liga +27 e Bag Cinza Imperm +1, em_analise 0 — fechamento D=21 bate produto a produto (Liga 478, Sikal 209, 25kg 1431, Bag B01 54, Bag 1250 28, Granel 75.270…). Diesel: planilha passou a contar pela data do calendário — abastecimentos Clark/JCB 21/12 00:21 e Clark/Munck 22/12 movidos p/ 08:05 do mesmo dia (obs com a hora real); estoque 2.804,9 L = planilha. Horímetros L3 78.769,72 / Emitec 17.051,72.
- 22/12/2026 custo-precificacao.html — aba Planejado x Realizado quebrada desde 15/12 (sumia quase tudo): na mudança da vigência dos turnos, _realCapacidade() ficou com `x.turnoCad = turno` sem a variável `turno` → ReferenceError no meio do render (renderCapacidadeRealizada) e a aba não montava. Agora guarda x.turnoCads = turnos do cadastro que valeram nos dias do recorte (turnoNaData) e o "Como foi calculado" do modal lista todos. Testado com os dados reais de dez/2026 (CP-0015): aba inteira volta (KPIs, gráficos, resultado, precificação, capacidade, insumos) e o modal de capacidade abre sem erro.
- 22/12/2026 custo-precificacao.html — auditoria completa: (1) lint (no-undef etc.) do script inteiro: limpo; (2) teste automatizado com dados reais de dez/2026 nos planos CP-0014/15/16/17/20 — 8 abas × ~600 cliques/campos/modais + os 7 relatórios de impressão: 0 erro de JS, 0 NaN/undefined/Infinity na tela. Correções: big bag com peso no nome (Big Bag … 1250kg) agora conta 1,25 t por bag no realizado (tonItemReal: produção, avanço diário, modal de OP e expedido — dez/2026 +13 t); MP do plano (mp_20/10/25 e MP caulim) passa a usar os pesos configurados do plano em vez de 20/10/25 e 1 t/bag fixos (sem mudança com os pesos padrão); preço do diesel sem FIFO = média ponderada pelos litros. Pendente de decisão do Heliton: itens de aditivo do plano (Aditivo 1/2 do Concentrado e do 20 kg) calculam 1 kg por saco (fórmula 'direta') — plano de dez/2026 prevê ~R$ 152 mil de aditivo no Concentrado contra ~R$ 1 mil reais; a regra é 9 g/saco (10 kg) e 6 g/saco (20 kg).
- 22/12/2026 custo-precificacao.html (pedido do Heliton, "nada de gap"): (1) TOPDRY fora do custo — é da Felisbina: OP só de Topdry, saco pardo Topdry e o pallet/lenha que ela baixou saem do realizado (antes o saco pardo caía na EMBALAGEM 20 Kg); some também o aviso "sem linha de custo: Topdry"; horas da linha seguem na capacidade. (2) Modal do item → "Consumo — de onde vem o realizado": sem rolagem lateral (consumo e entradas um embaixo do outro); lançamento sem OP diz o que é (Consumo do dia / Perda / Arredondamento — Controle Diário; Ajuste de estoque), a coluna Produto mostra o que a linha produziu no dia e a Ficha técnica diz "não se aplica" (sem OP) ou "fora da ficha" (OP cujo produto não tem o insumo na ficha). (3) Entradas do diesel sem repetir a mesma NF (bomba × Entrada por NF — vale a da bomba, com o PDF da NF); contador conta notas (nº + fornecedor), não lançamentos; nota aplicada de item com fonte própria (diesel) não aparece mais em "sem item no plano". (4) Pallet do Concentrado 200 sacos (Liga na Emitec) no padrão e nos planos CP-0015/16/17; planos CP-0014/15/16/17 regravados com o total recalculado (some o aviso "recalcula diferente"); CP-0019/20 (vazios) excluídos. Dados (nf_entradas): NF 8313 GGA — o lançamento válido (insumo Plástico Stretch) estava com o PDF da NF 5205 S.O.S → PDF da GGA; o 1º lançamento da 8313 (item de almox "Plástico Streech", kg) era duplicata → cancelado e estorno de 1.044,6 no almox; NF 593.726 lançada 2x → a de 17/12 é a 593.810 (S10, R$ 5.980). Aditivo do plano mantido como está (decisão do Heliton).
- 22/12/2026 custo-precificacao.html: Entradas do mês no modal do item — linhas da MESMA nota com o mesmo item (ex.: NF 8313 GGA: 75 rolos do pedido #194 + 970 avulsos) viram uma linha só (qtd e valor somados, pedidos "#194 + avulso", "2 linhas da mesma nota"); não era nota duplicada, era a nota dividida entre pedido e avulso.
- 22/12/2026 Rótulo de reposição: Big Bag Caulim Branco 01 1250kg, lote 20261221B01 (Linha 3, madrugada 21/12) — bag sem rótulo, número desconhecido → emitido o nº 027 pelo totem_emitir (L03-20261221-FFD-P027, aprovado pelo 1º aprovado do lote); PDF gerado com o layout do totem.html. Quando aparecer o número (1–26) que nunca é bipado, descartar.
- 22/12/2026 supabase/functions/ler-ficha (v5, já publicada no Supabase): leitura das fichas por foto travava — o 1º modelo da fila (gemini-3.8-flash) demorava e a função estourava o limite de 150 s (504) sem resposta. Agora: limite de 45 s por modelo e 125 s no total, pensamento 'low', fila gemini-3.5-flash → 3.7-flash → flash-latest → 3.5-flash-lite → 3.1-flash-lite (2.5-flash saiu: 404), log de cada tentativa. Testado com a ficha de 23/11 (Linha 2 manhã): leu linha, turno, data, horímetros, produção, encarregado e refeição corretos.
- 22/12/2026 Dado (portaria): ordem 028802, placa SRB3B22, motorista MATEUS HENRIQUE CORREA — porteiro digitou a tara 21.85 t e o bruto 51750 (kg), resultando em líquido 51728,15. Corrigido para tara 21,85 t, bruto 51,75 t, líquido e peso do produto 29,9 t (sem pallets).
- 23/12/2026 lancamento-dia.html REFEITO como fluxo único para quem não conhece a planilha (pedido do Heliton, que vai ficar fora): 1 Produção — escolhe linha e turno (botões com status), editor na própria tela, horímetro inicial automático (final da última produção / final do produto de cima), quadro 'Conta do turno (100%)' com base 5x2 desde 14/12 (manhã 8,40 · noite 8,10 · madrugada 5,23 h; +1 h se não desligou na refeição; 6x1 antes: 7,33/7,33/6,33) e 'Faltam X de parada' — o lançador lança as paradas até zerar (não completa mais sozinho; botão 'Lançar o que falta neste motivo' para partida/desligamento); 2 Insumos (perdas/entradas); 3 Estoque acabado — ontem + produzido − em análise − carregado = estoque atual, já com a produção do passo 1, botões Bateu/Não + diferença (+ faltou, − sobrou) e 'O resto bateu'; 4 Abastecimento (novo) — lista os do dia e lança máquina/hora/horímetro/litros (grava abastecimento_registros, baixa a bomba e o horímetro da frota); 5 Felisbina — por aba (Silicate/Preparador/Topdry/Tintas): produção (ou 'chegou' na revenda), carregado vindo das cargas, estoque atual, Bateu/Não + diferença; 6 Fechar o dia — resumo, bloqueia com erro, e só aí grava tudo (produção → insumos → diferenças PA → abastecimentos → felis_lancar). Até o Fechar tudo fica em rascunho em lancamento_dia (nada no sistema). Testado com dados reais de 22/12 em mock: 0 erros de JS, gravações conferidas.
- 23/12/2026 lancamento-dia.html (2ª rodada, pedidos do Heliton): ordem Produção → Estoque acabado → Insumos → Abastecimento → Felisbina → Fechar. PRODUÇÃO: encarregado/operador viram lista e vêm da escala do turno (a escala usa nomes 5x2 '1º - Manhã 5x2…' — casa pelo tipo do turno); escolher o encarregado traz o operador que está com ele na escala; saíram Lote MP e Por pallet; hora da parada digitada só com números vira HH:MM (1010→10:10); campo Hora extra (horas) soma na base do turno. ESTOQUE ACABADO: ordem e nomes do FECHAMENTO DIÁRIO (PA_FAB, igual fechamento.html), colunas com cores: ontem, produzido, em análise, reprovado (OP reprovada no laboratório), carregado, diferença (só campo, + faltou/− sobrou), estoque atual — já com a produção do passo 1 no lugar das OPs que ela substitui. INSUMOS: igual ao CONTROLE DIÁRIO DE INSUMOS (26 itens na ordem da planilha): ontem, entrada (a do recebimento/solicitações aparece sozinha; o campo é só para o que não passou por lá), por linha consumo/perda (automáticos das OPs pela ficha técnica — previsão para o rascunho, real depois de gravar; campo vazio = automático, número = total da linha) + lote nos aditivos, diferença, bonificação (grava 'saida'), estoque atual. No Fechar a rasgada vira o par consumo −X / perda +X (igual aos acertos da planilha). FELISBINA: 7 abas iguais à planilha (Silicate produção/insumos, Preparador/insumos, Tintas com cores roxo Máxima Performance, vermelho Ultra, cinza Elastomic, Topdry/insumos), na ordem das colunas da planilha; produção com lote, em análise (só aparece), reprovado (perda), diferença, carregado (das cargas) e lote do carregamento no Topdry; insumos com entrada, consumo (vem da produção pela ficha), perda, doação, diferença. SEM DUPLICAR: o Fechar relê as OPs antes de gravar (atualiza a OP do turno se alguém lançou no producao.html); insumos gravam com origem_id 'LD-<data>' e Felisbina com documento 'LD-<data>' — fechar de novo apaga e refaz só esses; diferença do PA substitui a do dia; abastecimento só grava os 'novos'. Conferido com dados reais: 'ontem' dos insumos = saldo do banco de 21/12 (Liga 138.429, Caulim 25 14.581, Bag 1.128, pallet 407,145, lenha 1.490,16, aditivo conc. 3.827,783) e estoque acabado = planilha 21/12 (Liga 478, Sikal 209, LigaPro 160, LigaNex 1.245, Caulim 25 B01 1.431).
- 23/12/2026 sql/migrations/218_produtos_faltantes_fechamento.sql (já rodada no Supabase): cadastrados os 6 produtos do Fechamento Diário que faltavam — Caulim 25kg Branco 03/Creme 01/Creme 03 e Big Bag Caulim Branco 03/Creme 01/Creme 03 — copiando cadastro e ficha técnica do Branco 02 correspondente, com a MP da cor (ALM-0472/0473/0474).
- 23/12/2026 lancamento-dia.html: 'Operador do moinho' trazia o operador de máquinas da escala — trocado por 'Equipe da linha (escala do turno)': todos os membros daquela linha naquele turno (escalas.linhas[].membros do bloco do turno), em etiquetas, com tirar/adicionar; vai para a OP no campo equipe.
- 23/12/2026 lancamento-dia.html: Linha 3 com os 2 horímetros — cada produto tem 'Horímetro do: Moinho | Elevador' (elevador de caneca, usado na Liga c/ impermeabilizante e Topdry, com o moinho parado); o H.I automático vem do último H.F do MESMO horímetro (histórico do elevador: 120 dias, pois fica dias sem usar) e o encadeamento entre produtos respeita o horímetro; aviso se o H.I do elevador não bate com o último. Dado: OP Linha 3 21/12 noite (Liga c/ imperm., H.I 57761,38) marcada elevador=true no produtos_op (faltava a marca).
- 23/12/2026 Horas alimentando SEM ensaque (pedido do Heliton: ex. Emitec alimenta 1 h sem produzir — não pode entrar no sc/h). Por LINHA e TURNO: 'Alimentação: com ensaque (conta normal) | SEM ensaque + horas'. Nova coluna producao.h_sem_ensaque (migration 219, já rodada). Regra única em js/regras.js: Regras.htEnsaque(op)=H.T−h_sem_ensaque (denominador do sc/h) e Regras.semEnsaqueDoItem (rateio por produto). Aplicado em: lancamento-dia.html (quadro Conta do turno, rateio pelas horas de cada produto, vai na OP e desconta da meta da eficiência; mostra a média sc/h do turno), producao.html (campo abaixo dos totais da OP, média sc/h, meta/eficiência, gravar e editar, tabela e ranking de encarregados, visão do mês), dashboard.html (Horas e desempenho: sc/h por linha/turno e média; Performance/OEE: meta sem essas horas). Disponibilidade NÃO muda (moinho rodando, horímetro contou). OPs antigas = 0.
- 23/12/2026 lancamento-dia.html: horas agora em DECIMAL, igual à planilha e ao horímetro (17064,78 − 17059,94 = 4,84 h — antes aparecia 4h50 em horas:minutos e parecia errado); base 8,40 h, trabalhado, parado, paradas e 'Faltam' em decimal, com os minutos embaixo nas paradas. Tirado o aviso 'H.I do elevador não bate com o último H.F' (o inicial do elevador pode mudar de verdade).
- 23/12/2026 lancamento-dia.html: rótulo da base do turno passa a dizer '1º turno — manhã (5x2) a 100%: 8,40 h' / '2º turno — noite: 8,10 h' / '3º turno — madrugada: 5,23 h' (antes 8,40 aparecia como 8h24 em horas:minutos).
- 23/12/2026 Parada que conta como hora trabalhada: motivos_parada 'ESVAZIANDO SILO' marcado conta_como_trabalhada=true (no banco). lancamento-dia.html passa a respeitar essa marcação (antes ignorava): a parada continua fechando o 'Faltam', mas na OP entra no H.T (ht_parada_trabalhada, conta_trabalhada=true) e sai do H.P; disponibilidade e sc/h do turno contam com ela. producao.html: H.P da OP deixa de somar as paradas marcadas como trabalhada (já estavam no H.T — contavam duas vezes).
- 23/12/2026 lancamento-dia.html (Estoque acabado): 'Em análise' virou campo editável nos produtos de quarentena (10 kg/20 kg, igual fechamento.html) — o laboratório demora a aprovar no sistema e o estoque atual ficava negativo. Vazio = o que as OPs do dia em análise dão (aparece em cinza); escrito = vale o número. No Fechar grava em pa_ajustes motivo 'em_analise' do dia (o mesmo que o fechamento.html já usa; substitui, não duplica; apagar o número volta ao automático).
- 23/12/2026 Carregado que NÃO deu baixa pelo sistema: lancamento-dia.html (Estoque acabado) ganhou o campo '+ fora' na coluna Carregado; grava em pa_ajustes motivo 'carregamento_extra' do dia (substitui, não duplica) e fechamento.html passou a somar esse motivo no carregado (do dia e acumulado) — os dois continuam batendo. Diferença: + faltou desconta do estoque, − sobrou soma (texto da tela deixa claro). Felisbina: o carregado já era campo livre (vem sugerido pelas cargas, mas aceita qualquer quantidade).
- 23/12/2026 lancamento-dia.html: DIFERENÇA passa a ser digitada como ajuste do estoque — +9 soma 9 (sobrou), −9 desconta 9 (faltou) — em Estoque acabado, Insumos e Felisbina (cabeçalho '± Diferença: + soma · − desconta'). No banco nada muda de convenção: pa_ajustes.diferenca continua positivo = faltou (grava o sinal invertido, fechamento.html bate), insumos grava 'ajuste' com o sinal digitado e Felisbina 'diferenca' com o sinal digitado (felis soma a quantidade).
- 23/12/2026 Estoque acabado (lancamento-dia.html e fechamento.html): item de carga que não é produto da fábrica (fora do cadastro de produtos/PA_FAB — ex.: 'ORIGINAL ACQUABLOCK 18L', carga de 10/12 sem a marca '(Felisbina)') não entra mais no carregado nem aparece em OUTROS; é da Felisbina.
- 23/12/2026 Felisbina — ficha completada pela planilha (migration 220): Liga Original 50g (MS) e Sikalmax 50g projeção (embalagem 1/1 + caixa 1/50), Stand Pouch 10 doses (Caixa Padrão 001 1/160), Chapistec 1,8L (Caixa 002 1/10), Veda Massa 1L (Caixa 002 1/20), Preparador Selador/Fundo 3,6L/18L e Massa Acrílica/Corrida 5/25KG (lata + tampa 1/1). lancamento-dia: item com ficha conta como produção (felis_lancar baixa os insumos); sem ficha (Tintas, PU40, adesivo) segue como entrada de revenda.
- 23/12/2026 laboratorio.html — laudo automático não saiu para os lotes 20261223B01 e 20261223B02 (Big Bag Branco 01/02, tudo aprovado). Causa: a lista de pallets aprovados do mês (carregarLaudos → _lauAprov) vinha cortada em 1000 linhas (dez/2026 já tem 2.688 aprovados); as OPs novas ficavam "sem aprovação", fora dos grupos, e o laudo nunca era montado (nem rascunho). Corrigido com selectTodos (paginado) em _lauAprov, _lauGerarFaltantes e _lauPendentesDoGrupo. Ao abrir o Laboratório a varredura gera os que faltam (inclusive lotes antigos que ficaram sem laudo pelo mesmo corte, ex.: set/2026).
- 24/12/2026 Regra de tela nº 9 (Protocolo): modal sempre abre na frente do que já está aberto; drill-down em camadas no mesmo modal (prévia Faturado × Carregado v6).
- 24/12/2026 Novo módulo Faturado × Carregado (faturado-carregado.html, logística ✅, migração 221: fat_importacoes, fat_nf_itens, fat_depara (47 ligações), fat_ocorrencias, fat_org). Import da planilha do portal, NF cancelada por sumiço, de-para, ocorrências persistentes com fechamento automático.
- 24/12/2026 faturado-carregado.html — erro "column fat_depara.id does not exist": selectTodos desempata por id; fat_depara (pk produto_protheus) e fat_org (pk tipo,chave) agora passam o desempate certo.
- 24/12/2026 faturado-carregado.html — sidebar não aparecia (faltava carregar partials/sidebar.html); KPI Faturado mostra nº de NFs do mês.
- 24/12/2026 faturado-carregado.html — regra nº 9: "Abrir ordem" dentro do modal do produto agora abre a ordem como camada no mesmo modal (← Voltar), não troca a aba por trás; modais acima do menu/topo do ERP (z 2000+); ＋ Ocorrência do faturado sem ordem no drill funciona; botão morto "📄 Abrir ordem" removido.
- 24/12/2026 Faturado × Carregado — 🔗 Vincular (migração 222, fat_vinculos): NF faturada em outro pedido (mesmo cliente, produto e quantidade, até 4 dias) é sugerida e, confirmada, passa a contar na linha da ordem; desfazer na própria linha. ✔ Resolver com justificativa (ação 'justificado' fecha na hora, descrição obrigatória). Só conferência: não mexe em estoque, ordem, bipagem nem NF.
- 24/12/2026 faturado-carregado.html — botões de ação empilhados à direita (🔗 Vincular curto, com dica no mouse); tabela do modal cabe na tela.
- 24/12/2026 Dados (sem código): carga 028683 acertada — +8 pallets sem QR (336 sc, A01N5L, Caulim 25kg Branco 01) → 14 pallets / 588 sc = portaria e NF 85228; pa_ajustes 04/12 diferença −252 → −588 (estoque oficial igual à planilha, sem mudança).
- 24/12/2026 faturado-carregado.html — produto/embalagem só mostra "bate" se nenhum pedido tiver diferença (total igual com pedidos trocados agora aparece "N pedidos com diferença"); 🔗 Vincular em toda divergência: abre lista (camada na frente) com as linhas do outro lado do mesmo produto, sugerido/mesmo cliente/mesma qtd primeiro; diferença parcial (NF e carga com qtd diferente) explica que é caso de ocorrência/justificativa.
- 24/12/2026 faturado-carregado.html — modal Nova ocorrência voltou às 2 colunas (classe .acts dos botões da linha colidia; virou .lacts).
- 24/12/2026 solicitacoes.html — 🧾 Entrada por NF lê o PDF da DANFE (pdf.js, texto com posição): número, série, chave, CNPJ/fornecedor, emissão, frete, desconto e itens (descrição, qtd, unidade, preço). Cada item da nota ganha "🔗 Item solicitado" (lista de todas as linhas em aberto de pedido/solicitação, ★ = sugerido por texto + fornecedor); vincula sozinho quando a semelhança é alta; 2 itens da nota podem ir para o mesmo item solicitado (saldo considera os outros). Apelido aprendido ao lançar (próxima nota do fornecedor casa sozinha). Testado com a NF 160362 DIAFER (743,13).
- 24/12/2026 solicitacoes.html — Entrada por NF com tela simples (prévia aprovada): faixa do cabeçalho (fornecedor, NF/série, emissão, total da nota ✓ quando bate com o PDF/XML, chegou em) + uma linha por item (na nota · qtd · valor · 🔗 item solicitado · natureza/centro de custo · ✅/⚠️); "🔗 Escolher na solicitação" abre modal na frente em camadas (lista de solicitações/pedidos em aberto, ★ mesmo fornecedor → itens da solicitação, completos apagados, ← Voltar) e "Sem solicitação (avulso)" com item do cadastro + natureza/CC na linha; natureza/CC vêm do item solicitado e podem ser trocados (gravação respeita a troca); rodapé "N de M vinculados".
- 28/12/2026 custo-precificacao.html (Planejado × Realizado) — stretch: baixa em rolo × kg por rolo (padrão 13, campo novo no item) × R$/kg da nota de entrada, comparado em grama com o plano (antes 70 rolos × R$ 19,55 = R$ 1.369; agora R$ 17.790); MP Cinza do Granel/Big Bag Cinza vai para o item "MP (CAULIM) — rateado 25kg/Big Bag/Granel" (antes ficava fora do custo, 1.095 t · R$ 21.900); expedido do Granel soma as NFs da DSM (antes 0). Aditivo sem mudança (sem NF de entrada com valor no sistema).
- 28/12/2026 custo-precificacao.html — faturamento realizado REAL: NF do Protheus (fat_nf_itens, emissão no mês, de-para fat_depara → linha de custo; TES 504/509/511/512 fora) + pedidos carregados sem NF pela Programação de Cargas (valor do pedido no Salescode, provisório até a NF entrar). Alvo, KPI de faturamento, preço médio real por produto, resultado e margem usam esse faturamento; base nova 🧾 Faturado (padrão) no resultado/precificação; linha física recebe a parte do bucket pela produção. Felisbina/revenda ficam fora do custeio (mostrado à parte). Antes: produzido × preço do plano.
- 28/12/2026 custo-precificacao.html — Planejado × Realizado reformado (prévia aprovada): 5 números numa BASE SÓ (custo × plano ajustado à produção: variável pelo que saiu, fixo e sem fonte pela fração do mês; volume e faturamento × plano do período); Por produto (produzido, % do plano, custo/un plano×real, preço médio da NF, margem real; clique → composição); Onde o custo ficou diferente (8 maiores, com origem); Para o número ficar certo (pendências automáticas: simulação ligada, plano gravado diferente, baixa sem custo, item sem lançamento, realizado muito abaixo, sem fonte, notas sem item, linha sem produção/sem rateio, pedidos sem NF); seções completas fechadas (resultado/precificação, capacidade, diretos, compartilhados). Insumo direto baixado em produto sem item no plano (ex.: pallet em Big Bag) vira item "fora do plano" e entra no custo. Faixa de avisos do topo some nesta aba (viram pendências). Modal do produto também em plano ajustado.
- 28/12/2026 custo-precificacao.html — revisão do módulo: (1) plano POR LINHA sem a MP (R$ 136 mil em dez/26): _metasDaLinha agora passa a tonelada por bucket da linha (a MP é calculada pela tonelada desde 22/12) e o preço da MP usa base+frete (_precoUnitDireto) — soma das linhas = total da fábrica (Custo Programado, Geral, relatório por linha, P×R por linha); (2) Resumo do mês: desvio de custo contra o plano ajustado à produção (antes contra o plano do mês inteiro) e a diferença linhas × total do realizado vira explicação (Linha 2 em reforma / sem rateio), não divergência. Conferido nas 8 abas + 3 relatórios: sem erro, sem NaN; plano = Σ linhas = Σ produtos; realizado = Σ produtos; faturamento = Σ linhas.
- 29/12/2026 carregamento.html — TRAVA DE QR: com empresa_config.carga_sem_qr=false (desligado em 29/12) nenhum pallet/bag/saco da fábrica sai sem bipar: some o "Sem QR (rótulo antigo)" e o "Quantidade sem pallet" (exceto granel); no pátio, "faltou bipar / tinha sem rótulo" e motivo "sem QR" não completam mais a carga — mandam imprimir o rótulo (Central de Rótulos / Acerto de Pallets) e bipar; bag pode sair menos com motivo; gravar bloqueia carga com quantidade sem pallet bipado (itens já gravados antes continuam). Fora da trava: granel e Felisbina.
- 29/12/2026 carregamento.html — SACOS AVULSOS COM A TRAVA DE QR: avulso continua (motivo 'avulso'), mas sai de pallet COM QR — doação automática tira do pallet aberto/mais antigo (como os sacos a mais). completarSoltosQr(): no TERMINEI/salvar, se falta < 1 pallet e há estoque livre com QR, fecha a ordem sozinho. Desktop: botão '➕ Sacos avulsos' (só esse motivo; avulso ≥ 1 pallet bloqueado → bipar). Sem QR/rótulo antigo/contingência seguem bloqueados.
- 29/12/2026 carregamento.html — AVISO 'AGORA SÓ COM QR': ao clicar CARREGAR (ordem ou sem ordem), com a trava ligada, abre aviso na frente de tudo (z 2100) — tela cheia no pátio, modal no computador. 1 vez por dia por aparelho (localStorage carr_aviso_qr_dia); 'Entendi' segue para o carregamento.
- 30/12/2026 faturado-carregado.html + portaria.html + migração 223 — 📅 FECHAMENTO DIÁRIO no Faturado × Carregado (dia a dia ◀ ▶ / Todos do mês; caminhões como no Fechamento da Portaria, carregado × faturado). ✏️ Corrigir (vale com o dia fechado): 🔁 Trocar a ordem inteira = RPC fat_trocar_ordem (portaria + romaneio + carregamentos [pedido/cliente remapeados pelo produto] + pallets + laudo + NF anexada; se a ordem estava em outro caminhão, os dois trocam; foto em fat_correcoes.antes → ↩ fat_desfazer_correcao) e 🔗 Um produto em outro pedido = fat_vinculos com busca livre + motivo (obs). Portaria (Fechamento do dia e PDF) mostra só o alterado: '✏️ Ordem alterada · era X · quem · quando' e '🔗 produto: NF do pedido Y'.
- 30/12/2026 programacao-cargas.html + js/programacao-motor.js + programacao-rep.html + migração 224 — 🏭 PROGRAMAÇÃO DE PRODUÇÃO · LINHA 2 (botão grande verde no topo): semana seg–sex × 3 turnos (horas 5x2: 8,40/8,10/5,23 h × eficiência do plano; produtos/capacidade por turno = plano ativo da Linha 2: 25 kg só no 1º turno). Arrasta o produto do pedido para um turno → o que não cabe desce para o próximo turno com espaço (3º → 1º do próximo dia útil, sexta → segunda); 📍/📌 trava no turno (fica vermelho se passar); ✕ tira; ↺ Programar automático (fila pela data de carga); troca de material 40 min quando muda o produto. Resumo da semana embaixo (bags, sacos, horas, ocupação, pedidos ✅/termina depois da carga, sem turno). PDF da semana (paisagem) e PDF do dia (escolhe dia + turnos; ordem de produção, quantidade, pedido, horas, previsão de horário, assinaturas). Guarda só a âncora (prog_producao: carga_id+produto → dia, turno, pos, fixo) — NUNCA muda data/linha do pedido. Representante: motor com fatorHoras {'Linha 2':0.8} no link (vê 20% a menos de capacidade na Linha 2).
- 30/12/2026 programacao-cargas.html — Programação de produção: lista 'Para programar' agrupada por DATA DE CARGA (faixa 📅 por dia, atrasados em laranja, data em destaque em cada pedido) + tocar no produto e depois no turno (funciona no celular, sem arrastar).
