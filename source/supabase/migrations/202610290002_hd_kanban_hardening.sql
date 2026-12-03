alter function hd_kanban.set_updated_at() set search_path = '';

create index if not exists planejamento_updated_by_idx
  on hd_kanban.planejamento_kanban(updated_by);

drop policy if exists grava_planejamento on hd_kanban.planejamento_kanban;
drop policy if exists atualiza_planejamento on hd_kanban.planejamento_kanban;

create policy grava_planejamento on hd_kanban.planejamento_kanban
  for insert to authenticated
  with check (
    coalesce((select auth.jwt())->'app_metadata'->>'hd_role','CONSULTA') in ('ADMIN','PCP')
  );

create policy atualiza_planejamento on hd_kanban.planejamento_kanban
  for update to authenticated
  using (
    coalesce((select auth.jwt())->'app_metadata'->>'hd_role','CONSULTA') in ('ADMIN','PCP')
  )
  with check (
    coalesce((select auth.jwt())->'app_metadata'->>'hd_role','CONSULTA') in ('ADMIN','PCP')
  );

grant select on hd_kanban.sync_log to authenticated;
create policy admin_le_sync_log on hd_kanban.sync_log
  for select to authenticated
  using (
    coalesce((select auth.jwt())->'app_metadata'->>'hd_role','CONSULTA') = 'ADMIN'
  );

