-- 217 (21/12/2026) Restaura os pallets que o laboratório já tinha aprovado (auditoria PALLETS/APPROVE)
-- e que o totem_alocar apagou e recriou como 'pendente' (ver 216).
update producao_pallets
   set status='aprovado',
       responsavel_lab='Milton Gomes Neto (restaurado — aprovação original na auditoria)',
       atualizado_em=now()
 where status='pendente'
   and codigo in ('EMI-20261203-12F-P053','EMI-20261203-12F-P054',
                  'EMI-20261210-12F-P012','EMI-20261210-12F-P013','EMI-20261210-12F-P017',
                  'EMI-20261210-C67-P007')
returning codigo, produto, status;
