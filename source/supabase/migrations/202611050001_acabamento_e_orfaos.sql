create or replace function hd_kanban.tem_acabamento_fechado(p_n_serie text)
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
       and regexp_replace(upper(coalesce(a.operacao, '')), '[^A-Z0-9]', '', 'g') = 'ACAB'
       and a.hora_inicial is not null
       and a.hora_final is not null
  );
$$;

create or replace function hd_kanban.forcar_forno_finalizado()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if hd_kanban.tem_acabamento_fechado(new.n_serie) then
    new.status_forno := 'FINALIZADO'::hd_kanban.status_forno;
  end if;
  return new;
end;
$$;

drop trigger if exists fornos_acabamento_finalizado on hd_kanban.fornos;
create trigger fornos_acabamento_finalizado
before insert or update of n_serie, status_forno
on hd_kanban.fornos
for each row execute function hd_kanban.forcar_forno_finalizado();

create or replace function hd_kanban.finalizar_forno_por_apontamento()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not new.source_deleted
     and regexp_replace(upper(coalesce(new.operacao, '')), '[^A-Z0-9]', '', 'g') = 'ACAB'
     and new.hora_inicial is not null
     and new.hora_final is not null then
    update hd_kanban.fornos
       set status_forno = 'FINALIZADO'::hd_kanban.status_forno
     where n_serie = new.n_serie
       and status_forno is distinct from 'FINALIZADO'::hd_kanban.status_forno;
  end if;
  return new;
end;
$$;

drop trigger if exists apontamentos_acabamento_finalizado on hd_kanban.apontamentos;
create trigger apontamentos_acabamento_finalizado
after insert or update of n_serie, operacao, hora_inicial, hora_final, source_deleted
on hd_kanban.apontamentos
for each row execute function hd_kanban.finalizar_forno_por_apontamento();

create or replace function hd_kanban.definir_apontamento_orfao()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.orphan := not exists (
    select 1 from hd_kanban.fornos f where f.n_serie = new.n_serie
  );
  return new;
end;
$$;

drop trigger if exists apontamentos_definir_orfao on hd_kanban.apontamentos;
create trigger apontamentos_definir_orfao
before insert or update of n_serie
on hd_kanban.apontamentos
for each row execute function hd_kanban.definir_apontamento_orfao();

create or replace function hd_kanban.reconciliar_orfaos_por_forno()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update hd_kanban.apontamentos set orphan = false where n_serie = new.n_serie and orphan;
  if tg_op = 'UPDATE' and old.n_serie is distinct from new.n_serie then
    update hd_kanban.apontamentos a
       set orphan = not exists (select 1 from hd_kanban.fornos f where f.n_serie = old.n_serie)
     where a.n_serie = old.n_serie;
  end if;
  return new;
end;
$$;

drop trigger if exists fornos_reconciliar_orfaos on hd_kanban.fornos;
create trigger fornos_reconciliar_orfaos
after insert or update of n_serie
on hd_kanban.fornos
for each row execute function hd_kanban.reconciliar_orfaos_por_forno();

update hd_kanban.apontamentos a
   set orphan = not exists (
     select 1 from hd_kanban.fornos f where f.n_serie = a.n_serie
   );

update hd_kanban.fornos f
   set status_forno = 'FINALIZADO'::hd_kanban.status_forno
 where hd_kanban.tem_acabamento_fechado(f.n_serie)
   and status_forno is distinct from 'FINALIZADO'::hd_kanban.status_forno;

revoke execute on function hd_kanban.tem_acabamento_fechado(text) from public, anon, authenticated;
revoke execute on function hd_kanban.forcar_forno_finalizado() from public, anon, authenticated;
revoke execute on function hd_kanban.finalizar_forno_por_apontamento() from public, anon, authenticated;
revoke execute on function hd_kanban.definir_apontamento_orfao() from public, anon, authenticated;
revoke execute on function hd_kanban.reconciliar_orfaos_por_forno() from public, anon, authenticated;
revoke execute on function hd_kanban.tem_montagem_geral(text) from public, anon, authenticated;
revoke execute on function hd_kanban.forcar_caixa_comprada_no_forno() from public, anon, authenticated;
revoke execute on function hd_kanban.marcar_caixa_comprada_por_apontamento() from public, anon, authenticated;

