-- 219 (23/12/2026) Horas alimentando SEM ensaque (por linha e turno; a OP guarda a parte dela).
-- Sai do denominador do sc/h e da meta da eficiência; a disponibilidade não muda (o moinho estava rodando).
alter table public.producao add column if not exists h_sem_ensaque numeric not null default 0;
comment on column public.producao.h_sem_ensaque is 'Horas da linha alimentando SEM ensaque no turno (moinho rodando, sem saco saindo). Sai do denominador do sc/h e da meta da eficiência; a disponibilidade não muda.';
