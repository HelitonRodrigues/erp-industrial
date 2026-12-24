-- 221 (24/12/2026) Faturado × Carregado (faturado-carregado.html)
-- Faturamento do Protheus importado (planilha do portal) + de-para de produto + ocorrências + organização dos produtos.
create table if not exists public.fat_importacoes(
  id uuid primary key default gen_random_uuid(), arquivo text, periodo_ini date, periodo_fim date,
  linhas int, nfs int, novas int, canceladas int, importado_por text, importado_em timestamptz default now());
create table if not exists public.fat_nf_itens(
  id uuid primary key default gen_random_uuid(), importacao_id uuid references public.fat_importacoes(id) on delete set null,
  chave text not null unique,            -- NF + item ("000085347 - 03/01")
  nf text not null, item text, pedido text, ped_base text, emissao date, emissao_ped date, cnpj text, cliente text, cidade text,
  produto text, tes int, qtde numeric, vl_venda numeric, vl_bruto numeric, cond_pag text, representante text,
  placa text, motorista text, data_saida date, peso_liq numeric,
  ativo boolean not null default true, cancelada_em timestamptz, primeira_vez timestamptz default now(), atualizado_em timestamptz default now());
create index if not exists fat_nf_itens_emissao on public.fat_nf_itens(emissao);
create index if not exists fat_nf_itens_ped on public.fat_nf_itens(ped_base);
create table if not exists public.fat_depara(
  produto_protheus text primary key, produto_erp text not null,
  conv text not null default 'un',       -- un | t_bag | t_bag1250 | t_sc25 | t_sc20 | t (granel)
  atualizado_por text, atualizado_em timestamptz default now());
create table if not exists public.fat_ocorrencias(
  id uuid primary key default gen_random_uuid(), ordem text not null default '', pedido text not null, produto text not null,
  acao text, responsavel text, prazo date, descricao text, status text not null default 'aberta', auto boolean not null default false,
  historico jsonb not null default '[]', criado_por text, criado_em timestamptz default now(), atualizado_em timestamptz default now(),
  unique(ordem,pedido,produto));
create table if not exists public.fat_org(
  tipo text not null, chave text not null, familia text, pos int, atualizado_em timestamptz default now(), primary key(tipo,chave));
do $$ declare t text; begin
  foreach t in array array['fat_importacoes','fat_nf_itens','fat_depara','fat_ocorrencias','fat_org'] loop
    execute format('alter table public.%I enable row level security',t);
    if not exists(select 1 from pg_policies where tablename=t and policyname='baseline_authenticated_all') then
      execute format('create policy baseline_authenticated_all on public.%I for all to authenticated using (true) with check (true)',t);
    end if;
  end loop; end $$;
