-- 222 (24/12/2026) Faturado × Carregado — 🔗 Vincular: NF faturada em outro pedido (ex.: A01N8I)
-- passa a contar na linha da ordem (ex.: 028652 / A01N4G). Só conferência: não mexe em estoque, ordem, bipagem nem NF.
create table if not exists public.fat_vinculos(
  id uuid primary key default gen_random_uuid(),
  ordem text not null,
  pedido_ordem text not null,
  pedido_fat text not null,
  produto text not null,
  obs text,
  criado_por text,
  criado_em timestamptz default now(),
  unique(pedido_fat,produto));
alter table public.fat_vinculos enable row level security;
do $$ begin
  if not exists(select 1 from pg_policies where tablename='fat_vinculos' and policyname='baseline_authenticated_all') then
    create policy baseline_authenticated_all on public.fat_vinculos for all to authenticated using (true) with check (true);
  end if; end $$;
