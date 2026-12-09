-- 210 — Saída do almoxarifado no custo realizado (material que foi para o ESTOQUE)
-- O custo do material de estoque entra quando ele SAI: natureza (tipo de gasto → item do
-- plano) e centro de custo (→ linha). Saída sem natureza usa a natureza da última entrada
-- do mesmo item. Valor = quantidade × valor unitário gravado na saída (custo do cadastro).
-- Saída vinculada à produção (ficha técnica) fica de fora: é insumo direto, já contado pela OP.
create or replace view public.vw_custo_almox_saida with (security_invoker = true) as
with s as (
  select m.*,
         coalesce(m.natureza_id, (select e.natureza_id from public.almoxarifado_movimentos e
                                   where e.insumo_id = m.insumo_id and e.tipo = 'entrada' and e.natureza_id is not null
                                   order by e.data desc, e.created_at desc limit 1)) as nat_id
  from public.almoxarifado_movimentos m
  where m.tipo = 'saida'
    and coalesce(m.op_referencia, '') not ilike 'OP-%'   -- vinculada à produção: insumo direto, já contado pela OP
)
select s.id, null::uuid as nf_id, s.numero_doc as nf_numero, coalesce(s.fornecedor_destino, s.responsavel) as fornecedor_nome,
       s.data, s.insumo_id::text as item_id, a.nome, a.unidade, s.quantidade as qtd,
       coalesce(s.valor_unitario, a.custo_unitario, 0) as valor_unit,
       round(s.quantidade * coalesce(s.valor_unitario, a.custo_unitario, 0), 2) as valor,
       case when n.id is null then null else n.codigo || ' - ' || n.nome end as natureza_nome,
       case when c.id is null then null else c.codigo || ' - ' || c.nome end as centro_custo_nome,
       public.custo_linha_do_centro(case when s.centro_custo_id ~* '^[0-9a-f-]{36}$' then s.centro_custo_id::uuid end) as linha,
       public.custo_item_da_natureza(case when s.nat_id ~* '^[0-9a-f-]{36}$' then s.nat_id::uuid end) as custo_item,
       null::text as pedidos,
       'saida'::text as origem,
       (s.natureza_id is null and s.nat_id is not null) as natureza_sugerida
from s
left join public.almoxarifado a on a.id = s.insumo_id
left join public.naturezas_custo n on n.id::text = s.nat_id          -- natureza_id e centro_custo_id são TEXT em almoxarifado_movimentos
left join public.centros_custo c on c.id::text = s.centro_custo_id;
