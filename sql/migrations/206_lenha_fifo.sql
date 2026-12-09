-- 206 — Lenha no FIFO (etapa 4, piloto da base de lotes da 205)
-- Começa em 01/12/2026: o estoque de LENHA em 30/11 (1.845,696 m³) vira UM lote de saldo
-- inicial a R$ 140,00/m³ (informado pelo Heliton, definitivo). Daí em diante:
--   • cada recebimento de lenha (lenha_recebimentos, ativo, data >= 01/12) = 1 lote
--       custo 🟡 provisório = preço do m³ do cadastro do fornecedor
--                           → senão o preço do último fechamento desse fornecedor
--       custo 🟢 definitivo  = preço do fechamento, quando o recebimento entra num fechamento
--   • cada movimento de LENHA em insumos_movimentos (data >= 01/12) baixa FIFO:
--       consumo/perda/saída = baixa; ajuste/entrada manual = volta para o lote (sinal invertido)
--       entrada origem LENHA não baixa (é o próprio recebimento, que já é lote)
--   • recebimento cancelado/apagado: o lote sai e os consumos que estavam nele são rebaixados
-- Nada muda nas telas nem trava operador: tudo por trigger, depois que o registro já foi gravado.

-- ── remove um lote rebaixando os consumos que estavam nele ──────────────────────
create or replace function public.estoque_lote_remover(p_lote uuid)
returns integer language plpgsql as $$
declare r record; n integer := 0; v_mod text; v_item text;
begin
  select modulo, item_chave into v_mod, v_item from public.estoque_lotes where id = p_lote;
  if v_mod is null then return 0; end if;
  create temp table if not exists _rebaixar (origem_tabela text, origem_id text, qtd numeric, data date, linha text, custo_item text, obs text) on commit drop;
  delete from _rebaixar;
  insert into _rebaixar
    select c.origem_tabela, c.origem_id, sum(c.qtd), min(c.data), max(c.linha), max(c.custo_item), max(c.obs)
    from public.estoque_consumos c
    where (c.origem_tabela, c.origem_id) in (select origem_tabela, origem_id from public.estoque_consumos where lote_id = p_lote and origem_tabela is not null)
    group by c.origem_tabela, c.origem_id;
  for r in select * from _rebaixar loop perform public.estoque_estornar(r.origem_tabela, r.origem_id); end loop;
  delete from public.estoque_consumos where lote_id = p_lote;   -- sobra só consumo sem origem (não deveria haver)
  delete from public.estoque_lotes where id = p_lote;
  for r in select * from _rebaixar order by data loop
    perform public.estoque_baixar_fifo(v_mod, v_item, r.qtd, r.data, r.linha, r.custo_item, r.origem_tabela, r.origem_id, r.obs);
    n := n + 1;
  end loop;
  return n;
end $$;

-- ── custo provisório de um fornecedor de lenha ──────────────────────────────────
create or replace function public.lenha_custo_provisorio(p_fornecedor_id uuid, p_fornecedor_nome text, out custo numeric, out fonte text)
language plpgsql stable as $$
begin
  select f.preco_m3 into custo from public.lenha_fornecedores f where f.id = p_fornecedor_id and coalesce(f.preco_m3, 0) > 0;
  if custo is not null then fonte := 'preço do m³ do cadastro do fornecedor'; return; end if;
  select fe.preco_m3, 'preço do último fechamento do fornecedor (' || fe.numero || ')' into custo, fonte
    from public.lenha_fechamentos fe
    where coalesce(fe.preco_m3, 0) > 0
      and (fe.fornecedor_id = p_fornecedor_id or (p_fornecedor_nome is not null and fe.fornecedor_nome = p_fornecedor_nome))
    order by fe.periodo_fim desc nulls last, fe.created_at desc limit 1;
  if custo is null then fonte := 'sem preço: fornecedor sem preço do m³ e sem fechamento anterior'; end if;
