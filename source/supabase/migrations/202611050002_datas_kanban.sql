create or replace view hd_kanban.kanban_fornos
with (security_invoker = true)
as
with aps as (
  select
    a.*,
    row_number() over (
      partition by a.n_serie
      order by coalesce(a.data_hora, a.hora_final, a.hora_inicial) desc nulls last
    ) as rn,
    count(*) filter (
      where a.hora_inicial is not null and a.hora_final is null
    ) over (partition by a.n_serie) as abertos
  from hd_kanban.apontamentos a
  where not a.source_deleted
),
ultimo as (
  select * from aps where rn = 1
),
finalizacao as (
  select
    a.n_serie,
    max(a.data_hora) filter (
      where upper(trim(a.operacao)) like 'ACAB%'
        and a.hora_inicial is not null
        and a.hora_final is not null
    ) as data_finalizacao
  from hd_kanban.apontamentos a
  where not a.source_deleted
  group by a.n_serie
)
select
  f.n_serie,
  f.cliente,
  f.modelo,
  f.data_venda,
  f.data_entrega,
  f.prazo,
  f.bancada,
  f.tensao,
  f.controlador,
  f.observacao,
  f.status_caixa::text as status_caixa,
  f.status_forno::text as status_forno,
  case
    when f.status_forno = 'FINALIZADO'::hd_kanban.status_forno then 'FINALIZADO'
    when u.hora_inicial is not null and u.hora_final is null then u.operacao
    else coalesce(u.operacao, 'A_PRODUZIR')
  end as operacao_atual,
  u.operacao as ultima_operacao_concluida,
  coalesce(u.data_hora, u.hora_final, u.hora_inicial) as ultima_movimentacao,
  coalesce(u.abertos, 0) > 0 as apontamento_aberto,
  coalesce(u.abertos, 0) as apontamentos_abertos,
  u.operador as operador_atual,
  u.hora_inicial as hora_inicio_atual,
  case when f.data_entrega is null then null else f.data_entrega - current_date end as dias_para_entrega,
  f.data_entrega < current_date and f.status_forno <> 'FINALIZADO'::hd_kanban.status_forno as atrasado,
  coalesce(p.prioridade, 0) as prioridade,
  coalesce(p.ordem_coluna, 0) as ordem_coluna,
  p.planejado_para,
  p.proxima_operacao_planejada,
  p.observacao_pcp,
  coalesce(p.bloqueado, false) as bloqueado,
  p.motivo_bloqueio,
  greatest(f.updated_at, coalesce(u.updated_at, f.updated_at), coalesce(p.updated_at, f.updated_at)) as updated_at,
  fin.data_finalizacao
from hd_kanban.fornos f
left join ultimo u on u.n_serie = f.n_serie
left join hd_kanban.planejamento_kanban p on p.n_serie = f.n_serie
left join finalizacao fin on fin.n_serie = f.n_serie;

