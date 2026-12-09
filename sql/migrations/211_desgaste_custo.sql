-- 211 — Custo real do desgaste (09/12/2026)
-- O jogo que entra no estoque do desgaste passa a guardar quanto custou e de
-- qual nota veio. O realizado (custo-precificacao) usa:
--   kg gastos ÷ massa útil × R$/peça do jogo montado
--   (jogo usado/sem valor → último jogo NOVO com valor da mesma peça → preço do plano)
alter table public.desgaste_estoque
  add column if not exists valor_total     numeric,   -- R$ do jogo inteiro (todas as peças)
  add column if not exists nota_fiscal     text,
  add column if not exists nf_entrada_item_id uuid;   -- nf_entrada_itens.id (quando veio da Entrada por NF)

comment on column public.desgaste_estoque.valor_total is 'R$ do jogo inteiro; R$/peça = valor_total / quantidade';
