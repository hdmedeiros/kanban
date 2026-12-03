import fs from 'node:fs';
import path from 'node:path';

const [backupDir, outputDir, oldUserId, newUserId] = process.argv.slice(2);
if (!backupDir || !outputDir || !oldUserId || !newUserId) {
  throw new Error('Uso: node import-supabase-backup.mjs <backup> <saida> <usuario-antigo> <usuario-novo>');
}

const priority = new Map([
  ['configuracoes', 10],
  ['operacoes', 20],
  ['fornos', 30],
  ['apontamentos', 40],
  ['cenarios_simulacao', 50],
  ['planejamento_kanban', 60],
  ['historico_planejamento', 70],
  ['lotes_producao', 80],
  ['lote_fornos', 90],
  ['alertas_pcp', 100],
  ['aprovacoes_planejamento', 110],
  ['auditoria_pcp', 120],
  ['snapshots_programacao_pcp', 130],
  ['historico_troca_serie', 140],
]);

function replaceUser(value) {
  if (value === oldUserId) return newUserId;
  if (Array.isArray(value)) return value.map(replaceUser);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, replaceUser(item)]));
  }
  return value;
}

fs.mkdirSync(outputDir, { recursive: true });
const files = fs.readdirSync(backupDir)
  .filter((name) => name.endsWith('.json') && name !== 'manifest.json')
  .map((name) => {
    const table = name.replace(/-page-\d+\.json$/, '');
    return { name, table, rank: priority.get(table) ?? 999 };
  })
  .sort((a, b) => a.rank - b.rank || a.name.localeCompare(b.name));

const manifest = [];
for (const [index, file] of files.entries()) {
  if (!priority.has(file.table)) throw new Error(`Tabela sem ordem segura: ${file.table}`);
  const input = JSON.parse(fs.readFileSync(path.join(backupDir, file.name), 'utf8'));
  const rows = replaceUser(input);
  const json = JSON.stringify(rows);
  if (json.includes('$hdk_data$')) throw new Error(`Delimitador SQL presente em ${file.name}`);
  const sql = [
    'begin;',
    `insert into hd_kanban.${file.table}`,
    `select * from jsonb_populate_recordset(null::hd_kanban.${file.table}, $hdk_data$${json}$hdk_data$::jsonb)`,
    'on conflict do nothing;',
    'commit;',
    '',
  ].join('\n');
  const outputName = `${String(index + 1).padStart(3, '0')}-${file.name.replace('.json', '.sql')}`;
  fs.writeFileSync(path.join(outputDir, outputName), sql, 'utf8');
  manifest.push({ file: outputName, table: file.table, rows: rows.length });
}

fs.writeFileSync(path.join(outputDir, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n', 'utf8');
console.log(JSON.stringify({ files: manifest.length, rows: manifest.reduce((sum, item) => sum + item.rows, 0) }));