insert into public.fat_depara(produto_protheus,produto_erp,conv) values
  ('ADITIVO PLASTIFICANTE - LIGA ORIGINAL 50G','LIGA ORIGINAL 50g (Felisbina)','un'),
  ('ADITIVO PLASTIFICANTE - SIKAL MAX 50G','SIKALMAX 50g (Felisbina)','un'),
  ('ADITIVO PLASTIFICANTE LIQUIDO 1L - SIKAL','SIKAL 1L (Felisbina)','un'),
  ('CAULIM BIG BAG - CREME 2','Big Bag Caulim Creme 02','t_bag'),
  ('CAULIM BIG BAG 1.250 KG – BRANCO','Big Bag Caulim Branco 01 1250kg','t_bag1250'),
  ('CAULIM BIG BAG RECICLADO – BRANCO','Big Bag Caulim Branco 01','t_bag'),
  ('CAULIM BIG BAG – BRANCO','Big Bag Caulim Branco 01','t_bag'),
  ('CAULIM BIG BAG – BRANCO 2','Big Bag Caulim Branco 02','t_bag'),
  ('CAULIM BIG BAG – CINZA','Big Bag Caulim Cinza','t_bag'),
  ('CAULIM BIG BAG – AMARELO N.C','Big Bag Caulim Brasil Minas','t_bag'),
  ('CAULIM ENSACADO 20 KG','Caulim 20kg - Creme 02','t_sc20'),
  ('CAULIM ENSACADO 25 KG - CREME 2','Caulim 25kg - Creme 02','t_sc25'),
  ('CAULIM ENSACADO 25 KG – BRANCO','Caulim 25kg - Branco 01','t_sc25'),
  ('CAULIM ENSACADO 25 KG – BRANCO (INDUSTRIAL)','Caulim 25kg - Branco 01','t_sc25'),
  ('CAULIM GRANEL – CINZA','Caulim Granel – Cinza (DSM)','t'),
  ('GEOPLUS CONCENTRADO','Geoplus Concentrado 10kg','un'),
  ('LIGA ORIGINAL COM IMPERMEABILIZANTE','Liga Concentrado c/ Impermeabilizante 10kg','un'),
  ('LIGA ORIGINAL CONCENTRADO','Liga Concentrado 10kg','un'),
  ('LIGA ORIGINAL STAND POUCH','STAND POUNCH 10 DOSES (Felisbina)','un'),
  ('MICROSILICATO ENSACADO - LIGA ORIGINAL','Liga Original 20kg','un'),
  ('MICROSILICATO GEO PLUS SC','GeoPlus 20Kg','un'),
  ('ORIGINAL ACQUABLOCK 18L','ORIGINAL ACQUABLOCK 18L','un'),
  ('ORIGINAL ADES INSTANTANEO 20G','ADESIVO INSTANTANEO 20G (Felisbina)','un'),
  ('ORIGINAL BETUMEX 18L','BETUMEX 18L (Felisbina)','un'),
  ('ORIGINAL BETUMEX 3,6L','BETUMEX 3,6L (Felisbina)','un'),
  ('ORIGINAL ELASTOMIC EMBORRACHADA 18L - CONCRETO','ORIGINAL ELASTOMIC PREMIUM 18L CONCRETO','un'),
  ('ORIGINAL LIGA AD 1L','LIGA AD 1L (Felisbina)','un'),
  ('ORIGINAL PRO CHAPISTEC 1,8L','CHAPISTEC 1,8L (Felisbina)','un'),
  ('ORIGINAL PRO CHAPISTEC 18L','CHAPISTEC 18L (Felisbina)','un'),
  ('ORIGINAL PRO CHAPISTEC 3,6L','CHAPISTEC 3,6L (Felisbina)','un'),
  ('ORIGINAL PRO LIGA AD 18L','LIGA AD 18L (Felisbina)','un'),
  ('ORIGINAL PRO LIGA AD 3,6L','LIGA AD 3,6L (Felisbina)','un'),
  ('ORIGINAL PRO TOPDRY BALDRAME','ORIGINAL TOPDRY BALDRAME (Felisbina)','un'),
  ('ORIGINAL PRO TOPDRY LAJE','ORIGINAL TOPDRY LAJE (Felisbina)','un'),
  ('ORIGINAL PRO TOPDRY PISCINA','ORIGINAL TOPDRY PISCINA (Felisbina)','un'),
  ('ORIGINAL PRO TOPDRY RODAPE','ORIGINAL TOPDRY RODAPÉ (Felisbina)','un'),
  ('ORIGINAL PRO VEDAMASSA 18L','VEDAMASSA 18L (Felisbina)','un'),
  ('ORIGINAL PRO VEDAMASSA 1L','VEDA MASSA 1L (Felisbina)','un'),
  ('ORIGINAL PRO VEDAMASSA 3,6L','VEDAMASSA 3,6L (Felisbina)','un'),
  ('ORIGINAL PU 40 FLEX - BRANCO','ORIGINAL PU40 BRANCO (Felisbina)','un'),
  ('ORIGINAL PU 40 FLEX - CINZA','ORIGINAL PU40 CINZA (Felisbina)','un'),
  ('SIKAL CONCENTRADO','Sikal Concentrado 10kg','un'),
  ('SIKAL LIQUIDO 5L','SIKAL 5L (Felisbina)','un'),
  ('MASSA ACRILICA ORIGINAL 5KG','MASSA ACRILICA ORIGINAL 5KG','un'),
  ('ORIGINAL ELASTOMIC EMBORRACHADA 18L - GRIS','ORIGINAL ELASTOMIC EMBORRACHADA 18L - GRIS','un'),
  ('ORIGINAL IMPER PRO 3,6L','ORIGINAL IMPER PRO 3,6L','un'),
  ('ORIGINAL IMPER PRO 18L','ORIGINAL IMPER PRO 18L','un')
on conflict (produto_protheus) do nothing;
