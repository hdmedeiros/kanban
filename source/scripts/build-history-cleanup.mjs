import fs from 'node:fs';

const [backupFile, checkFile, cleanupFile] = process.argv.slice(2);
if (!backupFile || !checkFile || !cleanupFile) throw new Error('Informe backup, consulta e limpeza.');
const rows = JSON.parse(fs.readFileSync(backupFile, 'utf8'));
const ids = rows.map(({ id }) => `'${id}'::uuid`).join(',');
const predicate = `id not in (${ids})`;
fs.writeFileSync(checkFile,
  `select count(*) total,min(alterado_em) inicio,max(alterado_em) fim,` +
  `jsonb_agg(distinct justificativa) justificativas ` +
  `from hd_kanban.historico_planejamento where ${predicate};\n`, 'utf8');
fs.writeFileSync(cleanupFile,
  `begin; delete from hd_kanban.historico_planejamento where ${predicate}; commit;\n`, 'utf8');
