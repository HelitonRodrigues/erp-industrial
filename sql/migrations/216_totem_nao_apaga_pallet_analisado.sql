-- 216 (21/12/2026) Laboratório: material já aprovado voltava como "pendente".
-- Causa: totem_alocar(), disparado a cada INSERT/UPDATE/DELETE em producao, redistribui os rótulos
-- do dia entre as OPs. Enquanto as OPs do dia ainda não estavam todas lançadas (ou numa edição que
-- reduzia sacos), os rótulos "a mais" de dias antigos tinham o pallet APAGADO — inclusive pallet
-- aprovado pelo laboratório. Quando a OP seguinte entrava, o rótulo ganhava um pallet NOVO com
-- status 'pendente' → o lab via de novo o que já tinha aprovado.
-- Correção: pallet já julgado (aprovado/reprovado/em decisão ou com responsável do lab) ou com
-- laudo nunca é apagado — só fica sem OP (a_conferir) e volta para a OP certa com o status preservado.
create or replace function public.totem_alocar(p_dia date, p_linha text, p_produto text)
returns void language plpgsql as $$
declare r record; lab record; v_need int; v_eq text; v_ids uuid[]; v_i int := 1; v_lab uuid; v_pal uuid; v_usados uuid[] := '{}';
begin
  perform pg_advisory_xact_lock(hashtext('rotulo|'||p_dia||'|'||p_linha||'|'||p_produto));
  select array_agg(id order by numero) into v_ids from rotulos_impressos where dia=p_dia and linha=p_linha and produto=p_produto and not avulso and descartado_em is null;
  if v_ids is null then return; end if;
  for r in select id, turno, equipe, produtos_op from producao
           where data=p_dia and linha=p_linha
           order by case when turno like '3%' then 0 when turno like '1%' then 1 when turno like '2%' then 2 else 3 end, created_at loop
    select coalesce(sum((pl->>'qtd')::int),0) into v_need
      from jsonb_array_elements(case when jsonb_typeof(r.produtos_op)='array' then r.produtos_op else '[]'::jsonb end) it,
           jsonb_array_elements(case when jsonb_typeof(it->'pallets')='array' then it->'pallets' else '[]'::jsonb end) pl
     where it->>'produto' = p_produto;
    continue when v_need <= 0;
    v_eq := (select string_agg(x, ', ') from jsonb_array_elements_text(case when jsonb_typeof(r.equipe)='array' then r.equipe else '[]'::jsonb end) x);
    while v_need > 0 and v_i <= array_length(v_ids,1) loop
      v_lab := v_ids[v_i];
      select * into lab from rotulos_impressos where id=v_lab;
      if lab.pallet_id is not null and exists (select 1 from producao_pallets where id=lab.pallet_id) then
        update producao_pallets set lancamento_id=r.id, turno=r.turno, equipe=v_eq, a_conferir=false where id=lab.pallet_id;
      else
        insert into producao_pallets (data,linha,turno,produto,numero,status,codigo,lancamento_id,equipe,rotulo_id)
        values (lab.dia,lab.linha,r.turno,lab.produto,lab.numero,'pendente',lab.codigo,r.id,v_eq,lab.id) returning id into v_pal;
        update rotulos_impressos set pallet_id=v_pal where id=lab.id;
      end if;
      v_usados := v_usados || v_lab; v_i := v_i+1; v_need := v_need-1;
    end loop;
  end loop;
  for lab in select * from rotulos_impressos where id = any(v_ids) and not (id = any(v_usados)) and pallet_id is not null loop
    if lab.lido
       or exists (select 1 from producao_pallets where id=lab.pallet_id
                  and (estoque_status in ('carregado','expedido') or carregado_em is not null
                       or status in ('aprovado','reprovado','aguardando_decisao')
                       or responsavel_lab is not null or laudo_id is not null)) then
      update producao_pallets set lancamento_id=null, a_conferir=true where id=lab.pallet_id;
    elsif lab.dia >= (now() at time zone 'America/Sao_Paulo')::date - 1 then
      update producao_pallets set lancamento_id=null where id=lab.pallet_id;
    else
      delete from producao_pallets where id=lab.pallet_id;
    end if;
  end loop;
end $$;
