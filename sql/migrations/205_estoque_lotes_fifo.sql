-- 205 — Base de lotes e custo realizado (FIFO) — etapa 3 do plano de custo
-- Estrutura NOVA, nenhuma tabela existente é alterada.
--   estoque_lotes     : cada entrada física = 1 lote (custo provisório/definitivo)
--   estoque_consumos  : cada saída baixa do lote mais antigo (FIFO), com linha e item de custo
--   vw_custo_realizado: consumo × custo ATUAL do lote (fechamento/NF corrigem sozinhos)
-- Regra: nada trava o operador. Sem saldo → baixa num lote "sem_lote" com o último custo
-- conhecido; quando a próxima entrada chega, o consumo é realocado nela automaticamente.

create table if not exists public.estoque_lotes (
  id             uuid primary key default gen_random_uuid(),
  modulo         text not null check (modulo in ('lenha','diesel','desgaste','epi','almox','insumo')),
  item_chave     text not null,                 -- 'lenha', 'diesel', 'martelo', id do EPI/almox...
  item_nome      text,
  unidade        text,
  tipo           text not null default 'entrada' check (tipo in ('entrada','saldo_inicial','sem_lote')),
  data_entrada   date not null,
  qtd_inicial    numeric not null default 0,
  saldo          numeric not null default 0,
  custo_unit     numeric,
  custo_status   text not null default 'provisorio' check (custo_status in ('provisorio','definitivo')),
  custo_fonte    text,                          -- 'preço do fornecedor', 'fechamento nº 23', 'NF 4512'...
  fornecedor     text,
  documento      text,                          -- NF / fechamento
  origem_tabela  text,                          -- lenha_recebimentos, abastecimento_entradas...
  origem_id      text,
  obs            text,
  criado_por     text,
  criado_em      timestamptz not null default now(),
  atualizado_em  timestamptz not null default now()
);
create unique index if not exists estoque_lotes_origem_uq on public.estoque_lotes (origem_tabela, origem_id) where origem_tabela is not null and origem_id is not null;
create unique index if not exists estoque_lotes_semlote_uq on public.estoque_lotes (modulo, item_chave) where tipo = 'sem_lote';
create index if not exists estoque_lotes_fifo_idx on public.estoque_lotes (modulo, item_chave, data_entrada, criado_em) where saldo > 0;

create table if not exists public.estoque_consumos (
  id             uuid primary key default gen_random_uuid(),
  grupo_id       uuid not null,                 -- uma baixa dividida em vários lotes tem o mesmo grupo
  lote_id        uuid not null references public.estoque_lotes(id) on delete restrict,
  modulo         text not null,
  item_chave     text not null,
  data           date not null,
  qtd            numeric not null,              -- negativo = devolução/estorno parcial
  linha          text,
  custo_item     text,                          -- item do plano: lenha, diesel, dieselterc, martelo, epi...
  origem_tabela  text,
  origem_id      text,
  obs            text,
  criado_em      timestamptz not null default now()
);
create index if not exists estoque_consumos_origem_idx on public.estoque_consumos (origem_tabela, origem_id);
create index if not exists estoque_consumos_data_idx on public.estoque_consumos (data);
create index if not exists estoque_consumos_lote_idx on public.estoque_consumos (lote_id);

alter table public.estoque_lotes enable row level security;
alter table public.estoque_consumos enable row level security;
drop policy if exists baseline_authenticated_all on public.estoque_lotes;
create policy baseline_authenticated_all on public.estoque_lotes for all to authenticated using (true) with check (true);
drop policy if exists baseline_authenticated_all on public.estoque_consumos;
create policy baseline_authenticated_all on public.estoque_consumos for all to authenticated using (true) with check (true);

