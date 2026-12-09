-- 212 — Diesel no FIFO (etapa 9 do plano de custo) — começa em 01/12/2026
-- Cada BOMBA é um estoque separado (S10 e S500): item_chave = id da bomba.
--   • abastecimento_entradas → 1 lote por entrada
--       custo = valor_litro (ou valor_danfe ÷ litros); sem preço → preço da bomba
--       🟡 provisório = entrada por PEDIDO (sem nº de NF) ou sem preço
--       🟢 definitivo = tem nº de NF e preço. Editar a entrada e pôr a NF → vira definitivo.
--   • abastecimento_registros → baixa FIFO da bomba
--       custo_item 'diesel' (frota) / 'dieselterc' (terceiro); sem linha → a precificação
--       divide pela tonelagem de cada linha (mesma regra de antes, agora com o R$ real do lote)
--   • saldo de 30/11 de cada bomba = as últimas entradas antes de 01/12 que ainda estão no
--     tanque (FIFO de trás pra frente). Esses lotes continuam ligados à entrada de origem:
--     quando a NF de um pedido de novembro chegar, o custo deles também vira definitivo.
-- Colunas novas: pedido_numero (separa pedido de NF) e arquivos (PDF/XML da nota).

alter table public.abastecimento_entradas
  add column if not exists pedido_numero text,
  add column if not exists arquivos jsonb not null default '[]'::jsonb;

-- "PEDIDO: Nº 12840/2026" que estava no campo da NF vai para pedido_numero
update public.abastecimento_entradas
   set pedido_numero = trim(regexp_replace(nf, '^\s*PEDIDO\s*:?\s*(N[ºo°]\s*)?', '', 'i')), nf = null
 where nf ~* '^\s*PEDIDO' and pedido_numero is null;

-- ── custo de uma entrada ────────────────────────────────────────────────────────
create or replace function public.diesel_custo_entrada(e public.abastecimento_entradas,
  out custo numeric, out status text, out fonte text, out doc text)
language plpgsql stable as $$
declare v_nf text := nullif(trim(coalesce(e.nf, '')), ''); v_bomba numeric;
begin
  if v_nf ~ '^[0.\s-]*$' then v_nf := null; end if;               -- "000.000.000" não é NF
  custo := coalesce(nullif(e.valor_litro, 0), case when coalesce(e.litros, 0) > 0 and coalesce(e.valor_danfe, 0) > 0 then e.valor_danfe / e.litros end);
  if custo is null then
    select nullif(valor_litro, 0) into v_bomba from public.abastecimento_bombas where id = e.bomba_id;
    custo := v_bomba; status := 'provisorio';
    fonte := case when v_bomba is null then 'sem preço na entrada nem na bomba' else 'sem preço na entrada — preço da bomba' end;
  elsif v_nf is not null then
    status := 'definitivo'; fonte := 'NF ' || v_nf;
  else
    status := 'provisorio'; fonte := 'pedido ' || coalesce(e.pedido_numero, 's/ nº') || ' — aguardando NF';
  end if;
  doc := coalesce('NF ' || v_nf, 'pedido ' || e.pedido_numero);
end $$;

-- ── entrada → lote ──────────────────────────────────────────────────────────────
create or replace function public.diesel_sync_lote(p_ent uuid)
returns void language plpgsql as $$
declare e public.abastecimento_entradas%rowtype; c record; v_bomba text;
        v_id uuid; v_tipo text; v_chave text;
begin
  select * into e from public.abastecimento_entradas where id = p_ent;
  select id, tipo, item_chave into v_id, v_tipo, v_chave from public.estoque_lotes
   where origem_tabela = 'abastecimento_entradas' and origem_id = p_ent::text;
  if e.id is null or coalesce(e.litros, 0) <= 0 or e.bomba_id is null then
    if v_id is not null and v_tipo = 'entrada' then perform public.estoque_lote_remover(v_id); end if;
    return;
  end if;
  select * into c from public.diesel_custo_entrada(e);
  if v_id is not null then
    if v_tipo = 'entrada' and v_chave <> e.bomba_id::text then   -- trocou de bomba: refaz
      perform public.estoque_lote_remover(v_id);
      v_id := null;
    else
      -- lote de saldo inicial (entrada de novembro): só o custo acompanha a entrada
      update public.estoque_lotes set custo_unit = c.custo, custo_status = c.status, custo_fonte = c.fonte,
             fornecedor = e.fornecedor, documento = c.doc, atualizado_em = now(),
             data_entrada = case when tipo = 'entrada' then e.data else data_entrada end,
             saldo = case when tipo = 'entrada' then saldo + (e.litros - qtd_inicial) else saldo end,
             qtd_inicial = case when tipo = 'entrada' then e.litros else qtd_inicial end
       where id = v_id;
      return;
    end if;
  end if;
  if e.data < date '2026-12-01' then return; end if;
  select nome into v_bomba from public.abastecimento_bombas where id = e.bomba_id;
  insert into public.estoque_lotes (modulo, item_chave, item_nome, unidade, tipo, data_entrada, qtd_inicial, saldo,
      custo_unit, custo_status, custo_fonte, fornecedor, documento, origem_tabela, origem_id, obs)
  values ('diesel', e.bomba_id::text, coalesce(v_bomba, 'Diesel'), 'L', 'entrada', e.data, e.litros, e.litros,
      c.custo, c.status, c.fonte, e.fornecedor, c.doc, 'abastecimento_entradas', p_ent::text, 'entrada de diesel');
