create or replace function hd_kanban.bootstrap_admin_role()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if lower(new.email) = lower('apont.hdmedeiros@gmail.com') then
    new.raw_app_meta_data = coalesce(new.raw_app_meta_data, '{}'::jsonb)
      || jsonb_build_object('hd_role', 'ADMIN');
  end if;
  return new;
end;
$$;

revoke all on function hd_kanban.bootstrap_admin_role() from public, anon, authenticated;

drop trigger if exists hd_kanban_bootstrap_admin on auth.users;
create trigger hd_kanban_bootstrap_admin
before insert on auth.users
for each row execute function hd_kanban.bootstrap_admin_role();

