const fs = require('node:fs');
const sql = require('mssql');
const database = 'BranchlineDemo';
const config = {
  server: process.env.DB_HOST,
  user: 'sa',
  password: process.env.MSSQL_SA_PASSWORD,
  options: { encrypt: true, trustServerCertificate: true },
  requestTimeout: 90000,
};
async function runFile(pool, file) {
  console.log('Applying', file);
  const source = fs.readFileSync(file, 'utf8').replaceAll('GitHosting', database);
  for (const batch of source.split(/^GO\s*$/gim)) {
    if (batch.trim()) await pool.request().batch(batch);
  }
}
async function init() {
  const password = process.env.DB_PASSWORD;
  if (!password || password.length > 128 || password.length < 16)
    throw Error('Use scripts/setup.cjs to generate passwords.');
  const master = await new sql.ConnectionPool({ ...config, database: 'master' }).connect();
  try {
    const found = (await master.request().query("SELECT DB_ID('BranchlineDemo') AS id")).recordset[0].id;
    if (found) {
      const ready = await master
        .request()
        .query(
          "SELECT OBJECT_ID('BranchlineDemo.hosting.compare_refs') AS id, SUSER_ID('branchline_reader') AS reader",
        );
      if (!ready.recordset[0].id || !ready.recordset[0].reader)
        throw Error('Incomplete demo database. Inspect setup before retrying.');
    } else {
      await runFile(master, '00_create_database.sql');
    }
    const db = await new sql.ConnectionPool({ ...config, database }).connect();
    try {
      if (found) {
        await runFile(db, 'scripts/rename-demo.sql');
      } else {
        for (const file of [
          '01_tables.sql',
          '02_functions.sql',
          '03_triggers.sql',
          '04_procedures.sql',
          '05_security.sql',
          '06_seed.sql',
        ]) {
          await runFile(db, file);
        }
      }
      await runFile(db, '07_review_gate.sql');
      if (!found) await runFile(db, '08_demo_history.sql');
      await runFile(db, '09_explorer.sql');
      await runFile(db, '10_views.sql');
      if (!found) {
        await master.request().input('password', sql.NVarChar(128), password).query(`
        DECLARE @cmd nvarchar(500)=N'CREATE LOGIN branchline_reader WITH PASSWORD='+QUOTENAME(@password,'''');
        EXEC (@cmd);`);
        await db.request().batch('CREATE USER branchline_reader FOR LOGIN branchline_reader;');
      }
      await db.request().batch(`
        GRANT EXECUTE ON hosting.explore TO branchline_reader;
        GRANT EXECUTE ON hosting.preview TO branchline_reader;
        GRANT EXECUTE ON hosting.compare_refs TO branchline_reader;`);
      console.log('Demo ready.');
    } finally {
      await db.close();
    }
  } finally {
    await master.close();
  }
}
init().catch((err) => {
  console.error(
    err.code || 'Setup failed',
    err.lineNumber || '',
    err.message.replaceAll(process.env.DB_PASSWORD || '***', '[hidden]'),
  );
  process.exitCode = 1;
});
