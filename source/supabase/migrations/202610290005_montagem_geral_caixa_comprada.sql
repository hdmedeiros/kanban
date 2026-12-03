create or replace function hd_kanban.tem_montagem_geral(p_n_serie text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from hd_kanban.apontamentos a
    where a.n_serie = p_n_serie
      and not a.source_deleted
      and regexp_replace(upper(coalesce(a.operacao, '')), '[^A-Z0-9]', '', 'g') = 'MONTGERAL'
  );
$$;

create or replace function hd_kanban.forcar_caixa_comprada_no_forno()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if hd_kanban.tem_montagem_geral(new.n_serie) then
    new.status_caixa := 'COMPRADA'::hd_kanban.status_caixa;
  end if;
  return new;
end;
$$;

drop trigger if exists fornos_montagem_geral_caixa on hd_kanban.fornos;
create trigger fornos_montagem_geral_caixa
before insert or update of n_serie, status_caixa
on hd_kanban.fornos
for each row execute function hd_kanban.forcar_caixa_comprada_no_forno();

create or replace function hd_kanban.marcar_caixa_comprada_por_apontamento()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not new.source_deleted
     and regexp_replace(upper(coalesce(new.operacao, '')), '[^A-Z0-9]', '', 'g') = 'MONTGERAL' then
    update hd_kanban.fornos
       set status_caixa = 'COMPRADA'::hd_kanban.status_caixa
     where n_serie = new.n_serie
       and status_caixa is distinct from 'COMPRADA'::hd_kanban.status_caixa;
  end if;
  return new;
end;
$$;

drop trigger if exists apontamentos_montagem_geral_caixa on hd_kanban.apontamentos;
create trigger apontamentos_montagem_geral_caixa
after insert or update of n_serie, operacao, source_deleted
on hd_kanban.apontamentos
for each row execute function hd_kanban.marcar_caixa_comprada_por_apontamento();

update hd_kanban.fornos f
   set status_caixa = 'COMPRADA'::hd_kanban.status_caixa
 where hd_kanban.tem_montagem_geral(f.n_serie)
   and f.status_caixa is distinct from 'COMPRADA'::hd_kanban.status_caixa;


