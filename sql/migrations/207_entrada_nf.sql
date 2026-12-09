-- 207 — Entrada de NF (etapa 6): uma nota → vários pedidos/solicitações, parcial,
-- entrada avulsa, e o custo de cada item chegando no Planejado × Realizado.
--   nf_entradas            : cabeçalho da nota (1 por NF lançada)
--   nf_entrada_itens       : cada item da nota, com destino (estoque | aplicado direto),
--                            natureza, centro de custo, linha e item de custo do plano
--   nf_item_alocacoes      : quanto de cada item foi para cada pedido/solicitação
--   custo_mapa_natureza    : natureza de custo → item do plano (custo-precificacao)
--   custo_mapa_centro      : centro de custo (prefixo do código) → linha de produção
--   vw_custo_nf            : custo realizado dos itens APLICADOS DIRETO (entra na data da NF)
-- Material que vai para estoque continua com custo na SAÍDA do almoxarifado.

create table if not exists public.nf_entradas (
  id             uuid primary key default gen_random_uuid(),
  numero         text not null,
  serie          text,
  chave          text,
  fornecedor_id  uuid,
  fornecedor_nome text,
  data_emissao   date,
  data_entrada   date not null default current_date,
  valor_produtos numeric default 0,
  desconto       numeric default 0,
  frete          numeric default 0,
  valor_total    numeric default 0,
  status         text not null default 'lancada' check (status in ('lancada','cancelada')),
  obs            text,
  recebido_por   text,
  criado_em      timestamptz not null default now()
);
create index if not exists nf_entradas_num_idx on public.nf_entradas (numero, fornecedor_nome);

create table if not exists public.nf_entrada_itens (
  id               uuid primary key default gen_random_uuid(),
  nf_id            uuid not null references public.nf_entradas(id) on delete cascade,
  item_id          text,                 -- id no cadastro (almoxarifado / insumos / epi_cadastro)
  item_tipo        text,                 -- almox | insumo | epi
  nome             text not null,
  unidade          text,
  qtd              numeric not null default 0,
  valor_unit       numeric default 0,
  valor_total      numeric default 0,    -- já com o rateio de frete/desconto da nota
  destino          text not null default 'estoque' check (destino in ('estoque','aplicado')),
  natureza_id      uuid,
  natureza_nome    text,
  centro_custo_id  uuid,
  centro_custo_nome text,
  linha            text,
  custo_item       text,                 -- item do plano (custo-precificacao)
  obs              text,
  criado_em        timestamptz not null default now()
);
create index if not exists nf_entrada_itens_nf_idx on public.nf_entrada_itens (nf_id);

create table if not exists public.nf_item_alocacoes (
  id             uuid primary key default gen_random_uuid(),
  nf_item_id     uuid not null references public.nf_entrada_itens(id) on delete cascade,
  pedido_id      uuid,
  solicitacao_id uuid,                   -- compras_solicitacoes.id
  recebimento_id uuid,                   -- compras_recebimentos.id gerado
  qtd            numeric not null default 0,
  criado_em      timestamptz not null default now()
);
create index if not exists nf_item_aloc_item_idx on public.nf_item_alocacoes (nf_item_id);
create index if not exists nf_item_aloc_ped_idx on public.nf_item_alocacoes (pedido_id);

create table if not exists public.custo_mapa_natureza (
  natureza_codigo text primary key,
  custo_item      text not null,
  obs             text
);
create table if not exists public.custo_mapa_centro (
  centro_prefixo text primary key,       -- casa pelo começo do código (101030 = Moinho 3 e equipamentos)
  linha          text not null
);

alter table public.nf_entradas enable row level security;
alter table public.nf_entrada_itens enable row level security;
alter table public.nf_item_alocacoes enable row level security;
alter table public.custo_mapa_natureza enable row level security;
alter table public.custo_mapa_centro enable row level security;
do $$ declare t text; begin
  foreach t in array array['nf_entradas','nf_entrada_itens','nf_item_alocacoes','custo_mapa_natureza','custo_mapa_centro'] loop
    execute format('drop policy if exists baseline_authenticated_all on public.%I', t);
    execute format('create policy baseline_authenticated_all on public.%I for all to authenticated using (true) with check (true)', t);
  end loop;
end $$;

-- centros de custo → linhas (confirmado pelo Heliton em 09/12/2026)
insert into public.custo_mapa_centro (centro_prefixo, linha) values
  ('101020', 'Linha 2'),     -- MOINHO 2 e equipamentos M2
  ('101030', 'Linha 3'),     -- MOINHO 3 e equipamentos M3
  ('102010', 'Emitec'),      -- MOINHO 5 e equipamentos M5
  ('103010', 'Longa Vida')   -- MOINHO 7 e equipamentos M7
