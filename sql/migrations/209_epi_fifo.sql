-- 209 — EPI completo (etapa 7): estoque por lote (FIFO), movimentação e custo por funcionário
--   epi_ajustes              : descarte, ajuste para mais e para menos (com motivo)
--   estoque_consumos.funcionario_id + vw_custo_realizado.funcionario_id
--   triggers: epi_entradas → lote · epi_entregas → baixa FIFO (custo 'epi', linha do
--             funcionário) · epi_ajustes → baixa/volta
--   carga: saldo inicial 30/11/2026 de cada EPI com estoque (custo do cadastro)
-- O estoque_atual do epi_cadastro continua sendo o número da tela (epi.html mexe nele);
-- os lotes são o custo. Nada trava a entrega: sem saldo em lote → "sem lote".

create table if not exists public.epi_ajustes (
  id          uuid primary key default gen_random_uuid(),
  epi_id      uuid not null,
  data        date not null default current_date,
  tipo        text not null check (tipo in ('descarte','ajuste_mais','ajuste_menos')),
  quantidade  numeric not null check (quantidade > 0),
  motivo      text,
  responsavel text,
  criado_em   timestamptz not null default now()
);
alter table public.epi_ajustes enable row level security;
drop policy if exists baseline_authenticated_all on public.epi_ajustes;
create policy baseline_authenticated_all on public.epi_ajustes for all to authenticated using (true) with check (true);

alter table public.estoque_consumos add column if not exists funcionario_id uuid;

create or replace view public.vw_custo_realizado with (security_invoker = true) as
select c.id, c.grupo_id, c.data, c.modulo, c.item_chave, coalesce(l.item_nome, c.item_chave) as item_nome, l.unidade,
       c.qtd, c.linha, c.custo_item, c.origem_tabela, c.origem_id, c.obs,
       l.id as lote_id, l.tipo as lote_tipo, l.data_entrada as lote_data, l.custo_unit, l.custo_status, l.custo_fonte,
       l.fornecedor, l.documento, l.origem_tabela as lote_origem_tabela, l.origem_id as lote_origem_id,
       round(c.qtd * coalesce(l.custo_unit, 0), 4) as valor,
       c.funcionario_id
from public.estoque_consumos c
join public.estoque_lotes l on l.id = c.lote_id;

-- ── entrada de EPI → lote ────────────────────────────────────────────────────────
create or replace function public.epi_sync_lote(p_ent uuid)
returns void language plpgsql as $$
declare e public.epi_entradas%rowtype; v_lote uuid; c record;
begin
  select * into e from public.epi_entradas where id = p_ent;
  select id into v_lote from public.estoque_lotes where origem_tabela = 'epi_entradas' and origem_id = p_ent::text;
  if e.id is null or e.data_entrada < date '2026-12-01' or coalesce(e.quantidade, 0) <= 0 then
    if v_lote is not null then perform public.estoque_lote_remover(v_lote); end if;
    return;
  end if;
  select nome, unidade, custo_unitario into c from public.epi_cadastro where id = e.epi_id;
  if v_lote is null then
    insert into public.estoque_lotes (modulo, item_chave, item_nome, unidade, tipo, data_entrada, qtd_inicial, saldo,
        custo_unit, custo_status, custo_fonte, fornecedor, documento, origem_tabela, origem_id, obs)
    values ('epi', e.epi_id::text, c.nome, coalesce(c.unidade, 'un'), 'entrada', e.data_entrada, e.quantidade, e.quantidade,
        coalesce(nullif(e.custo_unitario, 0), c.custo_unitario),
        case when coalesce(e.custo_unitario, 0) > 0 then 'definitivo' else 'provisorio' end,
        case when coalesce(e.custo_unitario, 0) > 0 then 'entrada' || coalesce(' · NF ' || e.nota_fiscal, '') else 'custo do cadastro do EPI (entrada sem valor)' end,
        e.fornecedor, e.nota_fiscal, 'epi_entradas', p_ent::text, e.obs);
  else
    update public.estoque_lotes set data_entrada = e.data_entrada,
      saldo = saldo + (e.quantidade - qtd_inicial), qtd_inicial = e.quantidade,
      custo_unit = coalesce(nullif(e.custo_unitario, 0), c.custo_unitario),
      custo_status = case when coalesce(e.custo_unitario, 0) > 0 then 'definitivo' else 'provisorio' end,
      fornecedor = e.fornecedor, documento = e.nota_fiscal, atualizado_em = now()
    where id = v_lote;
  end if;