-- ── estorno: desfaz as baixas de uma origem (devolve o saldo aos lotes) ──────────
create or replace function public.estoque_estornar(p_origem_tabela text, p_origem_id text)
returns integer language plpgsql as $$
declare n integer := 0; r record;
begin
  for r in select lote_id, sum(qtd) q from public.estoque_consumos
           where origem_tabela = p_origem_tabela and origem_id = p_origem_id group by lote_id loop
    update public.estoque_lotes set saldo = saldo + r.q, atualizado_em = now() where id = r.lote_id;
  end loop;
  delete from public.estoque_consumos where origem_tabela = p_origem_tabela and origem_id = p_origem_id;
  get diagnostics n = row_count;
  return n;
end $$;

-- ── baixa FIFO ──────────────────────────────────────────────────────────────────
-- Idempotente por origem: chamar de novo para a mesma origem estorna e refaz.
create or replace function public.estoque_baixar_fifo(
  p_modulo text, p_item_chave text, p_qtd numeric, p_data date,
  p_linha text default null, p_custo_item text default null,
  p_origem_tabela text default null, p_origem_id text default null, p_obs text default null)
returns uuid language plpgsql as $$
declare
  v_grupo uuid := gen_random_uuid();
  v_rest numeric := coalesce(p_qtd, 0);
  v_q numeric;
  l record;
  v_sem uuid;
  v_ult record;
begin
  if p_origem_tabela is not null and p_origem_id is not null then
    perform public.estoque_estornar(p_origem_tabela, p_origem_id);
  end if;
  if v_rest = 0 then return null; end if;

  if v_rest < 0 then
    -- devolução: volta para o lote mais novo que já teve consumo
    select * into l from public.estoque_lotes
      where modulo = p_modulo and item_chave = p_item_chave and tipo <> 'sem_lote' and saldo < qtd_inicial
      order by data_entrada desc, criado_em desc limit 1 for update;
    if not found then
      select * into l from public.estoque_lotes where modulo = p_modulo and item_chave = p_item_chave
        order by data_entrada desc, criado_em desc limit 1 for update;
    end if;
    if found then
      update public.estoque_lotes set saldo = saldo - v_rest, atualizado_em = now() where id = l.id;
      insert into public.estoque_consumos (grupo_id, lote_id, modulo, item_chave, data, qtd, linha, custo_item, origem_tabela, origem_id, obs)
      values (v_grupo, l.id, p_modulo, p_item_chave, p_data, v_rest, p_linha, p_custo_item, p_origem_tabela, p_origem_id, p_obs);
      return v_grupo;
    end if;
    v_rest := v_rest;  -- sem lote nenhum: cai no sem_lote abaixo (saldo sobe)
  end if;

  if v_rest > 0 then
    for l in select * from public.estoque_lotes
             where modulo = p_modulo and item_chave = p_item_chave and tipo <> 'sem_lote' and saldo > 0
             order by data_entrada, criado_em for update loop
      exit when v_rest <= 0;
      v_q := least(v_rest, l.saldo);
      update public.estoque_lotes set saldo = saldo - v_q, atualizado_em = now() where id = l.id;
      insert into public.estoque_consumos (grupo_id, lote_id, modulo, item_chave, data, qtd, linha, custo_item, origem_tabela, origem_id, obs)
      values (v_grupo, l.id, p_modulo, p_item_chave, p_data, v_q, p_linha, p_custo_item, p_origem_tabela, p_origem_id, p_obs);
      v_rest := v_rest - v_q;
    end loop;
  end if;

  if v_rest <> 0 then
    -- faltou saldo: não trava, baixa no "sem lote" com o último custo conhecido
    select id into v_sem from public.estoque_lotes where modulo = p_modulo and item_chave = p_item_chave and tipo = 'sem_lote';
    if v_sem is null then
      select item_nome, unidade, custo_unit into v_ult from public.estoque_lotes
        where modulo = p_modulo and item_chave = p_item_chave and tipo <> 'sem_lote' and custo_unit is not null
        order by data_entrada desc, criado_em desc limit 1;
      insert into public.estoque_lotes (modulo, item_chave, item_nome, unidade, tipo, data_entrada, qtd_inicial, saldo, custo_unit, custo_status, custo_fonte)
      values (p_modulo, p_item_chave, v_ult.item_nome, v_ult.unidade, 'sem_lote', p_data, 0, 0, v_ult.custo_unit, 'provisorio',
              case when v_ult.custo_unit is null then 'sem lote — sem custo conhecido' else 'sem lote — último custo conhecido' end)
      returning id into v_sem;
    end if;
    update public.estoque_lotes set saldo = saldo - v_rest, atualizado_em = now() where id = v_sem;
    insert into public.estoque_consumos (grupo_id, lote_id, modulo, item_chave, data, qtd, linha, custo_item, origem_tabela, origem_id, obs)
    values (v_grupo, v_sem, p_modulo, p_item_chave, p_data, v_rest, p_linha, p_custo_item, p_origem_tabela, p_origem_id, p_obs);
  end if;
  return v_grupo;
