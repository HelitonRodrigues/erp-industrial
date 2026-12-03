-- 204 — Portaria: AMOSTRA despachada sem carregamento (03/12/2026)
-- Ordem que é só amostra (Correios, "AMOSTRA GRÁTIS"): o porteiro usa "📦 Registrar amostra", sobe a NF (PDF) de cada
-- cliente e despacha. A ordem fica FINALIZADA com amostra = true — sem fila, balança, carregamento, laudo ou estoque.
-- Cada pedido da ordem vira CARREGADO na Programação com origem 'amostra' (sai do "O que produzir" e dos atrasados).
-- Desfazer (amostra volta a false) devolve o que a amostra tinha marcado.
alter table romaneios add column if not exists amostra boolean not null default false;
alter table romaneios add column if not exists amostra_em timestamptz;
alter table romaneios add column if not exists amostra_por text;

create or replace function prog_romaneio_amostra() returns trigger language plpgsql security definer set search_path = public as $$
declare ped text; info jsonb;
begin
  if coalesce(old.amostra, false) and not coalesce(new.amostra, false) then
    update programacao_cargas set carregado = false, carregado_em = null, carregado_por = null, carregado_origem = null, portaria = null, updated_at = now()
     where carregado_origem = 'amostra' and not coalesce(carregado_manual, false) and portaria->>'ordem' = old.numero;
    update programacao_cargas set portaria = null, updated_at = now() where portaria->>'amostra' = 'true' and portaria->>'ordem' = old.numero;
    return new;
  end if;
  if not coalesce(new.amostra, false) or coalesce(old.amostra, false) then return new; end if;
  for ped in select distinct upper(substring(btrim(i.pedido) from '^[A-Za-z0-9]+'))
               from romaneio_itens i where i.romaneio_id = new.id and coalesce(btrim(i.pedido), '') <> '' loop
    if ped is null or ped = '' then continue; end if;
    select jsonb_strip_nulls(jsonb_build_object('amostra', true, 'ordem', new.numero, 'saida', coalesce(new.amostra_em, now()), 'por', new.amostra_por,
             'nfs', (select jsonb_agg(distinct n.numero) from portaria_nfs n where n.ordem = new.numero
                      and upper(coalesce(n.pedido, '')) like '%' || ped || '%'))) into info;
    update programacao_cargas p set
      portaria = info,
      carregado = case when p.carregado_manual then p.carregado else true end,
      carregado_em = case when p.carregado_manual or (p.carregado and p.carregado_origem not in ('salescode', 'planilha')) then p.carregado_em
                          else coalesce(new.amostra_em, now()) end,
      carregado_origem = case when p.carregado_manual or (p.carregado and p.carregado_origem not in ('salescode', 'planilha')) then p.carregado_origem
                              else 'amostra' end,
      carregado_por = case when p.carregado_manual or (p.carregado and p.carregado_origem not in ('salescode', 'planilha')) then p.carregado_por
                           else 'Amostra · ordem ' || new.numero || coalesce(' · ' || new.amostra_por, '') end,
      updated_at = now()
     where p.pedido = ped;
  end loop;
  return new;
end $$;

create or replace trigger tg_prog_romaneio_amostra after update of amostra on romaneios
  for each row execute function prog_romaneio_amostra();