on conflict (centro_prefixo) do update set linha = excluded.linha;

-- naturezas → itens do plano
insert into public.custo_mapa_natureza (natureza_codigo, custo_item, obs) values
  ('201111000', 'manutfab',    'MANUTENCAO FABRICA'),
  ('201111001', 'manutfab',    'FABRICA - MANUTENCAO MECANICA'),
  ('201111002', 'manutelet',   'FABRICA - MANUTENCAO ELETRICA'),
  ('201111003', 'manutfab',    'FABRICA - MANUTENCAO PNEUMATICA'),
  ('201110600', 'manutmaq',    'MANUTENCAO DE MAQUINAS'),
  ('201212400', 'manutmaq',    'MANUTENCAO DE EQUIPAMENTOS'),
  ('MAN-CORR',  'manutmaq',    'Manutenção Corretiva'),
  ('MAN-PREV',  'manutmaq',    'Manutenção Preventiva'),
  ('MAN-PECA',  'manutmaq',    'Peças e Componentes'),
  ('MAN-TERC',  'manutfab',    'Serviço Terceirizado'),
  ('201211302', 'maqequip',    'MAQUINAS E EQUIPAMENTOS'),
  ('201110700', 'matconsumo',  'MATERIAL DE CONSUMO'),
  ('201220301', 'matconsumo',  'MATERIAL DE CONSUMO (adm)'),
  ('201110702', 'matconsumo',  'MC - REVESTIMENTO'),
  ('201110704', 'matconsumo',  'MC - MATERIAL FIXACAO'),
  ('201110701', 'martelo',     'MC - MARTELO'),
  ('201110703', 'filtromanga', 'MC - FILTRO MANGA'),
  ('203500000', 'epi',         'EPI'),
  ('EPI-PROT',  'epi',         'EPI de Proteção'),
  ('EPI-UNIF',  'epi',         'Uniforme e Vestuário'),
  ('201110500', 'lenha',       'LENHA'),
  ('INS-LENHA', 'lenha',       'Lenha / Combustível'),
  ('201110300', 'diesel',      'MP OLEO DIESEL'),
  ('LOG-COMB',  'diesel',      'Combustível Frota'),
  ('201220600', 'refeicao',    'RESTAURANTE'),
  ('201110100', 'energia',     'PROD - ENERGIA'),
  ('201210400', 'energia',     'ENERGIA'),
  ('GER-UTIL',  'energia',     'Utilidades (água/energia)'),
  ('201220315', 'adm_geral',   'DESPESAS GERAIS'),
  ('GER-OUTROS','adm_geral',   'Outros')
on conflict (natureza_codigo) do update set custo_item = excluded.custo_item, obs = excluded.obs;

-- linha de um centro de custo (pelo código do centro)
create or replace function public.custo_linha_do_centro(p_centro uuid)
returns text language sql stable as $$
  select m.linha from public.centros_custo c join public.custo_mapa_centro m on c.codigo like m.centro_prefixo || '%'
  where c.id = p_centro order by length(m.centro_prefixo) desc limit 1;
$$;
create or replace function public.custo_item_da_natureza(p_natureza uuid)
returns text language sql stable as $$
  select m.custo_item from public.naturezas_custo n join public.custo_mapa_natureza m on m.natureza_codigo = n.codigo where n.id = p_natureza;
$$;

-- custo dos itens aplicados direto (sem passar pelo estoque): entra na data da NF
create or replace view public.vw_custo_nf with (security_invoker = true) as
select i.id, e.id as nf_id, e.numero as nf_numero, e.fornecedor_nome, e.data_entrada as data, e.data_emissao,
       i.item_id, i.nome, i.unidade, i.qtd, i.valor_unit, i.valor_total as valor,
       i.natureza_nome, i.centro_custo_nome,
       coalesce(i.linha, public.custo_linha_do_centro(i.centro_custo_id)) as linha,
       coalesce(i.custo_item, public.custo_item_da_natureza(i.natureza_id)) as custo_item,
       (select string_agg(distinct coalesce(p.numero::text, ''), ', ') from public.nf_item_alocacoes a left join public.compras_pedidos p on p.id = a.pedido_id where a.nf_item_id = i.id) as pedidos
from public.nf_entrada_itens i
join public.nf_entradas e on e.id = i.nf_id
where e.status = 'lancada' and i.destino = 'aplicado';
