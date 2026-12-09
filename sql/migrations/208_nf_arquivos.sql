-- 208 — Nota fiscal anexada (PDF/imagem/XML) e "Entradas do mês" no Planejado × Realizado
--   nf_entradas.arquivos     : [{path, nome, tipo}] no bucket privado 'documentos' (notas/<nf_id>/...)
--   nf_entradas.cnpj         : CNPJ do emitente (vem do XML)
--   nf_entrada_itens.texto_nota : descrição do item como está na nota (xProd do XML)
--   vw_entradas_nf           : TODO item de nota lançado (estoque e aplicado), com item do plano,
--                              linha e os arquivos da nota — é a coluna "Entradas" ao lado do consumo.
alter table public.nf_entradas add column if not exists arquivos jsonb not null default '[]'::jsonb;
alter table public.nf_entradas add column if not exists cnpj text;
alter table public.nf_entrada_itens add column if not exists texto_nota text;

create or replace view public.vw_entradas_nf with (security_invoker = true) as
select i.id, e.id as nf_id, e.numero as nf_numero, e.serie, e.fornecedor_nome, e.cnpj, e.data_entrada as data, e.data_emissao,
       e.valor_total as nf_valor_total, e.arquivos,
       i.item_id, i.item_tipo, i.nome, i.texto_nota, i.unidade, i.qtd, i.valor_unit, i.valor_total as valor, i.destino,
       i.natureza_nome, i.centro_custo_nome,
       coalesce(i.linha, public.custo_linha_do_centro(i.centro_custo_id)) as linha,
       coalesce(i.custo_item, public.custo_item_da_natureza(i.natureza_id)) as custo_item,
       (select string_agg(distinct coalesce(p.numero::text, ''), ', ') from public.nf_item_alocacoes a left join public.compras_pedidos p on p.id = a.pedido_id where a.nf_item_id = i.id) as pedidos
from public.nf_entrada_itens i
join public.nf_entradas e on e.id = i.nf_id
where e.status = 'lancada';
