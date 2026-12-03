-- Expõe o schema operacional ao Data API sem ampliar permissões de tabela.
-- Grants e RLS permanecem definidos nas migrations específicas de cada objeto.
alter role authenticator
  set pgrst.db_schemas = 'public,graphql_public,hd_kanban';

notify pgrst, 'reload schema';
notify pgrst, 'reload config';
