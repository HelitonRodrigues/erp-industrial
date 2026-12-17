-- 215 (17/12/2026) Liga itens de ordem antigos à Felisbina: IMPER PRO → VEDAMASSA, PU 40 FLEX → ORIGINAL PU40
-- (sem tabela temporária: o editor do Supabase não segura temp table entre comandos)
with m(pat,fel) as (values ('ORIGINAL IMPER PRO 18L','VEDAMASSA 18L'),('ORIGINAL IMPER PRO 3,6L','VEDAMASSA 3,6L'),('ORIGINAL PU 40 FLEX - CINZA','ORIGINAL PU40 CINZA'),('ORIGINAL PU 40 FLEX - BRANCO','ORIGINAL PU40 BRANCO')),
u1 as (update romaneio_itens i set felis_item_id=f.id, produto_erp=f.nome||' (Felisbina)' from m join felis_itens f on f.nome=m.fel where i.produto=m.pat and i.felis_item_id is null returning i.id),
u2 as (update carregamentos c set itens=(select jsonb_agg(case when m.fel is not null then e||jsonb_build_object('produto',m.fel||' (Felisbina)') else e end order by o) from jsonb_array_elements(c.itens) with ordinality t(e,o) left join m on m.pat=e->>'produto')
 where exists (select 1 from jsonb_array_elements(c.itens) e join m on m.pat=e->>'produto') returning c.id)
select (select count(*) from u1) itens_ordem, (select count(*) from u2) carregamentos;
