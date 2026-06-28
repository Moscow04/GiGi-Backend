import fs from 'fs'
import { fileURLToPath } from 'url'
import { dirname, join } from 'path'
import pool from '../config/database.js'

const __filename = fileURLToPath(import.meta.url)
const __dirname = dirname(__filename)

async function runMigrations() {
  try {
    const files = fs.readdirSync(__dirname).filter(f => f.endsWith('.sql')).sort()
    for (const file of files) {
      const sql = fs.readFileSync(join(__dirname, file), 'utf8')
      await pool.query(sql)
      console.log('  OK ' + file)
    }
    console.log('Database initialization complete')
  } catch (err) {
    console.error('Migration error:', err)
  } finally {
    await pool.end()
  }
}

runMigrations()
