import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import dotenv from "dotenv";
import oracledb from "oracledb";

dotenv.config({path:path.resolve(path.dirname(fileURLToPath(import.meta.url)),"..",".env")});

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)),"..");
const pool = await oracledb.createPool({
  user:process.env.ORACLE_USER,
  password:process.env.ORACLE_PASSWORD,
  connectString:process.env.ORACLE_CONNECT || "localhost:1521/XEPDB1"
});

let connection;
try {
  connection = await pool.getConnection();
  const contributable = await connection.execute(
    `SELECT table_name, allowed_columns
       FROM contributable_table
      ORDER BY table_name`,
    {},
    {outFormat:oracledb.OUT_FORMAT_OBJECT}
  );
  const tables = [];
  for (const listed of contributable.rows) {
    const tableName = listed.TABLE_NAME;
    const allowed = String(listed.ALLOWED_COLUMNS || "").split(",").map((name) => name.trim()).filter(Boolean);
    const columnsResult = await connection.execute(
      `SELECT c.column_name, c.data_type, c.data_length, c.nullable,
              cc.comments
         FROM user_tab_columns c
         LEFT JOIN user_col_comments cc
           ON cc.table_name = c.table_name AND cc.column_name = c.column_name
        WHERE c.table_name = :table_name
        ORDER BY c.column_id`,
      {table_name:tableName.toUpperCase()},
      {outFormat:oracledb.OUT_FORMAT_OBJECT}
    );
    const pkResult = await connection.execute(
      `SELECT cols.column_name
         FROM user_constraints cons
         JOIN user_cons_columns cols
           ON cols.constraint_name = cons.constraint_name
          AND cols.owner = cons.owner
        WHERE cons.table_name = :table_name
          AND cons.constraint_type = 'P'
        ORDER BY cols.position`,
      {table_name:tableName.toUpperCase()},
      {outFormat:oracledb.OUT_FORMAT_OBJECT}
    );
    const fkResult = await connection.execute(
      `SELECT ac.column_name,
              rc.table_name AS referenced_table,
              rcc.column_name AS referenced_key
         FROM user_constraints fc
         JOIN user_cons_columns ac
           ON ac.constraint_name = fc.constraint_name
          AND ac.owner = fc.owner
         JOIN user_constraints rc
           ON rc.constraint_name = fc.r_constraint_name
          AND rc.owner = fc.owner
         JOIN user_cons_columns rcc
           ON rcc.constraint_name = rc.constraint_name
          AND rcc.owner = rc.owner
        WHERE fc.table_name = :table_name
          AND fc.constraint_type = 'R'`,
      {table_name:tableName.toUpperCase()},
      {outFormat:oracledb.OUT_FORMAT_OBJECT}
    );
    const foreignKeys = new Map(fkResult.rows.map((fk) => [fk.COLUMN_NAME,{
      table:fk.REFERENCED_TABLE,
      referenced_key:fk.REFERENCED_KEY,
      display_column:null
    }]));

    for (const fk of foreignKeys.values()) {
      try {
        const candidate = await connection.execute(
          `SELECT column_name
             FROM user_tab_columns
            WHERE table_name = :table_name
              AND (LOWER(column_name) LIKE '%name%'
                   OR LOWER(column_name) LIKE '%text%')
            ORDER BY column_id`,
          {table_name:fk.table.toUpperCase()},
          {outFormat:oracledb.OUT_FORMAT_OBJECT}
        );
        if (candidate.rows[0]) fk.display_column = candidate.rows[0].COLUMN_NAME;
      } catch {
        fk.display_column = null;
      }
    }

    tables.push({
      name:tableName,
      primary_key:pkResult.rows[0]?.COLUMN_NAME || null,
      allowed_columns:allowed,
      columns:columnsResult.rows.map((column) => {
        const result = {
          name:column.COLUMN_NAME,
          data_type:column.DATA_TYPE,
          length:column.DATA_LENGTH,
          nullable:column.NULLABLE === "Y",
          comment:column.COMMENTS || null,
          allowed_change:allowed.includes(column.COLUMN_NAME)
        };
        const foreignKey = foreignKeys.get(column.COLUMN_NAME);
        if (foreignKey) result.foreign_key = foreignKey;
        return result;
      })
    });
  }
  await fs.writeFile(path.join(root,"server","schema.json"),JSON.stringify({tables},null,2)+"\n","utf8");
  console.log(`Wrote ${tables.length} tables to server/schema.json`);
} finally {
  if (connection) await connection.close();
  await pool.close();
}