end $$;

create or replace function public.tg_diesel_ent_lote()
returns trigger language plpgsql as $$
begin
  perform public.diesel_sync_lote(coalesce(new.id, old.id));
  return null;
end $$;
drop trigger if exists trg_diesel_ent_lote on public.abastecimento_entradas;
create trigger trg_diesel_ent_lote after insert or update or delete on public.abastecimento_entradas
  for each row execute function public.tg_diesel_ent_lote();

-- ── abastecimento → baixa FIFO ──────────────────────────────────────────────────
create or replace function public.diesel_sync_consumo(p_reg uuid)
returns void language plpgsql as $$
declare r public.abastecimento_registros%rowtype; v_dia date;
begin
  select * into r from public.abastecimento_registros where id = p_reg;
  v_dia := (r.data at time zone 'America/Sao_Paulo')::date;
  if r.id is null or r.bomba_id is null or coalesce(r.litros, 0) = 0 or v_dia < date '2026-12-01' then
    perform public.estoque_estornar('abastecimento_registros', p_reg::text);
    return;
  end if;
  perform public.estoque_baixar_fifo('diesel', r.bomba_id::text, r.litros, v_dia, null,
    case when r.tipo_veiculo = 'terceiro' then 'dieselterc' else 'diesel' end,
    'abastecimento_registros', p_reg::text,
    coalesce(nullif(r.veiculo_nome, ''), r.terceiro_nome, 'veículo') || coalesce(' · ' || nullif(r.veiculo_placa, ''), '')
      || case when r.tipo_veiculo = 'terceiro' then ' (terceiro' || coalesce(': ' || nullif(r.terceiro_nome, ''), '') || ')' else '' end);
end $$;

create or replace function public.tg_diesel_reg_consumo()
returns trigger language plpgsql as $$
begin
  if tg_op = 'DELETE' then perform public.estoque_estornar('abastecimento_registros', old.id::text); return null; end if;
  perform public.diesel_sync_consumo(new.id);
  return null;
end $$;
drop trigger if exists trg_diesel_reg_consumo on public.abastecimento_registros;
create trigger trg_diesel_reg_consumo after insert or update or delete on public.abastecimento_registros
  for each row execute function public.tg_diesel_reg_consumo();

-- ── carga: saldo de 30/11 por bomba + entradas e abastecimentos de dezembro ─────
do $$
declare b record; e public.abastecimento_entradas%rowtype; v_saldo numeric; v_q numeric; c record; x record;
begin
  if exists (select 1 from public.estoque_lotes where modulo = 'diesel') then return; end if;
  for b in select * from public.abastecimento_bombas where ativo is not false loop
    -- saldo em 30/11 = nível de hoje − entradas de dez + abastecimentos de dez
    v_saldo := coalesce(b.litros_atual, 0)
      - coalesce((select sum(litros) from public.abastecimento_entradas where bomba_id = b.id and data >= date '2026-12-01'), 0)
      + coalesce((select sum(litros) from public.abastecimento_registros where bomba_id = b.id and (data at time zone 'America/Sao_Paulo')::date >= date '2026-12-01'), 0);
    for e in select * from public.abastecimento_entradas where bomba_id = b.id and data < date '2026-12-01' and coalesce(litros, 0) > 0
             order by data desc, created_at desc loop
      exit when v_saldo <= 0.0001;
      v_q := least(v_saldo, e.litros);
      select * into c from public.diesel_custo_entrada(e);
      insert into public.estoque_lotes (modulo, item_chave, item_nome, unidade, tipo, data_entrada, qtd_inicial, saldo,
          custo_unit, custo_status, custo_fonte, fornecedor, documento, origem_tabela, origem_id, obs)
      values ('diesel', b.id::text, b.nome, 'L', 'saldo_inicial', e.data, v_q, v_q,
          c.custo, c.status, c.fonte, e.fornecedor, c.doc, 'abastecimento_entradas', e.id::text,
          'saldo em 30/11/2026 — ' || round(v_q, 1) || ' L ainda no tanque desta entrada');
      v_saldo := v_saldo - v_q;
    end loop;
  end loop;
  for x in select id from public.abastecimento_entradas where data >= date '2026-12-01' order by data, created_at loop
    perform public.diesel_sync_lote(x.id);
  end loop;
  for x in select id from public.abastecimento_registros where (data at time zone 'America/Sao_Paulo')::date >= date '2026-12-01' order by data, created_at loop
    perform public.diesel_sync_consumo(x.id);
  end loop;
end $$;