end $$;
create or replace function public.tg_epi_entrada_lote() returns trigger language plpgsql as $$
begin perform public.epi_sync_lote(coalesce(new.id, old.id)); return null; end $$;
drop trigger if exists trg_epi_entrada_lote on public.epi_entradas;
create trigger trg_epi_entrada_lote after insert or update or delete on public.epi_entradas
  for each row execute function public.tg_epi_entrada_lote();

-- ── entrega ao funcionário → baixa FIFO ─────────────────────────────────────────
create or replace function public.epi_sync_entrega(p_id uuid)
returns void language plpgsql as $$
declare x public.epi_entregas%rowtype; v_linha text; v_nome text;
begin
  select * into x from public.epi_entregas where id = p_id;
  if x.id is null or x.data_entrega < date '2026-12-01' or coalesce(x.quantidade, 0) <= 0 or x.devolvido_em is not null then
    perform public.estoque_estornar('epi_entregas', p_id::text); return;
  end if;
  select linha, nome into v_linha, v_nome from public.funcionarios where id = x.funcionario_id;
  perform public.estoque_baixar_fifo('epi', x.epi_id::text, x.quantidade, x.data_entrega, v_linha, 'epi', 'epi_entregas', p_id::text,
    'entrega · ' || coalesce(v_nome, 'funcionário'));
  update public.estoque_consumos set funcionario_id = x.funcionario_id where origem_tabela = 'epi_entregas' and origem_id = p_id::text;
end $$;
create or replace function public.tg_epi_entrega_baixa() returns trigger language plpgsql as $$
begin
  if tg_op = 'DELETE' then perform public.estoque_estornar('epi_entregas', old.id::text); return null; end if;
  perform public.epi_sync_entrega(new.id); return null;
end $$;
drop trigger if exists trg_epi_entrega_baixa on public.epi_entregas;
create trigger trg_epi_entrega_baixa after insert or update or delete on public.epi_entregas
  for each row execute function public.tg_epi_entrega_baixa();

-- ── descarte / ajuste ───────────────────────────────────────────────────────────
create or replace function public.tg_epi_ajuste_baixa() returns trigger language plpgsql as $$
declare a public.epi_ajustes%rowtype;
begin
  if tg_op = 'DELETE' then perform public.estoque_estornar('epi_ajustes', old.id::text); return null; end if;
  a := new;
  perform public.estoque_baixar_fifo('epi', a.epi_id::text,
    case when a.tipo = 'ajuste_mais' then -a.quantidade else a.quantidade end,
    a.data, null, 'epi', 'epi_ajustes', a.id::text, a.tipo || coalesce(' · ' || a.motivo, ''));
  return null;
end $$;
drop trigger if exists trg_epi_ajuste_baixa on public.epi_ajustes;
create trigger trg_epi_ajuste_baixa after insert or update or delete on public.epi_ajustes
  for each row execute function public.tg_epi_ajuste_baixa();

-- ── carga: saldo inicial 30/11/2026 de cada EPI com estoque ─────────────────────
do $$
declare r record; v_q numeric;
begin
  for r in select * from public.epi_cadastro loop
    if exists (select 1 from public.estoque_lotes where modulo = 'epi' and item_chave = r.id::text and tipo = 'saldo_inicial') then continue; end if;
    -- estoque de hoje + o que saiu em dezembro − o que entrou em dezembro = estoque de 30/11
    v_q := coalesce(r.estoque_atual, 0)
         + coalesce((select sum(quantidade) from public.epi_entregas where epi_id = r.id and data_entrega >= date '2026-12-01' and devolvido_em is null), 0)
         - coalesce((select sum(quantidade) from public.epi_entradas where epi_id = r.id and data_entrada >= date '2026-12-01'), 0);
    if v_q > 0 then
      insert into public.estoque_lotes (modulo, item_chave, item_nome, unidade, tipo, data_entrada, qtd_inicial, saldo, custo_unit, custo_status, custo_fonte, documento)
      values ('epi', r.id::text, r.nome, coalesce(r.unidade, 'un'), 'saldo_inicial', date '2026-11-30', v_q, v_q, nullif(r.custo_unitario, 0),
              case when coalesce(r.custo_unitario, 0) > 0 then 'definitivo' else 'provisorio' end,
              case when coalesce(r.custo_unitario, 0) > 0 then 'saldo inicial 30/11 — custo do cadastro do EPI' else 'saldo inicial 30/11 — EPI SEM CUSTO no cadastro' end,
              'saldo inicial');
    end if;
  end loop;
  for r in select id from public.epi_entradas where data_entrada >= date '2026-12-01' order by data_entrada, created_at loop perform public.epi_sync_lote(r.id); end loop;
  for r in select id from public.epi_entregas where data_entrega >= date '2026-12-01' order by data_entrega, created_at loop perform public.epi_sync_entrega(r.id); end loop;
end $$;