end $$;

-- ── recebimento → lote ──────────────────────────────────────────────────────────
create or replace function public.lenha_sync_lote(p_rec uuid)
returns void language plpgsql as $$
declare
  r public.lenha_recebimentos%rowtype;
  v_lote uuid;
  fe_preco numeric; fe_num text; fe_nf text; fe_status text;
  pv_custo numeric; pv_fonte text;
  v_custo numeric; v_status text; v_fonte text; v_doc text;
begin
  select * into r from public.lenha_recebimentos where id = p_rec;
  select id into v_lote from public.estoque_lotes where origem_tabela = 'lenha_recebimentos' and origem_id = p_rec::text;
  if r.id is null or r.status is distinct from 'ativo' or r.data < date '2026-12-01' or coalesce(r.volume_m3, 0) <= 0 then
    if v_lote is not null then perform public.estoque_lote_remover(v_lote); end if;
    return;
  end if;
  if r.fechamento_id is not null then
    select preco_m3, numero, nf_numero, status into fe_preco, fe_num, fe_nf, fe_status from public.lenha_fechamentos where id = r.fechamento_id;
  end if;
  if coalesce(fe_preco, 0) > 0 and coalesce(fe_status, '') not in ('cancelado', 'excluido') then
    v_custo := fe_preco; v_status := 'definitivo';
    v_fonte := 'fechamento ' || coalesce(fe_num, '') || coalesce(' · NF ' || fe_nf, ' · NF pendente');
    v_doc := coalesce(fe_nf, fe_num);
  else
    select custo, fonte into pv_custo, pv_fonte from public.lenha_custo_provisorio(r.fornecedor_id, r.fornecedor_nome);
    v_custo := pv_custo; v_status := 'provisorio'; v_fonte := pv_fonte; v_doc := r.numero;
  end if;
  if v_lote is null then
    insert into public.estoque_lotes (modulo, item_chave, item_nome, unidade, tipo, data_entrada, qtd_inicial, saldo,
        custo_unit, custo_status, custo_fonte, fornecedor, documento, origem_tabela, origem_id, obs)
    values ('lenha', 'lenha', 'Lenha', 'm³', 'entrada', r.data, r.volume_m3, r.volume_m3,
        v_custo, v_status, v_fonte, r.fornecedor_nome, v_doc, 'lenha_recebimentos', p_rec::text, 'recebimento ' || coalesce(r.numero, ''));
  else
    update public.estoque_lotes set
      data_entrada = r.data,
      saldo = saldo + (r.volume_m3 - qtd_inicial),
      qtd_inicial = r.volume_m3,
      custo_unit = v_custo, custo_status = v_status, custo_fonte = v_fonte,
      fornecedor = r.fornecedor_nome, documento = v_doc, atualizado_em = now()
    where id = v_lote;
  end if;
end $$;

create or replace function public.tg_lenha_receb_lote()
returns trigger language plpgsql as $$
begin
  perform public.lenha_sync_lote(coalesce(new.id, old.id));
  return null;
end $$;
drop trigger if exists trg_lenha_receb_lote on public.lenha_recebimentos;
create trigger trg_lenha_receb_lote after insert or update or delete on public.lenha_recebimentos
  for each row execute function public.tg_lenha_receb_lote();

-- fechamento muda preço / NF / status → recalcula os lotes dos recebimentos dele
create or replace function public.tg_lenha_fech_lote()
returns trigger language plpgsql as $$
declare x record;
begin
  for x in select id from public.lenha_recebimentos where fechamento_id = coalesce(new.id, old.id) loop
    perform public.lenha_sync_lote(x.id);
  end loop;
  return null;
end $$;
drop trigger if exists trg_lenha_fech_lote on public.lenha_fechamentos;
create trigger trg_lenha_fech_lote after insert or update or delete on public.lenha_fechamentos
  for each row execute function public.tg_lenha_fech_lote();

