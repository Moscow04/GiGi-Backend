import fs from 'fs'
import { fileURLToPath } from 'url'
import { dirname, join } from 'path'
import pool from '../config/database.js'

const __filename = fileURLToPath(import.meta.url)
const __dirname = dirname(__filename)

async function runMigrations() {
  try {
    const initSql = fs.readFileSync(join(__dirname, 'init.sql'), 'utf8')
    await pool.query(initSql)
    console.log('Tables created successfully')

    const seedSql = fs.readFileSync(join(__dirname, 'seed.sql'), 'utf8')
    await pool.query(seedSql)
    console.log('Seed data inserted successfully')

    console.log('Database initialization complete')
  } catch (err) {
    console.error('Migration error:', err)
  } finally {
    await pool.end()
  }
}

runMigrations()