end $$;

-- ── entrada nova regulariza o "sem lote" (consumo que ficou sem saldo vai pro lote) ──
create or replace function public.estoque_regularizar_sem_lote(p_modulo text, p_item_chave text)
returns integer language plpgsql as $$
declare n integer := 0; c record; l record; v_q numeric; v_sem uuid;
begin
  select id into v_sem from public.estoque_lotes where modulo = p_modulo and item_chave = p_item_chave and tipo = 'sem_lote' for update;
  if v_sem is null then return 0; end if;
  for c in select * from public.estoque_consumos where lote_id = v_sem and qtd > 0 order by data, criado_em loop
    for l in select * from public.estoque_lotes
             where modulo = p_modulo and item_chave = p_item_chave and tipo <> 'sem_lote' and saldo > 0
             order by data_entrada, criado_em for update loop
      exit when c.qtd <= 0;
      v_q := least(c.qtd, l.saldo);
      update public.estoque_lotes set saldo = saldo - v_q, atualizado_em = now() where id = l.id;
      update public.estoque_lotes set saldo = saldo + v_q, atualizado_em = now() where id = v_sem;
      insert into public.estoque_consumos (grupo_id, lote_id, modulo, item_chave, data, qtd, linha, custo_item, origem_tabela, origem_id, obs)
      values (c.grupo_id, l.id, c.modulo, c.item_chave, c.data, v_q, c.linha, c.custo_item, c.origem_tabela, c.origem_id, c.obs);
      c.qtd := c.qtd - v_q;
      n := n + 1;
    end loop;
    if c.qtd <= 0 then delete from public.estoque_consumos where id = c.id;
    else update public.estoque_consumos set qtd = c.qtd where id = c.id; end if;
  end loop;
  return n;
end $$;

create or replace function public.tg_estoque_lote_entrada()
returns trigger language plpgsql as $$
begin
  if new.tipo in ('entrada','saldo_inicial') and new.saldo > 0 then
    perform public.estoque_regularizar_sem_lote(new.modulo, new.item_chave);
  end if;
  return null;
end $$;
drop trigger if exists trg_estoque_lote_entrada on public.estoque_lotes;
create trigger trg_estoque_lote_entrada after insert on public.estoque_lotes
  for each row execute function public.tg_estoque_lote_entrada();

-- ── fonte única do Planejado × Realizado ──────────────────────────────────────────
create or replace view public.vw_custo_realizado with (security_invoker = true) as
select c.id, c.grupo_id, c.data, c.modulo, c.item_chave, coalesce(l.item_nome, c.item_chave) as item_nome, l.unidade,
       c.qtd, c.linha, c.custo_item, c.origem_tabela, c.origem_id, c.obs,
       l.id as lote_id, l.tipo as lote_tipo, l.data_entrada as lote_data, l.custo_unit, l.custo_status, l.custo_fonte,
       l.fornecedor, l.documento, l.origem_tabela as lote_origem_tabela, l.origem_id as lote_origem_id,
       round(c.qtd * coalesce(l.custo_unit, 0), 4) as valor
from public.estoque_consumos c
join public.estoque_lotes l on l.id = c.lote_id;