-- ── movimento de LENHA → baixa FIFO ─────────────────────────────────────────────
create or replace function public.lenha_sync_consumo(p_mov uuid)
returns void language plpgsql as $$
declare
  m public.insumos_movimentos%rowtype;
  v_lenha uuid; v_q numeric; v_linha text; v_txt text; v_i integer;
begin
  select * into m from public.insumos_movimentos where id = p_mov;
  select id into v_lenha from public.insumos where nome = 'LENHA' limit 1;
  if m.id is null or m.insumo_id is distinct from v_lenha or m.data < date '2026-12-01'
     or (m.tipo = 'entrada' and m.origem = 'LENHA')
     or coalesce(m.motivo, '') ilike 'saldo inicial%' or coalesce(m.quantidade, 0) = 0 then
    perform public.estoque_estornar('insumos_movimentos', p_mov::text);
    return;
  end if;
  v_q := case when m.tipo in ('consumo', 'perda', 'saida') then m.quantidade else -m.quantidade end;
  if m.origem = 'OP' then
    select linha into v_linha from public.producao where op_numero = m.origem_id limit 1;
  else
    v_txt := coalesce(m.obs, '');
    v_i := length(v_txt) - position('—' in reverse(v_txt)) + 1;   -- último "—"
    if position('—' in v_txt) > 0 then v_linha := nullif(trim(substr(v_txt, v_i + 1)), ''); end if;
  end if;
  perform public.estoque_baixar_fifo('lenha', 'lenha', v_q, m.data, v_linha, 'lenha', 'insumos_movimentos', p_mov::text,
    coalesce(m.origem, '') || coalesce(' ' || m.origem_id, '') || coalesce(' · ' || m.motivo, ''));
end $$;

create or replace function public.tg_lenha_mov_consumo()
returns trigger language plpgsql as $$
declare v_lenha uuid;
begin
  select id into v_lenha from public.insumos where nome = 'LENHA' limit 1;
  if tg_op = 'DELETE' then
    if old.insumo_id = v_lenha then perform public.estoque_estornar('insumos_movimentos', old.id::text); end if;
    return null;
  end if;
  if new.insumo_id = v_lenha or (tg_op = 'UPDATE' and old.insumo_id = v_lenha) then
    perform public.lenha_sync_consumo(new.id);
  end if;
  return null;
end $$;
drop trigger if exists trg_lenha_mov_consumo on public.insumos_movimentos;
create trigger trg_lenha_mov_consumo after insert or update or delete on public.insumos_movimentos
  for each row execute function public.tg_lenha_mov_consumo();

-- ── carga: saldo inicial 30/11 + recebimentos e movimentos de dezembro ─────────
do $$
declare x record;
begin
  if not exists (select 1 from public.estoque_lotes where modulo = 'lenha' and tipo = 'saldo_inicial') then
    insert into public.estoque_lotes (modulo, item_chave, item_nome, unidade, tipo, data_entrada, qtd_inicial, saldo,
        custo_unit, custo_status, custo_fonte, documento, obs)
    values ('lenha', 'lenha', 'Lenha', 'm³', 'saldo_inicial', date '2026-11-30', 1845.696, 1845.696,
        140, 'definitivo', 'saldo inicial 30/11/2026 — R$ 140,00/m³ informado', 'saldo inicial',
        'estoque de LENHA em 30/11/2026 pelo insumos_movimentos');
  end if;
  for x in select id from public.lenha_recebimentos where data >= date '2026-12-01' order by data, created_at loop
    perform public.lenha_sync_lote(x.id);
  end loop;
  for x in select m.id from public.insumos_movimentos m join public.insumos i on i.id = m.insumo_id
           where i.nome = 'LENHA' and m.data >= date '2026-12-01' order by m.data, m.criado_em loop
    perform public.lenha_sync_consumo(x.id);
  end loop;
end $$;
