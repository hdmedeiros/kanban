# Migração de ambiente — dezembro de 2026

## Destino

- GitHub: `hdmedeiros/kanban`
- Supabase: `kpprxqsbkjkbqrxnvkwe`
- Endpoint público: `https://kpprxqsbkjkbqrxnvkwe.supabase.co`

O frontend usa somente a chave publicável. Chaves secretas e `service_role` não pertencem ao repositório nem ao build do navegador.

## Ordem de implantação

1. Aplicar todas as migrations versionadas em `source/supabase/migrations`, na ordem nominal.
2. Conferir RLS, grants, views `security_invoker` e advisors.
3. Transferir somente dados de negócio do projeto anterior, preservando UUIDs e dependências.
4. Não transferir `sync_log`, filas concluídas ou marcadores incrementais antigos.
5. Transferir o hash de `integracao_segredos` ou configurar um novo token antes de publicar a Edge Function.
6. Publicar `sync-hd-medeiros` com `verify_jwt=false`, pois a função valida o token dedicado no cabeçalho.
7. Criar o usuário administrador e confirmar `app_metadata.hd_role=ADMIN`.
8. Publicar o build no GitHub Pages e atualizar as propriedades do Apps Script para a nova URL da Edge Function.
9. Executar reconciliação completa e confirmar zero IDs de origem ausentes.

## Dados preservados no projeto anterior

Na última leitura disponível: 331 fornos, 5.444 apontamentos, 87 planejamentos, 45 lotes e 102 vínculos de lotes. A transferência não deve modificar ou excluir o projeto anterior.

## Economia do plano gratuito

- Não migrar os logs históricos de sincronização.
- Manter UPSERT condicional por hash e lotes SQL.
- Manter reconciliação retomável e fila seletiva.
- Não habilitar polling adicional no frontend.
- Usar o painel de saúde somente sob demanda administrativa.


