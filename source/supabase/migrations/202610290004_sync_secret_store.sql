create table hd_kanban.integracao_segredos (
  nome text primary key,
  valor_sha256 text not null,
  updated_at timestamptz not null default now()
);

alter table hd_kanban.integracao_segredos enable row level security;
revoke all on hd_kanban.integracao_segredos from public, anon, authenticated;
grant all on hd_kanban.integracao_segredos to service_role;

