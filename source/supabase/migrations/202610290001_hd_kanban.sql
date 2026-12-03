create extension if not exists pgcrypto;

create schema if not exists hd_kanban;
grant usage on schema hd_kanban to authenticated, service_role;

create type hd_kanban.status_caixa as enum ('COMPRAR', 'ESTOQUE', 'COMPRADA');
create type hd_kanban.status_forno as enum ('FABRICAÇÃO', 'FINALIZADO');

create table hd_kanban.fornos (
  id uuid primary key default gen_random_uuid(),
  n_serie text not null unique,
  cliente text, modelo text, data_venda date, data_entrega date, prazo integer,
  bancada text, tensao text, controlador text, observacao text,
  status_caixa hd_kanban.status_caixa not null default 'COMPRAR',
  status_forno hd_kanban.status_forno not null default 'FABRICAÇÃO',
  source_id text, source_updated_at timestamptz, synced_at timestamptz not null default now(),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table hd_kanban.apontamentos (
  id uuid primary key default gen_random_uuid(),
  id_origem text not null unique, n_serie text not null,
  modelo_origem text, cliente_origem text, operacao text, operador text,
  data_hora timestamptz, hora_inicial timestamptz, hora_final timestamptz,
  tempo_perdido text, parcial text, observacao text, tempo_total text,
  row_hash text, source_updated_at timestamptz, synced_at timestamptz not null default now(),
  source_deleted boolean not null default false, deleted_at timestamptz, orphan boolean not null default false,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index apontamentos_n_serie_idx on hd_kanban.apontamentos(n_serie);
create index apontamentos_operacao_idx on hd_kanban.apontamentos(operacao);
create index apontamentos_data_hora_idx on hd_kanban.apontamentos(data_hora desc);
create index apontamentos_hora_final_idx on hd_kanban.apontamentos(hora_final);

create table hd_kanban.planejamento_kanban (
  id uuid primary key default gen_random_uuid(), n_serie text not null unique,
  prioridade integer not null default 0 check (prioridade between 0 and 3),
  ordem_coluna numeric not null default 0, prioridade_manual boolean not null default false,
  planejado_para date, proxima_operacao_planejada text, observacao_pcp text,
  bloqueado boolean not null default false, motivo_bloqueio text, updated_by uuid references auth.users(id),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table hd_kanban.historico_troca_serie (
  id uuid primary key default gen_random_uuid(), apontamento_id_origem text not null,
  n_serie_anterior text, n_serie_nova text, usuario_origem text, origem text not null,
  data_hora timestamptz not null default now(), payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create unique index historico_troca_unica_idx on hd_kanban.historico_troca_serie
  (apontamento_id_origem, n_serie_anterior, n_serie_nova, origem);

create table hd_kanban.sync_log (
  id uuid primary key default gen_random_uuid(), origem text, tipo text, status text,
  registros_lidos integer default 0, registros_inseridos integer default 0,
  registros_atualizados integer default 0, registros_ignorados integer default 0, erros integer default 0,
  mensagem text, detalhes jsonb not null default '{}'::jsonb,
  inicio timestamptz not null default now(), fim timestamptz, created_at timestamptz not null default now()
);

create table hd_kanban.operacoes (
  id uuid primary key default gen_random_uuid(), codigo text not null unique, nome text not null,
  ordem integer not null, ativo boolean not null default true, cor text not null default '#64748b',
  considerar_no_kanban boolean not null default true
);
insert into hd_kanban.operacoes(codigo,nome,ordem,cor) values
 ('A_PRODUZIR','A produzir',0,'#64748b'),('CORTE_MANTAS','Corte mantas',10,'#0ea5e9'),
 ('PREP','Preparação',20,'#8b5cf6'),('MONT_GERAL','Montagem geral',30,'#f59e0b'),
 ('MONT_ELETR','Montagem elétrica',40,'#ec4899'),('TESTE_ELETR','Teste elétrico',50,'#14b8a6'),
 ('ACAB','Acabamento',60,'#22c55e'),('FINALIZADO','Finalizado',70,'#15803d')
on conflict (codigo) do update set nome=excluded.nome, ordem=excluded.ordem, cor=excluded.cor;

create table hd_kanban.configuracoes (
  chave text primary key, valor jsonb not null, descricao text, updated_at timestamptz not null default now()
);
insert into hd_kanban.configuracoes values
 ('parado_atencao_horas','8','Horas sem movimentação para atenção',now()),
 ('parado_critico_horas','24','Horas sem movimentação para crítico',now())
on conflict (chave) do nothing;

create or replace function hd_kanban.set_updated_at() returns trigger language plpgsql as $$
begin new.updated_at=now(); return new; end $$;
create trigger fornos_updated before update on hd_kanban.fornos for each row execute function hd_kanban.set_updated_at();
create trigger apontamentos_updated before update on hd_kanban.apontamentos for each row execute function hd_kanban.set_updated_at();
create trigger planejamento_updated before update on hd_kanban.planejamento_kanban for each row execute function hd_kanban.set_updated_at();

create or replace view hd_kanban.kanban_fornos with (security_invoker=true) as
with aps as (
  select a.*,
    row_number() over(partition by n_serie order by coalesce(hora_final,hora_inicial,data_hora) desc nulls last) rn,
    count(*) filter(where hora_inicial is not null and hora_final is null) over(partition by n_serie) abertos
  from hd_kanban.apontamentos a where not source_deleted
), ultimo as (select * from aps where rn=1)
select f.n_serie,f.cliente,f.modelo,f.data_venda,f.data_entrega,f.prazo,f.bancada,f.tensao,
 f.controlador,f.observacao,f.status_caixa::text status_caixa,f.status_forno::text status_forno,
 case when f.status_forno='FINALIZADO' then 'FINALIZADO'
      when u.hora_inicial is not null and u.hora_final is null then u.operacao
      else coalesce(u.operacao,'A_PRODUZIR') end operacao_atual,
 u.operacao ultima_operacao_concluida,coalesce(u.hora_final,u.hora_inicial,u.data_hora) ultima_movimentacao,
 (coalesce(u.abertos,0)>0) apontamento_aberto,coalesce(u.abertos,0) apontamentos_abertos,
 u.operador operador_atual,u.hora_inicial hora_inicio_atual,
 case when f.data_entrega is null then null else f.data_entrega-current_date end dias_para_entrega,
 (f.data_entrega<current_date and f.status_forno<>'FINALIZADO') atrasado,
 coalesce(p.prioridade,0) prioridade,coalesce(p.ordem_coluna,0) ordem_coluna,p.planejado_para,
 p.proxima_operacao_planejada,p.observacao_pcp,coalesce(p.bloqueado,false) bloqueado,p.motivo_bloqueio,
 greatest(f.updated_at,coalesce(u.updated_at,f.updated_at),coalesce(p.updated_at,f.updated_at)) updated_at
from hd_kanban.fornos f left join ultimo u on u.n_serie=f.n_serie
left join hd_kanban.planejamento_kanban p on p.n_serie=f.n_serie;

alter table hd_kanban.fornos enable row level security;
alter table hd_kanban.apontamentos enable row level security;
alter table hd_kanban.planejamento_kanban enable row level security;
alter table hd_kanban.historico_troca_serie enable row level security;
alter table hd_kanban.sync_log enable row level security;
alter table hd_kanban.operacoes enable row level security;
alter table hd_kanban.configuracoes enable row level security;

revoke all on all tables in schema hd_kanban from anon, authenticated;
grant all on all tables in schema hd_kanban to service_role;
grant usage,select on all sequences in schema hd_kanban to service_role;
grant select on hd_kanban.fornos,hd_kanban.apontamentos,hd_kanban.planejamento_kanban,
 hd_kanban.historico_troca_serie,hd_kanban.operacoes,hd_kanban.configuracoes,hd_kanban.kanban_fornos to authenticated;
grant insert,update on hd_kanban.planejamento_kanban to authenticated;

create policy leitura_fornos on hd_kanban.fornos for select to authenticated using (true);
create policy leitura_apontamentos on hd_kanban.apontamentos for select to authenticated using (true);
create policy leitura_planejamento on hd_kanban.planejamento_kanban for select to authenticated using (true);
create policy grava_planejamento on hd_kanban.planejamento_kanban for insert to authenticated
 with check (coalesce(auth.jwt()->'app_metadata'->>'hd_role','CONSULTA') in ('ADMIN','PCP'));
create policy atualiza_planejamento on hd_kanban.planejamento_kanban for update to authenticated
 using (coalesce(auth.jwt()->'app_metadata'->>'hd_role','CONSULTA') in ('ADMIN','PCP'))
 with check (coalesce(auth.jwt()->'app_metadata'->>'hd_role','CONSULTA') in ('ADMIN','PCP'));
create policy leitura_historico on hd_kanban.historico_troca_serie for select to authenticated using (true);
create policy leitura_operacoes on hd_kanban.operacoes for select to authenticated using (true);
create policy leitura_config on hd_kanban.configuracoes for select to authenticated using (true);

do $$ begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='hd_kanban' and tablename='fornos') then
    alter publication supabase_realtime add table hd_kanban.fornos,hd_kanban.apontamentos,hd_kanban.planejamento_kanban;
  end if;
end $$;

