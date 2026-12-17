-- 215 (17/12/2026) Liga itens de ordem antigos à Felisbina: IMPER PRO → VEDAMASSA, PU 40 FLEX → ORIGINAL PU40
begin;
create temp table _m(pat text, fel text) on commit drop;
insert into _m values ('ORIGINAL IMPER PRO 18L','VEDAMASSA 18L'),('ORIGINAL IMPER PRO 3,6L','VEDAMASSA 3,6L'),('ORIGINAL PU 40 FLEX - CINZA','ORIGINAL PU40 CINZA'),('ORIGINAL PU 40 FLEX - BRANCO','ORIGINAL PU40 BRANCO');
update romaneio_itens i set felis_item_id=f.id, produto_erp=f.nome||' (Felisbina)' from _m join felis_itens f on f.nome=_m.fel where i.produto=_m.pat and i.felis_item_id is null;
update carregamentos c set itens=(select jsonb_agg(case when m.fel is not null then e||jsonb_build_object('produto',m.fel||' (Felisbina)') else e end order by o) from jsonb_array_elements(c.itens) with ordinality t(e,o) left join _m m on m.pat=e->>'produto')
 where exists (select 1 from jsonb_array_elements(c.itens) e join _m on _m.pat=e->>'produto');
commit;
