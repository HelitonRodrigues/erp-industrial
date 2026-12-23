-- 218 (23/12/2026) Produtos do FECHAMENTO DIÁRIO que não estavam cadastrados (todos com estoque zero na planilha).
-- Cópia do cadastro e da ficha técnica do "Branco 02" correspondente; a MP é a da cor (ALM-0472/0473/0474).
with novos(nome, modelo, mp) as (values
  ('Caulim 25kg - Branco 03','Caulim 25kg - Branco 02','ALM-0472'),
  ('Caulim 25kg - Creme 01', 'Caulim 25kg - Branco 02','ALM-0473'),
  ('Caulim 25kg - Creme 03', 'Caulim 25kg - Branco 02','ALM-0474'),
  ('Big Bag Caulim Branco 03','Big Bag Caulim Branco 02','ALM-0472'),
  ('Big Bag Caulim Creme 01', 'Big Bag Caulim Branco 02','ALM-0473'),
  ('Big Bag Caulim Creme 03', 'Big Bag Caulim Branco 02','ALM-0474')),
ins_p as (
  insert into produtos (nome, centro_custo, linhas, unidade, unidade_custom, emb_tipo, emb_qtd, capacidades, status, peso_saco, chilincado, peso_unidade_kg)
  select n.nome, p.centro_custo, p.linhas, p.unidade, p.unidade_custom, p.emb_tipo, p.emb_qtd, p.capacidades, 'ativo', p.peso_saco, p.chilincado, p.peso_unidade_kg
    from novos n join produtos p on p.nome = n.modelo
   where not exists (select 1 from produtos x where upper(x.nome) = upper(n.nome))
  returning nome)
insert into insumos_ficha (produto, insumo_id, qtd_por, base, perda_pct, tolerancia_pct, peso_unidade_kg, sacos_por_pallet, unidades_por_caixa, modo, usar_pallets_reais, usar_perda_op, ordem)
select n.nome,
       case when i.codigo = 'ALM-0471' then (select id from insumos where codigo = n.mp) else f.insumo_id end,
       f.qtd_por, f.base, f.perda_pct, f.tolerancia_pct, f.peso_unidade_kg, f.sacos_por_pallet, f.unidades_por_caixa, f.modo, f.usar_pallets_reais, f.usar_perda_op, f.ordem
  from novos n
  join ins_p on ins_p.nome = n.nome
  join insumos_ficha f on f.produto = n.modelo
  join insumos i on i.id = f.insumo_id;
